class DocGenJob < ApplicationJob
  include ActionView::Helpers::TextHelper

  queue_as :doc_gen
  sidekiq_options retry: 1

  # Where a run publishes its Template Check decisions (template id => :ok / :warn / :stop), so
  # DocumentGeneratorBase#convert does not check the same template again for every record
  # (add-sablon-template-check, design D5). Cleared when the run ends.
  TEMPLATE_CHECK_GATES = :doc_gen_template_check_gates

  # The Document records successfully created by the most recent #generate call.
  # Portfolio report gen needs this to combine all portfolio reports into one
  attr_reader :generated_documents

  # Returns all the templates from which documents will be generated
  def templates(_model = nil)
    []
  end

  # Returns all the models for which documents will be generated
  def models
    []
  end

  # Validates the model before generating the document from this template. The template is passed so a job can ask
  # it whether the model's KYC may use it (Document#allows_generation_for?, template-kyc-verification-toggle D3).
  def validate(model, template = nil); end

  def signed_document_already_exists?(model, doc_name)
    # exists? issues SELECT 1 LIMIT 1; present? loaded every matching document row
    model.documents.where(esign_status: Document::ESIGN_COMPLETED_STATUSES).exists?(["name like ?", "%#{doc_name}%"])
  end

  def sent_for_esign_document_already_exists?(model, doc_name)
    model.documents.sent_for_esign.where("name like ?", "%#{doc_name}%").exists?(esign_status: Document::ESIGN_ACTIVE_STATUSES)
  end

  def approved_document_already_exists?(model, doc_name)
    # exists? issues SELECT 1 LIMIT 1; present? loaded every matching document row
    model.documents.approved.exists?(["name like ?", "%#{doc_name}%"])
  end

  # Subclasses override this freely. Whitespace normalization is deliberately NOT done here —
  # see the .squish at the single call site in #generate, which covers every override.
  def generate_doc_name(model, template, start_date, end_date)
    if start_date && end_date
      "#{template.name} #{start_date} to #{end_date} - #{model}"
    else
      "#{template.name} - #{model}"
    end
  end

  def valid_inputs
    @error_msg ||= []
    # none? issues SELECT 1 LIMIT 1; blank? would load and cache every matching row —
    # for subclasses like CapitalDistributionPaymentDocJob, models() can be the full
    # capital_distribution_payments relation for a distribution with several eager-loaded
    # associations, which #generate below is about to load anyway.
    if templates.none?
      send_notification("No templates found", @user_id, "danger")
      @error_msg << { msg: "No templates found" }
      false
    end
    if models.none?
      send_notification("No records found", @user_id, "danger")
      @error_msg << { msg: "No records found" }
      false
    end

    true
  end

  # The specific Generator used for document generation
  def generator
    raise "Generator not specified"
  end

  def cleanup_previous_docs(model, template); end

  # The actual process of generating the document
  def generate(start_date, end_date, user_id, options: nil)
    @error_msg ||= []
    @generated_documents = []
    succeeded = 0
    failed = 0

    send_notification("Documentation generation started. Each document will show here as soon as it is ready - no need to refresh.", user_id, "info")

    # Loop through each template and model and generate the documents
    models.each do |model|
      templates_to_use = Array(templates(model))
      ActiveRecord::Associations::Preloader.new(records: templates_to_use, associations: %i[e_signatures stamp_papers]).call
      templates_to_use.each do |template|
        # H7, E28 — a template whose check stops generation is skipped for every record (one message, at
        # its first record)
        next if template_check_gate(template, user_id) == :stop

        # Validate the model before generating the document
        valid, msg = validate(model, template)
        # Squished HERE, at the single call site, rather than inside generate_doc_name: five
        # subclasses override that method (CapitalCommitmentDocJob, CapitalRemittanceDocJob,
        # CapitalDistributionPaymentDocJob, KycDocGenJob, PortfolioReportDocGenJob) and a sixth
        # would silently miss it. The guards below match this string against stored names with
        # LIKE, and DocumentGeneratorBase#upload stores a name that Document's `normalizes :name`
        # has squished — so any stray whitespace here (a template named "SOA ", or an investor
        # name imported as "Acme  Capital", which is NOT normalized) would make the guards
        # compare an unsquished string against a squished one, never match, and regenerate on
        # every run.
        doc_name = generate_doc_name(model, template, Time.zone.parse(start_date.to_s).strftime("%d %B,%Y"), Time.zone.parse(end_date.to_s).strftime("%d %B,%Y")).squish
        signed_document_already_exists = signed_document_already_exists?(model, doc_name)
        approved_document_already_exists = approved_document_already_exists?(model, doc_name)
        sent_for_esign_already_exists = sent_for_esign_document_already_exists?(model, doc_name)

        if valid && !signed_document_already_exists && !approved_document_already_exists && !sent_for_esign_already_exists
          # Cleanup previously generated documents if required
          cleanup_previous_docs(model, template)
          # Generate the document
          gen = generator.new(model, template, start_date, end_date, user_id, options:)
          generated = gen.generated_document if gen.respond_to?(:generated_document)
          @generated_documents << generated if generated
          # Tell the user, naming the document as a link and adding it to the list on their page.
          # succeeded + 1, not the loop position: skipped and failed pairs are not "generated so far"
          notify_generated(generated, gen, succeeded + 1, "#{template.name} for #{model}", user_id)
          succeeded += 1
        else
          msg = "Signed document already exists for #{model} with template #{template.name}" if signed_document_already_exists
          msg = "Approved document already exists for  #{model} with template #{template.name}" if approved_document_already_exists
          msg = "Document already sent for Esign for  #{model} with template #{template.name}" if sent_for_esign_already_exists
          # Send notification if the model is not valid
          send_notification(msg, user_id, "danger")
          @error_msg << { msg:, model: }
          failed += 1
        end
      rescue Exception => e
        log_generation_error(e, model, template)
        # Send notification if there is an error generating the document
        msg = "Error generating #{template.name} for #{model} #{e.message}"
        send_notification(msg, user_id, "danger")
        @error_msg << { msg:, model: }
      end

      logger.debug "DocGenJob: succeeded #{succeeded}, failed #{failed}"
    end

    # Send notification and cleanup
    completed(succeeded, failed, user_id)
  ensure
    ActiveSupport::IsolatedExecutionState.delete(TEMPLATE_CHECK_GATES)
  end

  # The Template Check's decision for a template, once per run (design D5): :stop skips it for every
  # record, :warn generates it and adds one warning at the end of the run, :ok generates it as before.
  def template_check_gate(template, user_id)
    @template_check_gates ||= {}
    return @template_check_gates[template.id] if @template_check_gates.key?(template.id)

    gate = evaluate_template_check(template, user_id)
    @template_check_gates[template.id] = gate
    # Shared with DocumentGeneratorBase#convert's guard on this thread
    (ActiveSupport::IsolatedExecutionState[TEMPLATE_CHECK_GATES] ||= {})[template.id] = gate
    gate
  end

  # Reads the stored check for the template's current file, checking it first when there is none (H8)
  def evaluate_template_check(template, user_id)
    # PDFs and other files are not merged by Sablon
    return :ok unless template.word_document?

    check = TemplateCheck.current_or_check!(template, source: "generation", user: User.find_by(id: user_id))
    # H5, E29 — clean; E34 — an unreadable file generates as before (and fails, if it does, with the engine's error)
    return :ok if check.nil? || check.clean? || check.status == "unreadable"

    if check.stops_generation?
      # H7, E28, X8 — one message for the whole run, in the toast and the error email
      msg = check.generation_stop_message(template.name)
      send_notification(msg, user_id, "danger")
      @error_msg << { msg: }
      :stop
    else
      # H6, H8, E27, E33 — generated; one warning at the end of the run
      (@template_check_warnings ||= []) << check.generation_warning(template.name)
      :warn
    end
  rescue StandardError => e
    # Any failure of the check itself never blocks generation: treated as not checked
    Rails.logger.warn { "[DocGenJob] Template Check skipped for template #{template.id}: #{e.class}: #{e.message}" }
    :ok
  end

  BACKTRACE_LINES = 15

  # The toast and error email carry only the message, and production logs at info - so a debug-level
  # backtrace was dropped and a failure named neither the step nor the file. Logs ids, not names: the
  # message is already in the toast. Worked example X1 — features/documents/docx_formatting_preserver.feature
  def log_generation_error(error, model, template)
    Rails.logger.error do
      "[DocGenJob] #{self.class.name}: error generating template #{template&.id} for #{model.class.name} #{model&.id}: " \
        "#{error.class}: #{error.message}\n#{Array(error.backtrace).first(BACKTRACE_LINES).join("\n")}"
    end
  end

  def completed(succeeded, _failed, user_id)
    # H6, E27 — one Template Check warning per template, listed with the run's errors
    Array(@template_check_warnings).each do |warning|
      send_notification(warning, user_id, "warning")
      @error_msg << { msg: warning, warning: true }
    end

    # Send email if there are any errors (or template warnings)
    if @error_msg.present?
      @main_error = "#{generator} Document generation completed with #{completed_issue_count}."
      email_errors
      send_errors_notification("#{generator} Document generation completed with #{completed_issue_count}. Error email sent with details.", @error_msg, user_id, "danger")
    else
      msg = "#{pluralize(succeeded, 'document')} generated successfully."
      logger.info { "#{generator} #{msg}" }
      # One document: leave its "Document generated: <link>" toast up rather than replace it with this
      send_notification(msg, user_id, "success") unless succeeded == 1 && @generated_documents.one?
    end
    @error_msg
  end

  # "2 errors", "2 errors and 1 template warning", "1 template warning" - the run's issues, as before when
  # there are no template warnings
  def completed_issue_count
    warnings = @error_msg.count { |e| e[:warning] }
    errors = @error_msg.size - warnings
    return "#{errors} errors" if warnings.zero?

    label = "#{warnings} template #{'warning'.pluralize(warnings)}"
    errors.zero? ? label : "#{errors} errors and #{label}"
  end

  # The toast for one generated document (DocumentGeneratedAlert): its name as a link, and its row put
  # at the top of the Documents list if the user's page shows one for that owner. This used to be a
  # "Please refresh the page" message from each generator, which the progress toast here replaced at once.
  def notify_generated(document, gen, count, label, user_id)
    if document
      DocumentGeneratedAlert.broadcast(document, user_id:, position: count,
                                                 replaced_document_ids: gen.try(:replaced_document_ids))
    else
      send_notification("#{count}: Generated #{label}", user_id, "success")
    end
  end
end
