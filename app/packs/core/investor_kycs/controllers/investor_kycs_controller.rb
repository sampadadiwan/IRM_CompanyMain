class InvestorKycsController < ApplicationController
  # How many new-KYC lookup tokens the session remembers, and for how long a new lookup form for the same
  # investor continues the KYC this session just started (E4, design D6)
  LOOKUP_TOKENS_KEPT = 5
  LOOKUP_CONTINUE_WITHIN = 30.minutes

  helper_method :new_kyc_lookup

  include WithCustomFieldFilter
  include HasWorkflowable
  include WithJourneyPanel # show's journey evaluation and the journey action (investor-kyc-journey)
  include SignedKycLink # the CKYC/KRA lookup steps from the KYC email link

  helper InvestorKycAnalyticsHelper
  after_action :verify_policy_scoped, only: [:index] # add send_reminder_to_all?

  # Allow unauthenticated investors to access their KYC via a signed magic link: the KYC pages, the document check's
  # Send To Fund / Check again / status, and the CKYC/KRA lookup steps (SignedKycLink, which checks each step acts on
  # the link's KYC)
  skip_before_action :authenticate_user!, only: %i[show edit update extract_docs_data doc_first_upload processing send_to_fund check_again verification_status] + SignedKycLink::LINK_ACTIONS["investor_kycs"],
                                          if: -> { params[:signed_id].present? }
  # H31: the skip above, combined with only:, skips authentication for these actions on
  # every request (Rails folds only: into the skip's conditions), so a bearer-token caller never got a user.
  # Authenticate API callers here; website sessions and signed magic links are untouched. A separate method
  # name on purpose: re-declaring :authenticate_user! would replace the app-wide callback for every action.
  before_action :authenticate_api_caller, only: %i[show edit update extract_docs_data doc_first_upload processing send_to_fund check_again verification_status] + SignedKycLink::LINK_ACTIONS["investor_kycs"],
                                          if: :api_request?

  before_action :set_investor_kyc, only: %i[show journey workflow_tab edit update destroy toggle_verified generate_docs generate_new_aml_report override_aml_status send_kyc_reminder notify_kyc_required send_notification extract_docs_data preview download_kra_data fetch_ckyc_data assign_kyc_data edit_reporting_fields update_reporting_fields request_updates dismiss_update_request processing doc_first_upload send_to_fund check_again reopen verification_status
                                            ckyc_details update_ckyc_details ckyc_register ckyc_update]
  before_action :set_workflowable, only: [:show] # runs after set_investor_kyc so @investor_kyc is available
  after_action :verify_authorized, except: %i[index search generate_all_docs edit_my_kyc investor_pending]

  # M14 X7 — the maker of an awaiting bank change who asks to Verify is told why, instead of a bare Access Denied;
  # every other refusal goes to the app-wide handler unchanged (WithAuthentication#deny_access)
  rescue_from Pundit::NotAuthorizedError, with: :deny_access_or_explain_bank_change

  has_scope :uncalled, type: :boolean
  has_scope :unverified, type: :boolean
  has_scope :agreement_uncalled, type: :boolean
  has_scope :agreement_overcalled, type: :boolean

  # GET /investor_kycs or /investor_kycs.json
  def index
    @bread_crumbs = { KYCs: investor_kycs_path }
    fetch_rows
    @investor_kycs = on_the_form_taken(@investor_kycs) if params[:kyc_for_type].present?

    respond_to do |format|
      format.html
      format.turbo_stream
      format.xlsx
      format.json
    end
  end

  # The KYC select of a commitment's or interest's form, after another investor is chosen: only the KYCs on the form the
  # fund or opportunity takes. One the user can't see narrows nothing, and saving checks the form again (KycFormRequired)
  def on_the_form_taken(kycs)
    parent_class = { "Fund" => Fund, "InvestmentOpportunity" => InvestmentOpportunity }[params[:kyc_for_type]]
    parent = parent_class && policy_scope(parent_class).find_by(id: params[:kyc_for_id])
    parent ? parent.kycs_on_our_form(kycs) : kycs
  end

  # Opened from a commitment or interest: the form its fund or opportunity takes, if it is set to one. On another the
  # new KYC could not be linked there
  def owner_kyc_form(kyc)
    owner_class = { "CapitalCommitment" => CapitalCommitment, "ExpressionOfInterest" => ExpressionOfInterest }[params[:owner_type]]
    owner = owner_class&.find_by(id: params[:owner_id], entity_id: kyc.entity_id)
    owner&.kyc_settings&.kyc_form_type_for(kyc.type)
  end
  private :on_the_form_taken, :owner_kyc_form

  def analytics
    authorize(InvestorKyc)
    fetch_rows
    render "investor_kycs/analytics_content", layout: false
  end

  def fetch_rows
    authorize(InvestorKyc)

    result = InvestorKycList.call(current_user, params) { |relation| policy_scope(relation) }
    @q = result.q
    @investor_kycs = result.investor_kycs

    @investor = Investor.find(params[:investor_id]) if params[:investor_id].present?

    @all_investor_kycs = @investor_kycs
    @pagy, @investor_kycs = pagy(@investor_kycs, limit: params[:per_page]) if params[:all].blank? && !request.format.xlsx?

    @investor_kycs
  end

  # GET /investor_kycs/1 or /investor_kycs/1.json
  # Fund users see the KYC journey (step bar + what's needed now), evaluated on every view so it is
  # always current. Investors — logged in or on the emailed link (no current_user) — never do.
  # Worked examples H2, X1 — openspec/changes/investor-kyc-journey/design.md#worked-examples
  def show
    # The journey panel is for fund staff. Not from a KYC email link, whatever the visitor's role (an advisor at home in
    # an advisory firm is an "employee"): the page is investor-facing there, and the panel's live reload (/journey)
    # needs a sign-in, so it took a visitor who is not signed in to the sign-in page (H5)
    @journey = evaluate_journey(@investor_kyc) if current_user && !current_user.curr_role_investor? && params[:signed_id].blank?
    # Breadcrumb bell → the notifications sent for this KYC (layouts/_breadcrumbs)
    @notifications_record = @investor_kyc
  end

  # GET /investor_kycs/:id/journey — just the journey panel, for the frame a real-time update inserts.
  # Authorized as journey? (= show?), entity-scoped by InvestorKycPolicy.
  # Worked examples E15, X5 — openspec/changes/investor-kyc-journey/design.md#worked-examples
  def journey
    return head(:forbidden) if current_user.curr_role_investor?

    render_journey_panel(@investor_kyc)
  end

  # The Workflow tab's contents, fetched by the tab's lazy frame only when the tab is opened (investor_kycs/_details)
  def workflow_tab; end

  def esign_emails
    @investor_kyc = InvestorKyc.find(params[:investor_kyc_id])
    authorize(@investor_kyc)
    @esign_emails = params[:esign_emails].presence || @investor_kyc.esign_emails
  end

  # POST /investor_kycs/:id/extract_docs_data
  # Enqueues KycDocExtractorJob and redirects to the processing spinner page (D18).
  # Same async flow as first-time doc-first extraction — progress updates via Turbo Stream.
  def extract_docs_data
    authorize(@investor_kyc)

    agent = @investor_kyc.entity.agents.find_by(agent_type: "KycDocExtractorAgent", enabled: true)

    unless agent
      return redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]),
                         alert: "Document extractor agent is not configured for this entity."
    end

    signed_id    = params[:signed_id].presence
    redirect_url = edit_investor_kyc_url(@investor_kyc, doc_first_done: 1, signed_id: signed_id)

    KycDocExtractorJob.clear_redirect(@investor_kyc.id)
    KycDocExtractorJob.perform_later(@investor_kyc.id, agent.id, redirect_url, current_user&.id)

    redirect_to processing_investor_kyc_url(@investor_kyc, signed_id: signed_id)
  end

  # GET /investor_kycs/new
  def new
    attrs = investor_kyc_params
    # Changing the KYC Type select reloads the page with a top-level ?kyc_type= (investor_kycs_controller.js
    # kyc_type_changed). Only offered when the link named no type: the New KYC menu's choice (investor_kyc[kyc_type])
    # is locked, so a ?kyc_type= next to it is ignored
    attrs = attrs.merge(kyc_type: params[:kyc_type]) if params[:kyc_type].present? && !kyc_type_locked?(nil)
    # An unknown type would raise on the enum; fall back to Individual. The select sends the enum key
    # ("non_individual"), the New KYC links its value ("Non Individual"): both are valid
    attrs = attrs.merge(kyc_type: "Individual") unless InvestorKyc.kyc_types.key?(attrs[:kyc_type]) || InvestorKyc.kyc_types.value?(attrs[:kyc_type])

    # Build the STI subclass the type names (IndividualKyc / NonIndividualKyc)
    @investor_kyc = InvestorKyc.new(kyc_type: attrs[:kyc_type]).type_from_kyc_type.constantize.new(attrs)
    @investor_kyc.entity_id ||= current_user&.entity_id # needed for Pundit belongs_to_entity? check
    @investor_kyc.type = @investor_kyc.type_from_kyc_type

    @bread_crumbs = { KYCs: investor_kycs_path }
    add_stakeholder_crumb
    @bread_crumbs[:New] = nil

    # If the investor is present, set the full_name to the investor's name
    @investor_kyc.full_name = @investor_kyc.investor.investor_name if @investor_kyc.investor.present? && @investor_kyc.individual?
    authorize(@investor_kyc)

    # E4: continuing the KYC this session just started (browser Back) - show its PAN and DOB again.
    _token, continuing_kyc = new_kyc_lookup(@investor_kyc)
    if continuing_kyc
      @investor_kyc.PAN = continuing_kyc.PAN if @investor_kyc.PAN.blank?
      @investor_kyc.birth_date = continuing_kyc.birth_date if @investor_kyc.birth_date.blank?
    end

    # Set up custom fields for the KYC model. Sometimes we need to force the form type based on the form_type_id parameter
    # The link's form_type_id is for the type the user started on: after a switch to the other KYC type it would
    # keep the old type's custom fields on the form, so put the KYC on the new type's Default form instead.
    # A link without a form type (the plain "Individual" / "Non Individual" New KYC links, a switch from one) gets
    # that Default form too - the one InvestorKyc#setup_form_type gives a KYC saved without a form, so the page
    # shows the custom fields the KYC is saved with. nil when there is no clear Default: setup_custom_fields below
    # then looks one up. The type and form chosen here are frozen once the KYC is saved
    needs_default_form = stale_kyc_form_type?(@investor_kyc) || @investor_kyc.form_type.nil?
    @investor_kyc.form_type = owner_kyc_form(@investor_kyc) || default_kyc_form_type(@investor_kyc) if needs_default_form
    # A form picked in the KYC's Form select (staff only) wins over both - unless the New KYC menu picked the form,
    # which locks it
    apply_chosen_form_type(@investor_kyc) unless kyc_form_locked?(@investor_kyc)
    form_type = current_user.entity.form_types.where(id: @investor_kyc.form_type_id).last
    setup_custom_fields(@investor_kyc, type: @investor_kyc.type, force_form_type: form_type)
  end

  def edit_my_kyc
    # We have the current_entity from the url subdomain or from a specific param in the notice
    current_entity = params[:current_entity_id].present? ? Entity.where(id: params[:current_entity_id]).first : @current_entity

    if current_entity.blank?
      redirect_to investor_kycs_path, info: "Please select the kyc you want to update."
    else
      # Find the investor for the current user in the current_entity
      investor = current_entity.investors.joins(:investor_accesses).where(investor_accesses: { user_id: current_user.id }).first

      if investor.blank?
        redirect_to investor_kycs_path, info: "Please select the kyc you want to update."
      else

        # Find and redirect to kyc if it exists, else redirect to new kyc
        kyc = current_entity.investor_kycs.where(investor_id: investor.id).last
        if kyc.present?
          redirect_to edit_investor_kyc_path(kyc)
        else
          redirect_to new_investor_kyc_path(investor_id: investor.id)
        end
      end
    end
  end

  # GET /investor_kycs/:id/processing
  # Holding page shown while KycDocExtractorJob runs in the background.
  # The job broadcasts a Turbo Stream that triggers client-side redirect to edit.
  def processing
    authorize @investor_kyc
    # Read (and clear) the marker KycDocExtractorJob writes to Redis when it finishes.
    redirect_url = KycDocExtractorJob.consume_redirect(@investor_kyc.id)

    respond_to do |format|
      # First load: if the job already finished (always so with the inline adapter in test),
      # skip the spinner entirely.
      format.html { redirect_to redirect_url if redirect_url.present? }
      # Polled by the spinner page (processing_poll_controller.js) as a fallback for a
      # missed Turbo Stream broadcast; redirect_url stays null until the job is done.
      format.json { render json: { redirect_url: redirect_url } }
    end
  end

  # PATCH /investor_kycs/:id/doc_first_upload
  # Accepts uploaded documents for an existing KYC (investor magic link path), enqueues
  # the extraction job, then redirects through the processing spinner page.
  def doc_first_upload
    authorize @investor_kyc
    @investor_kyc.assign_attributes(doc_first_upload_params)
    kyc_folder = @investor_kyc.document_folder
    # save(validate: false) skips before_validation callbacks including Document#setup_folder,
    # so folder_id (NOT NULL) would never be set on new documents. Set it explicitly here.
    @investor_kyc.documents.each do |doc|
      doc.entity_id ||= @investor_kyc.entity_id
      doc.folder    ||= kyc_folder if doc.new_record?
    end
    @investor_kyc.save(validate: false)
    redirect_to doc_first_next_url(@investor_kyc, signed_id: params[:signed_id])
  end

  # GET /investor_kycs/1/edit
  def edit
    investor_facing = pundit_user&.curr_role_investor? || params[:signed_id].present?
    kyc_locked      = @investor_kyc.submission_completed? || @investor_kyc.submission_verified?
    if investor_facing && kyc_locked
      return redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]),
                         alert: "This KYC has already been submitted and cannot be edited."
    end

    # CKYC/KRA check FIRST — registry verification must precede document upload.
    # When both CKYC and doc extractor are enabled, the investor completes CKYC (PAN, OTP,
    # review) before uploading documents. After CKYC assigns data, ckyc_data is present
    # so this check passes through, and doc_first_wizard_for_edit? renders the upload page.
    # Until CKYC/KRA data is downloaded, every visit (the KYC email, a reminder, Edit) starts at the lookup;
    # "Continue without CKYC/KRA" moves on for this visit only (past_registry_lookup?).
    if @investor_kyc.entity.ckyc_or_kra_enabled? && current_user.entity_id != @investor_kyc.entity_id &&
       !@investor_kyc.registry_data_downloaded? && !past_registry_lookup?
      return render :edit, locals: { form: "initial_form" }
    end
    # E14: "Back" on the KRA step re-opens the lookup form for this KYC (design D9)
    if params[:lookup].present? && @investor_kyc.entity.ckyc_or_kra_enabled?
      return render :edit, locals: { form: "initial_form" }
    end

    # Doc-first wizard SECOND: when the entity has kyc_doc_first_wizard enabled,
    # an active KycDocExtractorAgent, the investor has not yet uploaded any documents,
    # and the KYC hasn't been through extraction, show the doc upload form first.
    return render :doc_first_for_edit if doc_first_wizard_for_edit?

    @bread_crumbs[:Edit] = nil
    # The KYC type and its form were picked on the new KYC screen and are frozen: the edit screen shows them greyed
    # out, so a ?kyc_type= / ?form_type_id= in the URL changes nothing (they used to switch the KYC, saving on this
    # GET). A KYC saved with no form gets its type's Default one here, once - the one the save would give it
    # (InvestorKyc#setup_form_type); setup_custom_fields fills a nil one when there is no clear Default
    @investor_kyc.form_type = default_kyc_form_type(@investor_kyc) if @investor_kyc.form_type.nil?
    setup_custom_fields(@investor_kyc, type: @investor_kyc.type)

    render :edit, locals: { form: "form" }
  end

  # POST /investor_kycs or /investor_kycs.json
  def create
    @investor_kyc = InvestorKyc.new(investor_kyc_params)
    # The staff "I confirm … complete" tick (H9) would submit the new KYC: with the extractor on, Mark as Submitted on
    # the KYC page does it (with its popup and the document check), as update already ensures
    @investor_kyc.completed_by_investor = false if KycVerificationGate.extractor_active?(@investor_kyc.entity)
    authorize(@investor_kyc)
    # M14 card ① — who saves this KYC and how, for the bank change guard
    tag_bank_change(@investor_kyc)
    investor_user = current_user.curr_role_investor?
    # We get this param validate to decide whether to validate or not, if the investor is doing an interim save validate is false, and he will complete the form later.
    validate = params[:validate].present? ? params[:validate] != "false" : investor_user

    # Doc-first wizard: skip validations for the shell, run extraction, then go to edit.
    doc_first = params[:doc_first] == "true"
    validate = false if doc_first

    @investor_kyc.documents.each(&:validate)

    respond_to do |format|
      if InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user:, validate:, owner_id: params[:owner_id], owner_type: params[:owner_type]).success?
        if doc_first
          format.html { redirect_to doc_first_next_url(@investor_kyc) }
        else
          # Check what was saved, as update does: on the investor's Submit KYC and on every fund staff save, never on
          # Save Draft (nil when the extractor is off)
          submit_pressed = params[:submit_action] == "final"
          run_id = (start_verification_run(@investor_kyc, current_user) if submit_pressed || !investor_user)
          # No rules for this form: nothing to check, but the investor's Submit still opens Send To Fund
          unchecked_submit = submit_pressed && investor_user && KycVerificationGate.extractor_active?(@investor_kyc.entity)
          run_id ||= KycVerificationStore.record_unchecked_submit(@investor_kyc) if unchecked_submit
          format.html { redirect_to investor_kyc_url(@investor_kyc, verify_run: run_id), notice: "Investor kyc was successfully saved." }
          format.json { render :show, status: :created, location: @investor_kyc }
        end
      else
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: @investor_kyc.errors, status: :unprocessable_entity } # phase 9 (#19 X51): `result` was undefined here (NameError 500)
      end
    end
  end

  def send_kyc_reminder
    if @investor_kyc.investor.approved_users.present?
      @investor_kyc.send_kyc_form(reminder: true, custom_notification_id: params[:custom_notification_id])
      msg = "KYC Reminder sent successfully."
      redirect_to investor_kyc_url(@investor_kyc), notice: msg
    else
      msg = "KYC Reminder could not be sent as no user has been assigned to the investor."
      redirect_to investor_kyc_url(@investor_kyc), alert: msg
    end
  end

  def notify_kyc_required
    if @investor_kyc.investor.approved_users.present?
      # Set the flag to true to indicate that the KYC form should be sent
      @investor_kyc.send_kyc_form_to_user = true
      # If a custom notification ID is provided, use it to send the KYC form
      @investor_kyc.send_kyc_form(custom_notification_id: params[:custom_notification_id])
      # Redirect to the KYC page with a success message
      msg = "KYC form sent successfully."
      redirect_to investor_kyc_url(@investor_kyc), notice: msg
    else
      msg = "KYC form could not be sent as no user has been assigned to the investor."
      redirect_to investor_kyc_url(@investor_kyc), alert: msg
    end
  end

  def send_notification
    authorize @investor_kyc
    # Kept on the KYC too: the fund sees it on the page, with Re-open KYC, until someone acts on it
    KycUpdateRequest.record(@investor_kyc, user: current_user || @signed_id_user, message: InvestorKyc.update_request_note(params[:message]))
    @investor_kyc.updates_requested_notification(msg: params[:message])
    # A bearer-token caller (the LP mobile app) gets JSON, not a redirect — as ApprovalResponsesController#approve (H34)
    return render(json: { sent: true }, status: :ok) if api_request?

    redirect_to investor_kyc_url(@investor_kyc), notice: "Notification sent successfully. Please wait for us to respond to your request."
  end

  def send_kyc_reminder_to_all
    entity_id = current_user.entity_id
    @investor_kycs = policy_scope(InvestorKyc)
    authorize(InvestorKyc)

    @investor_kycs.where(entity_id:, verified: false)
                  .where.not(submission_status: %w[completed verified])
                  .find_each do |kyc|
      kyc.send_kyc_form(reminder: true, custom_notification_id: params[:custom_notification_id])
    end
    redirect_to investor_kycs_url, notice: "KYC Reminder sent successfully."
  end

  # This method handles both creating a new InvestorKyc or updating an existing one,
  # validates its documents, and based on user actions, redirects to CKYC/KRA fetch steps or edit view.
  def compare_kyc_datas
    # E4: a new-KYC lookup form re-submitted after browser Back carries the same lookup_token; it updates the
    # KYC that token already created instead of creating a second one (design D6)
    kyc_params = lookup_params_with_token

    # Load or initialize the InvestorKyc based on the presence of ID
    @investor_kyc = if kyc_params[:id].present?
                      InvestorKyc.find(kyc_params[:id])
                    else
                      InvestorKyc.new(kyc_params)
                    end

    # Ensure current user is authorized to perform this action
    authorize(@investor_kyc)

    # A verified KYC keeps its PAN and date of birth / incorporation: the screens hide this form for it, a direct
    # or API request does not (X6, X7 — openspec/changes/ckyc-data-form-fixes). Before anything is saved or asked.
    locked = KycDataCorrection.locked_message(@investor_kyc, kyc_params, user: current_user)
    return render_lookup_locked(locked) if locked

    # X9, X10: a new KYC needs an investor. "Continue without CKYC/KRA" skips the browser's required check
    # (formnovalidate) and API callers have none, so refuse here: saving went on to fail in set_investor_name.
    return render_investor_required if @investor_kyc.new_record? && @investor_kyc.investor_id.blank?

    # params[:commit] rather than commit_param: an API caller may not send one, and that is not a skip
    skipping = params[:commit] == "Continue without CKYC/KRA" || investor_kyc_params[:PAN].blank?

    # E2: check the lookup inputs before anything is saved, so a typo is fixed on this form instead of
    # surfacing later as a disabled "Continue to CKYC" button or a failed (paid) registry call
    unless skipping
      input_errors = registry_input_errors(@investor_kyc.entity)
      if input_errors.any?
        @investor_kyc.assign_attributes(investor_kyc_params.slice(:PAN, :birth_date, :phone))
        input_errors.each { |attr, msg| @investor_kyc.errors.add(attr, msg) }
        flash.now[:alert] = "Please correct the highlighted details."
        return render(@investor_kyc.persisted? ? :edit : :new, status: :unprocessable_entity, locals: { form: "initial_form" })
      end
    end

    # Run service object to upsert (create or update) the InvestorKyc
    # M14 E9 — the upserter saves the KYC it loads: tell it who and how, for the bank change guard
    result = InvestorKycUpserter.call(params: kyc_params, current_user: current_user,
                                      bank_change_source: bank_change_source_for_request)
    @investor_kyc = result.investor_kyc
    remember_lookup_token(@investor_kyc) if result.success?

    # Not when the lookup is skipped: a CKYC row with nothing downloaded would read as a lookup started
    if result.success? && !skipping && @investor_kyc.entity.permissions.enable_ckyc? && !Ckyc.v2?
      phone = KycData.normalize_value_for(:phone, investor_kyc_params[:phone]) if investor_kyc_params[:phone].present?
      CkycKraService.new.fetch_ckyc_data(@investor_kyc, phone:, create: true)
    end

    # Broadcast an informational alert to the user
    UserAlert.new(message: "Creating KYC...", user_id: current_user.id, level: "info").broadcast if current_user.present?

    if result.success?
      # Case when user opts to skip CKYC/KRA or PAN is not provided
      if skipping
        msg = "CKYC/KRA skipped"
        msg += " as PAN is not provided." if investor_kyc_params[:PAN].blank?
        redirect_to edit_investor_kyc_path(@investor_kyc, skip_lookup: 1, **kyc_link_params), notice: msg
      else
        # Determine if CKYC or KRA is enabled for this entity
        ckyc_enabled = @investor_kyc.entity.permissions.enable_ckyc?
        kra_enabled = @investor_kyc.entity.permissions.enable_kra?

        # Redirect to appropriate data fetch flow (H1, H2: a link visitor's next step keeps the link)
        lookup = { id: @investor_kyc.id, back_to: params[:back_to] }.compact.merge(kyc_link_params)
        if kra_enabled
          redirect_to download_kra_data_investor_kyc_path(**lookup)
        elsif ckyc_enabled
          redirect_to fetch_ckyc_data_investor_kyc_path(**lookup)
        else
          # Neither CKYC nor KRA enabled
          back_to = params[:back_to] || edit_investor_kyc_path(@investor_kyc, **kyc_link_params)
          redirect_to back_to, notice: "CKYC/KRA not enabled for this entity."
        end
      end
    else
      # Render form with error messages
      respond_to do |format|
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: result.errors, status: :unprocessable_entity }
      end
    end
  end

  # Step 1: KRA Data Fetch Flow
  def download_kra_data
    if @investor_kyc.birth_date.blank?
      # KRA fetch requires DOB, show error if missing
      kra_msg = "KRA Data could not be fetched as Date Of Birth is missing."
      flash.now[:alert] = kra_msg
      @kra_result = { success: false, message: kra_msg }
    else
      ActiveRecord::Base.connected_to(role: :writing) do
        UserAlert.new(message: "Initialising KRA Data Object...", user_id: current_user.id, level: "info").broadcast if current_user.present?

        # Create the KRA data object
        @kra_data = CkycKraService.new.fetch_kra_data(@investor_kyc, create: true)

        # This is a GET, so a refresh or Back would repeat the paid call: CkycKraService#get_kra_data shows the
        # stored answer for the same PAN + DOB while it is inside its reuse window (H3, design ③)
        kra_success, kra_msg = if @kra_data.present?
                                 UserAlert.new(message: "Fetching KRA Data...", user_id: current_user.id, level: "info").broadcast if current_user.present? && !@kra_data.kra_reuse_answer?
                                 CkycKraService.new.get_kra_data(@kra_data)
                               else
                                 [false, "KRA Data creation Failed"]
                               end
        @kra_result = { success: kra_success, message: kra_msg }
      end

      # Show results to user
      if @kra_result[:success]
        flash.now[:notice] = @kra_result[:message]
      elsif !@kra_data&.kra_registered_result? # H1: a Registered record is shown by the step itself
        # The KRA step card shows the failure with its fix-and-retry form; a page alert repeated it word for word
        @investor_kyc.errors.add(:base, @kra_result[:message])
      end
    end

    @ckyc_enabled = @investor_kyc.entity.permissions.enable_ckyc?

    # Render view with fetched KRA data and additional context
    render :fetch_kra_data, locals: { kra_data: @kra_data, kra_result: @kra_result, ckyc_enabled: @ckyc_enabled, back_to: params[:back_to] }
  end

  # Step 2: CKYC lookup. CKYC 1.0 (the live one) sends the OTP to the mobile the user typed. CKYC 2.0 asks no
  # mobile: it sends the OTP to the contacts on the investor's own record, or downloads straight away when
  # their consent is already on file (H7, H8).
  def fetch_ckyc_data
    # H3, H4: the CKYC steps' Back / after-download page keeps the link
    compare_path = compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @investor_kyc.id, **kyc_link_params)
    return redirect_to(edit_investor_kyc_path(@investor_kyc, **kyc_link_params), alert: "Add a PAN to the KYC first.") if @investor_kyc.PAN.blank?
    return fetch_ckyc_data_v1(compare_path) unless Ckyc.v2?

    ActiveRecord::Base.connected_to(role: :writing) do
      UserAlert.new(message: "Initialising CKYC Data Object...", user_id: current_user.id, level: "info").broadcast if current_user.present?

      @ckyc_data = CkycKraService.new.fetch_ckyc_data(@investor_kyc, create: true)

      # E6: a refresh / Back on this GET must not send another OTP while one is still pending
      if (pending_request_id = @ckyc_data&.pending_otp_request_id)
        flash.now[:notice] = "An OTP was already sent to the investor. Enter it below, or use Resend OTP."
        return render "kyc_datas/enter_ckyc_otp", locals: { ckyc_data: @ckyc_data, request_id: pending_request_id, back_to: compare_path }
      end

      UserAlert.new(message: "Searching CKYC Data...", user_id: current_user.id, level: "info").broadcast if current_user.present?

      @ckyc_success, @ckyc_msg, @request_id = if @ckyc_data.present?
                                                CkycKraService.new.search_ckyc_data_and_send_otp(@ckyc_data)
                                              else
                                                [false, "CKYC data creation failed.", nil]
                                              end
    end

    if @ckyc_data&.status == KycData::CONSENT_NEEDED
      # No mobile/email on the record: consent by form or face check (phase 4)
      redirect_to ckyc_consent_kyc_data_path(@ckyc_data, back_to: compare_path), notice: @ckyc_msg
    elsif @ckyc_data&.status == KycData::MULTIPLE_FOUND
      # E7: CKYC found several records for the PAN - the user picks one before an OTP is sent
      # (no banner: the choose page says how many records there are)
      redirect_to choose_ckyc_record_kyc_data_path(@ckyc_data, back_to: compare_path)
    elsif @ckyc_success && @request_id.blank?
      # H7: consent already on file - downloaded without an OTP
      redirect_to compare_path, notice: @ckyc_msg
    elsif @ckyc_success
      flash.now[:notice] = @ckyc_msg
      render "kyc_datas/enter_ckyc_otp", locals: { ckyc_data: @ckyc_data, request_id: @request_id, back_to: compare_path }
    else
      redirect_to compare_path, alert: @ckyc_msg
    end
  end

  # ── CKYC 2.0 registration details (phase 5, design ⑦) ──

  NON_INDIVIDUAL_CKYC_MESSAGE = "Registering companies, trusts and other entities is not available yet".freeze

  def ckyc_details
    return redirect_to(investor_kyc_path(@investor_kyc), alert: NON_INDIVIDUAL_CKYC_MESSAGE) if @investor_kyc.non_individual?

    @details = Ckyc::RegistrationDetails.for(@investor_kyc)
    @bread_crumbs["CKYC details"] = ckyc_details_investor_kyc_path(@investor_kyc)
  end

  # Saves even an incomplete form (the team may fill it over time); the page then lists what is still
  # missing, or shows "Ready to register" (H17, E25). Only the form's own fields are taken (E31).
  def update_ckyc_details
    return redirect_to(investor_kyc_path(@investor_kyc), alert: NON_INDIVIDUAL_CKYC_MESSAGE) if @investor_kyc.non_individual?

    details = Ckyc::RegistrationDetails.for(@investor_kyc)
    details.save(params.fetch(:ckyc_details, {}).permit(*Ckyc::RegistrationDetails.permitted))
    if details.ready?
      redirect_to ckyc_details_investor_kyc_path(@investor_kyc), notice: "CKYC details saved. Ready to register."
    else
      redirect_to ckyc_details_investor_kyc_path(@investor_kyc), alert: "CKYC details saved. Still needed: #{details.problems.join('; ')}."
    end
  end

  # CKYC 2.0 registration / update (phase 6, design ⑨). Ckyc::Submit refuses anything the panel
  # wouldn't offer, and its identity lock makes a double click one submission (E34).
  def ckyc_register
    submit_to_ckyc("registration")
  end

  # An update sends the most recently verified KYC of the person; when the person's KYCs disagree, the
  # user first sees what differs and which KYC will be sent (E44)
  def ckyc_update
    identity = @investor_kyc.ckyc_identity!
    @diff = Ckyc::KycDiff.new(identity) if identity
    if @diff&.differences.present? && params[:confirmed].blank?
      @bread_crumbs["Update CKYC record"] = investor_kyc_path(@investor_kyc)
      return render(:ckyc_update_confirm)
    end

    source = @diff&.source || @investor_kyc
    authorize(source, :ckyc_update?) unless source == @investor_kyc
    submit_to_ckyc("update", source)
  end

  # District choices for a state or a pincode, for the CKYC details form (E28)
  def ckyc_districts
    authorize(InvestorKyc)
    pincode = params[:pincode].to_s.strip
    # A pincode decides the districts (and their state) on its own; otherwise the state's districts
    return render(json: CkycDistrict.choices_for_pincode(pincode)) if pincode.match?(/\A\d{6}\z/)

    render json: CkycDistrict.options_for(state_code: params[:state]).map { |name, code| { name:, code:, state: params[:state].to_s.upcase } }
  end

  def submit_to_ckyc(kind, investor_kyc = @investor_kyc)
    result = Ckyc::Submit.new(investor_kyc, current_user, kind:).call
    flash_key = result.ok? ? :notice : :alert
    redirect_to investor_kyc_path(@investor_kyc, anchor: "ckyc_panel"), flash_key => result.message
  end
  private :submit_to_ckyc

  # Used to create an InvestorKyc and send it to the investor for completion
  def create_and_send_kyc_to_investor
    @investor_kyc = InvestorKyc.new(investor_kyc_params)
    authorize(@investor_kyc)
    # Put the KYC on the form picked in the popup. Refused before anything is saved or emailed: a KYC's type and
    # form are frozen once it is created
    return refuse_kyc_form_choice unless apply_sent_kyc_form(@investor_kyc)

    # M14 card ① — who saves this KYC and how, for the bank change guard
    tag_bank_change(@investor_kyc)

    # Check if the current role is an investor (affects KYC assignment)
    investor_user = current_user.curr_role_investor?

    # Validate attached documents before submission
    @investor_kyc.documents.each(&:validate)

    # Call service to persist and notify
    result = InvestorKycCreate.call(investor_kyc: @investor_kyc, investor_user:, owner_id: params[:owner_id], owner_type: params[:owner_type])

    respond_to do |format|
      if result.success?
        format.html { redirect_to request.referer, notice: "Investor KYC will be sent to investor" }
        format.json { render :show, status: :created, location: @investor_kyc }
      else
        format.html do
          flash.now[:alert] = "Investor KYC could not be created. #{result[:errors].join(', ')}"
          render :new, status: :unprocessable_entity
        end
        format.json { render json: result[:errors], status: :unprocessable_entity }
      end
    end
  end

  # Assigns a selected KYC data record to an InvestorKyc and updates it
  def assign_kyc_data
    # M28: kyc_data_id is a selector posted by the "Select CKYC / KRA Data" buttons, not a KYC column,
    # so it is read here rather than permitted for mass assignment (where it only raised a 500)
    kyc_data_id = params.dig(:investor_kyc, :kyc_data_id)
    # The screens grey out Select / Use selected for an investor whose KYC already has a name and addresses;
    # the same rule here, so a direct request can't overwrite them either
    if (params[:review].present? || kyc_data_id.present?) && @investor_kyc.registry_fill_locked_for?(current_user)
      return redirect_to edit_investor_kyc_path(@investor_kyc, **kyc_link_params),
                         alert: "Your name and addresses are already filled in, so they can't be replaced with CKYC/KRA data. Edit them on the form if they need to change."
    end

    if params[:review].present?
      # U4: the per-field review form - each field from the KYC as it is, KRA or CKYC
      assign_reviewed_fields(params[:review])
    elsif kyc_data_id.present?
      # Find and assign the selected KYC data, from this KYC's own rows only
      @kyc_data = @investor_kyc.kyc_datas.find(kyc_data_id)
      @investor_kyc.assign_kyc_data(@kyc_data)
    end
    # M14 card ① — CKYC/KRA data writes name and address only, but the save is tagged like any other
    tag_bank_change(@investor_kyc)

    # Determine if validation is required
    # If user is investor and entity matches, we skip validations
    skip_vaidation = current_user.curr_role_investor? && @investor_kyc.entity_id == current_user.entity_id

    # Call service to update KYC
    result = InvestorKycUpdate.call(investor_kyc: @investor_kyc, investor_user: skip_vaidation)

    respond_to do |format|
      if result.success?
        format.html { redirect_to edit_investor_kyc_path(@investor_kyc, **kyc_link_params), notice: "Investor kyc was successfully updated." }
      else
        format.html { render :edit, status: :unprocessable_entity }
      end
    end
  end

  # PATCH/PUT /investor_kycs/1 or /investor_kycs/1.json
  def update
    acting_user = current_user || @signed_id_user
    investor_user = acting_user&.curr_role_investor? || @signed_id_user.present?
    validate = params[:validate].present? ? params[:validate] != "false" : investor_user

    was_already_completed = @investor_kyc.submission_completed? || @investor_kyc.submission_verified?
    og_submission_status = @investor_kyc.submission_status
    og_submitted_at = @investor_kyc.submitted_at
    # Guard: investors cannot update a completed/verified KYC (per PRD — fund admin is exempt).
    if was_already_completed && investor_user
      return redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]),
                         alert: "This KYC has already been submitted and cannot be edited."
    end
    # With the KYC doc extractor on, the form's Submit KYC validates and saves the KYC and starts the document
    # check; the KYC is sent afterwards from its page, with Send To Fund (decision 1, D-K). So Submit does not
    # complete it here, and Save Draft runs no check.
    extractor_active = KycVerificationGate.extractor_active?(@investor_kyc.entity)
    submit_pressed = params[:submit_action] == "final"
    status_attrs = resolve_status_transition(extractor_active ? nil : params[:submit_action], investor_user:)
    # Carried into the operation so its updated_notification step can send the submission
    # notification instead of the generic "KYC updated" one, rather than both firing for the
    # same save. was_already_completed is read before assign_attributes, so a fund admin
    # re-saving an already-submitted KYC does not re-notify.
    submitted = status_attrs[:submission_status] == "completed" && !was_already_completed

    # Preserve the document check's own keys (results, readings, verification state) before assign_attributes
    # overwrites json_fields via the properties alias — the form posts custom fields only
    saved_agent_keys = (@investor_kyc.json_fields || {}).slice(*KycVerificationStore::AGENT_KEYS)
    attrs = investor_kyc_params.merge(status_attrs)
    # The staff "I confirm … complete" tick (H9) would submit too: with the extractor on, Send To Fund / Re-open do it
    attrs = attrs.except(:completed_by_investor) if extractor_active
    @investor_kyc.assign_attributes(attrs)
    @investor_kyc.json_fields = (@investor_kyc.json_fields || {}).merge(saved_agent_keys) if saved_agent_keys.any?
    # M14 card ①, D5 — the maker of a bank change: the signed-in user, or the investor behind a magic link (who has
    # no current_user); "api" for a bearer-token / JSON call, else "screen"
    tag_bank_change(@investor_kyc, actor: acting_user)
    existing_docs = @investor_kyc.documents.select(&:persisted?)
    if existing_docs.any?
      ActiveRecord::Associations::Preloader.new(
        records: existing_docs,
        associations: %i[folder entity user form_type e_signatures stamp_papers]
      ).call
    end
    @investor_kyc.documents.each(&:validate)

    respond_to do |format|
      if InvestorKycUpdate.call(investor_kyc: @investor_kyc, investor_user:, validate:, submitted:).success?
        notice = status_attrs[:submission_status] == "completed" ? "KYC submitted. The fund team has been notified." : "Investor kyc was successfully saved."
        # Check what was saved: on the investor's Submit KYC, and on every fund staff Save (no popups for staff).
        # The page this redirect opens follows that run (?verify_run=)
        run_id = (start_verification_run(@investor_kyc, acting_user) if extractor_active && (submit_pressed || !investor_user))
        # A form with no rules has nothing to check: the investor's Submit still opens Send To Fund on the next page
        notice = "KYC saved. Your documents are being checked." if run_id && investor_user
        run_id ||= KycVerificationStore.record_unchecked_submit(@investor_kyc) if extractor_active && submit_pressed && investor_user
        format.html do
          redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id], verify_run: run_id),
                      notice: notice
        end
        format.json { render :show, status: :ok, location: @investor_kyc }
      else
        @investor_kyc.submission_status = og_submission_status
        @investor_kyc.submitted_at = og_submitted_at
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @investor_kyc.errors, status: :unprocessable_entity }
      end
    end
  end

  # POST /investor_kycs/:id/request_updates
  # Fund admin requests investor to re-fill. Sends a fresh magic link with an optional message.
  def request_updates
    authorize(@investor_kyc)
    send_back_to_investor(params[:message].presence, email_method: :notify_updates_requested)
    redirect_to investor_kyc_url(@investor_kyc), notice: "Update request sent to investor with a fresh link."
  end

  # POST /investor_kycs/:id/dismiss_update_request
  # Takes the investor's request off the page; the KYC stays as it is and nobody is told
  def dismiss_update_request
    authorize(@investor_kyc)
    KycUpdateRequest.clear(@investor_kyc)
    redirect_to investor_kyc_url(@investor_kyc), notice: "Request dismissed. The KYC is still locked."
  end

  # POST /investor_kycs/:id/send_to_fund
  # Sends the KYC to the fund (investor) or marks it submitted (staff) from the show page's popup. The popup's
  # rules are checked again here from the DB, so a stale page or a hand-made request gets no further
  # (docs/kyc_doc_extractor/extract_before_form_verify_on_save.md section 5.5, decisions 3 and D-C).
  def send_to_fund
    authorize(@investor_kyc)
    acting_user = current_user || @signed_id_user
    investor_user = acting_user&.curr_role_investor? || @signed_id_user.present?
    gate = KycVerificationGate.new(@investor_kyc)

    # 1. Refuse anything the popup would not have allowed
    refusal = send_to_fund_refusal(gate, investor_user)
    return redirect_to(investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]), alert: refusal) if refusal

    # 2. What the sender acknowledged, taken before the status changes the gate's answer
    confirmation = { "at" => Time.current.iso8601, "by_id" => acting_user&.id, "by" => acting_user&.full_name,
                     "as" => investor_user ? "investor" : "fund", "check_state" => gate.state.to_s,
                     "issues" => gate.issues.map { |issue| "#{issue[:kind]}: #{issue[:subject]}" } }

    # 3. The status change goes through the usual operation: the investor's send validates the whole form and
    #    notifies the fund; a staff "Mark as Submitted" may send an incomplete KYC and notifies nobody (D-K)
    @investor_kyc.assign_attributes(submission_status: "completed", submitted_at: Time.current)
    tag_bank_change(@investor_kyc, actor: acting_user)
    if InvestorKycUpdate.call(investor_kyc: @investor_kyc, investor_user:, validate: investor_user, submitted: investor_user).success?
      # 4. Record the confirmation with the check's own keys (no journey change, no callbacks)
      KycVerificationStore.merge_verification(@investor_kyc, { "confirmed" => confirmation })
      notice = investor_user ? "KYC sent to the fund. The fund team has been notified." : "KYC marked as submitted."
      redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]), notice:
    else
      redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]),
                  alert: "KYC not sent: #{@investor_kyc.errors.full_messages.to_sentence.presence || 'please try again'}"
    end
  end

  # POST /investor_kycs/:id/check_again
  # Runs the document check again on what is saved (the status bar's "Check again", e.g. after "could not run")
  def check_again
    authorize(@investor_kyc)
    gate = KycVerificationGate.new(@investor_kyc)
    url_opts = { signed_id: params[:signed_id] }
    # A check under way already covers what is saved: pressing again must not start a second one
    return redirect_to(investor_kyc_url(@investor_kyc, url_opts), notice: "Your documents are being checked.") if gate.state == :running

    run_id = start_verification_run(@investor_kyc, current_user || @signed_id_user)
    notice = run_id ? "Checking your documents…" : "There is nothing to check for this KYC."
    redirect_to investor_kyc_url(@investor_kyc, url_opts.merge(verify_run: run_id)), notice:
  end

  # POST /investor_kycs/:id/reopen
  # Staff re-open a submitted or verified KYC so the investor can edit it and send it again. A verified KYC is
  # unverified first. With email_investor=1 (the popup's tick) the investor is emailed a fresh link; without it
  # nobody is told and the KYC goes back to Draft Saved.
  def reopen
    authorize(@investor_kyc)
    # Nothing is left of a verification, whichever way it is re-opened. Never blocked by missing details, as UnVerify isn't
    email_investor = params[:email_investor] == "1"
    @investor_kyc.assign_attributes(verified: false, verified_by_id: nil, submission_status: "completed") if @investor_kyc.verified
    # Without the email this one save also puts the KYC back to Draft Saved. Said here and not left to
    # InvestorKycAction#save, which only does it when completed_by_investor was ticked (not so on some older KYCs)
    @investor_kyc.assign_attributes(completed_by_investor: false, submission_status: "draft_saved", submitted_at: nil) unless email_investor

    # 1. Through the same operation as UnVerify, so the audit trail and the journey record it. Once only: each run
    #    starts the bank and PAN checks. A submitted KYC sent back with an email has nothing to save here
    if @investor_kyc.changed?
      tag_bank_change(@investor_kyc)
      saved = InvestorKycUpdate.call(investor_kyc: @investor_kyc, investor_user: false, validate: false).success?
      return redirect_to(investor_kyc_url(@investor_kyc), alert: "KYC not re-opened: #{@investor_kyc.errors.full_messages.to_sentence}") unless saved
    end

    # 2. With the email: Link Sent, and a fresh link to the investor
    return redirect_to(investor_kyc_url(@investor_kyc), reopened_with_email_flash) if email_investor

    # The last "sent on … by …" no longer describes the KYC: keep it in the history only (R6)
    KycVerificationStore.archive_confirmation(@investor_kyc)
    # What the investor asked for is done
    KycUpdateRequest.clear(@investor_kyc)
    redirect_to investor_kyc_url(@investor_kyc), notice: "KYC re-opened. It can be edited and sent again."
  end

  # GET /investor_kycs/:id/verification_status
  # The document check's state for the show page's status bar and its popups (and API callers). Names only —
  # never the values read off the documents (V19).
  def verification_status
    authorize(@investor_kyc)
    gate = KycVerificationGate.new(@investor_kyc)
    investor_user = (current_user || @signed_id_user)&.curr_role_investor? || @signed_id_user.present?
    respond_to do |format|
      # The bar's turbo-frame, for the show page's verification-watch controller
      format.html do
        render partial: "investor_kycs/verification_bar",
               locals: { investor_kyc: @investor_kyc, gate:, investor_facing: investor_user, signed_id: params[:signed_id] }
      end
      format.json do
        render json: { state: gate.state, version: gate.version, run_id: gate.run_id, checked_at: gate.checked_at,
                       issues: gate.issues, notes: gate.notes, unchecked_documents: gate.unchecked_documents,
                       form_errors: gate.form_errors, sendable: gate.sendable?(investor: investor_user),
                       not_sendable_reason: gate.not_sendable_reason(investor: investor_user),
                       acknowledgement_required: gate.acknowledgement_required?, auto_popup: gate.auto_popup,
                       confirmation: gate.confirmation }
      end
    end
  end

  # GET /investor_kycs/investor_pending
  # Dashboard for logged-in investors showing outstanding KYC requests.
  def investor_pending
    authorize InvestorKyc, :investor_pending?
    @investor_kycs = InvestorKyc
                     .pending_investor
                     .for_investor(current_user)
                     .includes(:entity, :investor)
    @bread_crumbs = { 'Pending KYC Requests': investor_pending_investor_kycs_path }
  end

  # GET /investor_kycs/1/edit_reporting_fields
  # This action is used to edit the reporting fields of an InvestorKyc
  # It renders a form for updating the reporting fields, which are custom fields associated with the KYC
  def edit_reporting_fields
    authorize(@investor_kyc)
    url = update_reporting_fields_investor_kyc_path(@investor_kyc)
    render "form_custom_fields/reporting_fields_form", locals: { object: @investor_kyc, url: url }
  end

  # PUT /investor_kycs/1/update_reporting_fields
  # This action updates the reporting fields of an InvestorKyc and nothing else
  def update_reporting_fields
    investor_user = current_user.curr_role_investor?
    @investor_kyc.json_fields.merge!(investor_kyc_params["properties"] || {})

    respond_to do |format|
      if @investor_kyc.save(validate: investor_user)
        format.html { redirect_to investor_kyc_url(@investor_kyc), notice: "Reporting Fields updated successfully." }
        format.json { render :show, status: :ok, location: @investor_kyc }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @investor_kyc.errors, status: :unprocessable_entity } # phase 9 (#19 X51): `result` was undefined here (NameError 500)
      end
    end
  end

  # Verify never checks that the KYC is complete: a fund verifies an old KYC as it stands, even with mandatory
  # (starred) fields or the PAN / Address Proof uploads blank. InvestorKycUpdate saves a fund user's change with
  # validate: false, and that is deliberate — do not add a required-details or validation check here
  # (product decision, Dec 2026). The stars on the KYC form tell staff what the investor owes, not what Verify needs.
  def toggle_verified
    # X12 — the popup posts intent=verify: a second click on an already verified KYC changes nothing (no UnVerify)
    if params[:intent] == "verify" && @investor_kyc.verified
      return respond_to do |format|
        format.html { redirect_to investor_kyc_url(@investor_kyc), notice: "Investor kyc was successfully verified." }
        format.json { render :show, status: :ok, location: @investor_kyc }
      end
    end

    investor_user = current_user.curr_role_investor?
    new_verified = !@investor_kyc.verified
    new_status   = new_verified ? "verified" : "completed"
    @investor_kyc.assign_attributes(
      verified: new_verified,
      verified_by_id: new_verified ? current_user.id : nil,
      submission_status: new_status
    )
    status = new_verified ? "verified" : "unverified"
    # M14 — the verifier is the one who confirms an awaiting bank change (guard ②); H11 — the only approver verifying
    # their own change is recorded as such
    tag_bank_change(@investor_kyc)
    @investor_kyc.bank_change_only_approver = new_verified && policy(@investor_kyc).bank_change_only_approver?

    result = InvestorKycUpdate.call(investor_kyc: @investor_kyc, investor_user:)
    respond_to do |format|
      if result.success?
        format.html { redirect_to(*verified_redirect(new_verified, status)) }
        format.json { render :show, status: :ok, location: @investor_kyc }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @investor_kyc.errors, status: :unprocessable_entity } # phase 9 (#19 X51): `result` was undefined here (NameError 500)
      end
    end
  end

  def generate_docs
    if params["_method"] == "patch"

      if params[:document_template_ids].present? && Date.local_parse(params[:start_date]) <= Date.local_parse(params[:end_date])
        KycDocGenJob.perform_later(@investor_kyc.id, params[:document_template_ids],
                                   params[:start_date], params[:end_date], current_user.id)

        job_started_flash("Document generation")
        redirect_to investor_kyc_path(@investor_kyc)
      else
        redirect_to request.referer, alert: "Invalid dates or document template."
      end
    end
  end

  def generate_all_docs
    # We get a ransack query for the KYCs for which we want to generate the docs
    @q = InvestorKyc.ransack(params[:q])
    # Get the kycs for the query
    @investor_kycs = policy_scope(@q.result.distinct).includes(:entity, :investor)
    if request.post?
      if params[:document_template_ids].present? && Date.local_parse(params[:start_date]) <= Date.local_parse(params[:end_date])
        # Send the kyc ids, document template ids, start date and end date to the job
        KycDocGenJob.perform_later(@investor_kycs.pluck(:id), params[:document_template_ids], params[:start_date], params[:end_date], current_user.id, entity_id: params[:entity_id])

        job_started_flash("Document generation")
        redirect_to investor_kycs_url(q: params[:q].to_unsafe_h)
      else
        redirect_to generate_all_docs_investor_kycs_url(q: params[:q].to_unsafe_h), alert: "Invalid dates or document template."
      end
    end
  end

  def generate_new_aml_report
    authorize(@investor_kyc)
    @investor_kyc.generate_aml_report(current_user.id)
    redirect_to investor_kyc_url(@investor_kyc), notice: "AML report generation initiated."
  end

  def override_aml_status
    authorize(@investor_kyc)
    new_status = params[:aml_status]
    reason = params[:aml_override_reason].to_s.strip

    if InvestorKyc::AML_STATUSES.exclude?(new_status) || reason.blank?
      redirect_to(investor_kyc_url(@investor_kyc), alert: "Please select a status and provide a reason for the override.")
      return
    end

    started_at = Time.current
    @investor_kyc.override_aml_status!(status: new_status, reason:)
    # Cleared → "Clear AML match" done; confirmed as a match → it moves back there
    # Worked examples H10 — openspec/changes/investor-kyc-journey/design.md#worked-examples
    if new_status == "potential_match"
      @investor_kyc.journey_undo_evaluate(note: "AML match confirmed", started_at:, actor: current_user)
    else
      @investor_kyc.journey_progress!(actor: current_user)
    end
    redirect_to investor_kyc_url(@investor_kyc), notice: "AML status overridden."
  end

  # DELETE /investor_kycs/1 or /investor_kycs/1.json
  def destroy
    @investor_kyc.destroy

    respond_to do |format|
      format.html { redirect_to investor_kycs_url, notice: "Investor kyc was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  # After Verify, open the KYC on its Commitments tab with the "KYC verified" popup (investor_kycs/_verified_modal),
  # since a verified KYC is what lets those commitments generate their agreements. UnVerify keeps the plain redirect.
  def verified_redirect(new_verified, status)
    notice = "Investor kyc was successfully #{status}."
    return [investor_kyc_url(@investor_kyc), { notice: }] unless new_verified && @investor_kyc.entity.is_fund?

    [investor_kyc_url(@investor_kyc, tab: "commitments-tab"), { notice:, flash: { kyc_verified: true } }]
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_investor_kyc
    # A lookup step's link is already resolved and checked (SignedKycLink#resolve_signed_kyc_link)
    if params[:signed_id].present? && @signed_id_user.nil?
      find_by_signed_id_for_user(params[:signed_id])
      return render_invalid_signed_link unless @investor_kyc
    end
    @investor_kyc ||= InvestorKyc.find(params[:id])
    authorize(@investor_kyc)
    @bread_crumbs = { KYCs: investor_kycs_path }
    add_stakeholder_crumb
    @bread_crumbs[@investor_kyc.full_name.to_s] = investor_kyc_path(@investor_kyc, **kyc_link_params)
  end

  # The stakeholder crumb leads to the fund's page for the investor: investors (signed in or from the KYC link)
  # don't get it
  def add_stakeholder_crumb
    return if @investor_kyc.investor.blank? || pundit_user&.curr_role_investor? || params[:signed_id].present?

    @bread_crumbs[@investor_kyc.investor.investor_name.to_s] = investor_path(@investor_kyc.investor)
  end

  # Where to send the user after a doc-first upload. Only go through the processing spinner
  # when an extraction job was actually enqueued: with no enabled KycDocExtractorAgent no job
  # runs, nothing ever marks extraction done, and the spinner would wait forever.
  def doc_first_next_url(investor_kyc, signed_id: nil)
    signed_id = signed_id.presence

    # Submitted with no files: there is nothing to extract, so skip the job and the spinner and
    # return to the upload form. exists? queries the DB, so blank entries never saved don't count.
    unless investor_kyc.documents.exists?
      flash[:alert] = "Upload at least one document, or choose Fill Form Manually."
      return edit_investor_kyc_url(investor_kyc, skip_lookup: 1, signed_id:)
    end

    if enqueue_doc_extraction_for(investor_kyc, signed_id:)
      processing_investor_kyc_url(investor_kyc, signed_id:)
    else
      # skip_doc_first stops the edit page from showing the upload wizard again.
      edit_investor_kyc_url(investor_kyc, skip_doc_first: 1, signed_id:)
    end
  end

  # Enqueues KycDocExtractorJob; returns false (and enqueues nothing) when the entity has
  # no enabled KycDocExtractorAgent.
  def enqueue_doc_extraction_for(investor_kyc, signed_id: nil)
    agent = investor_kyc.entity.agents.find_by(agent_type: "KycDocExtractorAgent", enabled: true)
    return false unless agent

    redirect_url = edit_investor_kyc_url(investor_kyc, doc_first_done: 1, signed_id: signed_id.presence)
    # Clear any unconsumed marker from an earlier run before this run can write its own.
    KycDocExtractorJob.clear_redirect(investor_kyc.id)
    KycDocExtractorJob.perform_later(investor_kyc.id, agent.id, redirect_url)
    true
  end

  # Returns true when the doc-first upload form should be shown instead of the regular KYC edit form.
  def doc_first_wizard_for_edit?
    return false if params[:skip_doc_first].present?
    # Extraction has already run for this upload; going back to the upload form would loop.
    return false if params[:doc_first_done].present?
    return false if @investor_kyc.submission_completed? || @investor_kyc.submission_verified?
    return false unless @investor_kyc.entity.entity_setting.kyc_doc_first_wizard?
    return false unless @investor_kyc.entity.support_agents.kyc_doc_extractor_agent?

    # Only show the upload form when no documents have been attached yet.
    @investor_kyc.documents.empty?
  end

  # Accepts only the documents nested attributes from the doc-first upload form.
  # The param key depends on the KYC subtype (IndividualKyc → :individual_kyc, etc.)
  def doc_first_upload_params
    param_name = if params[:individual_kyc].present?
                   :individual_kyc
                 elsif params[:non_individual_kyc].present?
                   :non_individual_kyc
                 else
                   :investor_kyc
                 end
    return ActionController::Parameters.new.permit! if params[param_name].blank?

    params.require(param_name).permit(documents_attributes: Document::NESTED_ATTRIBUTES)
  end

  # Starts the document check after a Save, when the extractor is on and this KYC's form has rules.
  # The run is recorded as running before the job is queued, so the page the save opens already shows it.
  # @return [String, nil] the run id (for ?verify_run=), or nil when nothing is checked
  def start_verification_run(investor_kyc, user)
    gate = KycVerificationGate.new(investor_kyc)
    return nil unless gate.extractor_active? && gate.rules.any? && gate.agent

    run_id = KycVerificationStore.start_run(investor_kyc)
    KycDocExtractorJob.perform_later(investor_kyc.id, gate.agent.id, nil, user&.id, "verify", run_id)
    run_id
  end

  # Why Send To Fund is refused, or nil to go ahead: the same rules the popup applies (section 5.5)
  def send_to_fund_refusal(gate, investor_user)
    return "Send To Fund is not available for this KYC." unless gate.extractor_active?
    return "This KYC has already been sent." if gate.sent?
    return gate.not_sendable_reason(investor: investor_user) unless gate.sendable?(investor: investor_user)
    return "Tick the confirmation to send the KYC." unless params[:confirm_details] == "1"
    # Issues, an unfinished check or a check that could not run: the sender types "confirm" to send anyway
    return %(The documents have open issues: type "confirm" to send anyway.) if gate.acknowledgement_required? && params[:typed_confirm].to_s.strip.casecmp("confirm") != 0

    nil
  end

  def resolve_status_transition(submit_action, investor_user:)
    if submit_action == "final"
      { submission_status: "completed", submitted_at: Time.current }
    elsif investor_user && (@investor_kyc.submission_not_sent? || @investor_kyc.submission_link_sent?)
      { submission_status: "draft_saved" }
    else
      {}
    end
  end

  # Only allow a list of trusted parameters through.
  def investor_kyc_params
    param_name = if params[:individual_kyc].present?
                   :individual_kyc
                 elsif params[:non_individual_kyc].present?
                   :non_individual_kyc
                 else
                   :investor_kyc
                 end

    return ActionController::Parameters.new.permit! if params[param_name].blank?

    # E: the policy lists the fields this user may send. M14 K6 — the record's policy once the KYC is loaded, so
    # verified / bank_verified follow this user's rights on THIS KYC (E11, E12); the class before that (create)
    params.require(param_name).permit(policy(@investor_kyc || InvestorKyc).permitted_attributes)
  end

  # M14 X7 — a blocked maker's Verify (page, URL or JSON) gets the reason; anything else: the app-wide denial
  def deny_access_or_explain_bank_change(exception)
    if action_name == "toggle_verified" && @investor_kyc && current_user && policy(@investor_kyc).bank_change_maker_blocked?
      message = "You changed this KYC's bank details, so another KYC approver must verify it."
      Rails.logger.info { "Verify refused (bank change maker): investor_kyc #{@investor_kyc.id}, user #{current_user.id}" }
      return render(json: { error: message }, status: :forbidden) if api_request? || request.format.json?

      return redirect_to(investor_kyc_url(@investor_kyc), alert: message)
    end
    deny_access(exception)
  end

  # Sends the re-opened KYC back to the investor and says whether anyone could be emailed
  # @return [Hash] redirect_to's flash options
  def reopened_with_email_flash
    if send_back_to_investor(params[:message].presence, email_method: :notify_kyc_reopened).any?
      { notice: "KYC re-opened. The investor has been emailed a link to edit it." }
    else
      { alert: "KYC re-opened, but nobody was emailed: the investor has no approved users who can open this KYC and get KYC emails." }
    end
  end

  # The shared part of Request Updates and Re-open KYC: the KYC is open for the investor again, and they are emailed
  # @param msg [String, nil] the fund's message in the email
  # @param email_method [Symbol] which InvestorKycMailer email: the two say different things to the investor
  # @return [Array<User>] who was emailed
  def send_back_to_investor(msg, email_method:)
    # Taken before the KYC changes, so the review and sign-offs given before the request are reset
    started_at = Time.current
    @investor_kyc.update_columns(
      submission_status: "link_sent",
      link_sent_at: Time.current,
      completed_by_investor: false,
      submitted_at: nil
    )
    # update_columns skips callbacks: move the journey back to "Submit KYC" explicitly
    # Worked examples E10 — openspec/changes/investor-kyc-journey/design.md#worked-examples
    @investor_kyc.journey_undo_evaluate(note: "Updates requested", started_at:, actor: current_user)
    # The last "sent on … by …" no longer describes the KYC: keep it in the history only (R6)
    KycVerificationStore.archive_confirmation(@investor_kyc)
    # What the investor asked for is done
    KycUpdateRequest.clear(@investor_kyc)
    # Only the investor's contacts who can open this KYC, as for the KYC form email (InvestorKyc#send_kyc_form)
    @investor_kyc.notification_users.each do |user|
      InvestorKycNotifier.with(
        record: @investor_kyc,
        entity_id: @investor_kyc.entity_id,
        email_method:,
        msg:,
        user_id: user.id
      ).deliver_later(user)
    end
  end

  # M14 card ①, D5 — tag a KYC about to be saved with who is saving it and how (attr_accessors read by
  # BankDetailChangeGuard; never request params)
  def tag_bank_change(investor_kyc, actor: current_user || @signed_id_user)
    investor_kyc.bank_change_actor = actor
    investor_kyc.bank_change_source = bank_change_source_for_request
  end

  # "api" for a bearer-token or .json call (the LP mobile app, integrations), "screen" for the website
  def bank_change_source_for_request
    api_request? || request.format.json? ? "api" : "screen"
  end

  def commit_param
    params.require(:commit)
  end

  # U4: applies the per-field review. Sources are this KYC's own KRA/CKYC rows (looked up by source, so a
  # posted id can't point at another KYC's data or the wrong registry); unknown picks are ignored.
  def assign_reviewed_fields(review)
    sources = %w[kra ckyc].each_with_object({}) do |key, found|
      id = review["#{key}_id"]
      found[key] = @investor_kyc.kyc_datas.public_send(key).find(id) if id.present?
    end
    picks = review.permit(*InvestorKyc::REGISTRY_FIELDS.keys).to_h.select { |_, pick| %w[current kra ckyc].include?(pick) }
    @investor_kyc.assign_registry_fields(picks, sources)
  end

  # The steps after the lookup in this visit come back to the edit page with one of these: "Continue without
  # CKYC/KRA" (skip_lookup) and the document upload that follows it (skip_doc_first, doc_first_done)
  def past_registry_lookup?
    params[:skip_lookup].present? || params[:skip_doc_first].present? || params[:doc_first_done].present?
  end

  # E4/X8 (design D6): one-time token on the new-KYC lookup form -> the KYC it created, kept in the session (no
  # migration). Only the last few are kept, and a token is resolved through policy_scope, so it can only ever
  # point at a KYC this user may reach; anything else falls back to creating a KYC as before.
  def lookup_token
    params[:lookup_token].to_s.first(64).presence
  end

  # X9, X10 — the lookup form of a new KYC sent without an investor: the form again (HTML) or a 422 naming it (JSON)
  def render_investor_required
    respond_to do |format|
      format.html do
        @investor_kyc.errors.add(:investor_id, "must be chosen")
        flash.now[:alert] = "Please correct the highlighted details."
        render :new, status: :unprocessable_entity, locals: { form: "initial_form" }
      end
      format.json { render json: { investor_id: ["must be chosen"] }, status: :unprocessable_entity }
    end
  end

  def render_lookup_locked(message)
    respond_to do |format|
      format.html { redirect_to investor_kyc_path(@investor_kyc, **kyc_link_params), alert: message }
      format.json { render json: { error: message }, status: :unprocessable_entity }
    end
  end

  def lookup_params_with_token
    kyc_params = investor_kyc_params
    return kyc_params if kyc_params[:id].present? || lookup_token.nil?

    entry = (session[:kyc_lookup_tokens] || {})[lookup_token]
    investor_kyc = entry.is_a?(Hash) && policy_scope(InvestorKyc).find_by(id: entry["id"])
    investor_kyc ? kyc_params.merge(id: investor_kyc.id) : kyc_params
  end

  def remember_lookup_token(investor_kyc)
    return if lookup_token.nil? || !investor_kyc&.persisted?

    kept = (session[:kyc_lookup_tokens] || {}).to_a.last(LOOKUP_TOKENS_KEPT - 1).to_h
    session[:kyc_lookup_tokens] = kept.merge(lookup_token => { "id" => investor_kyc.id, "investor_id" => investor_kyc.investor_id,
                                                               "at" => Time.current.to_i })
  end

  # True when the new KYC's form type is not its KYC type's - the New KYC link's form after a switch to the other
  # KYC type on the new KYC screen - so its custom fields should not stay on the form. Only a new KYC can switch:
  # once saved, the KYC type and form are frozen
  def stale_kyc_form_type?(investor_kyc)
    name = investor_kyc.form_type&.name
    %w[IndividualKyc NonIndividualKyc].include?(name) && name != investor_kyc.type
  end

  # The form type a KYC of its type gets when none is chosen: the only one, or the one tagged Default - what a
  # blank Form Tag means in imports and Onboard Stakeholder too (FormType.for_blank_tag). nil when it is unclear.
  def default_kyc_form_type(investor_kyc)
    FormType.for_blank_tag(investor_kyc.entity.form_types.where(name: investor_kyc.type))
  end

  # The KYC Type is locked (shown greyed out, _form.html.erb) on an existing KYC, and on a new one whose link named
  # it - the KYC list's New KYC menu items all do (investor_kycs/_index.html.erb). kyc_type_locked marks a re-rendered
  # new KYC form (a failed Save) that was locked. A link without a type (the KYC-required emails' Login to Access, an
  # EOI's New KYC, edit_my_kyc) leaves it to pick on the new KYC screen. investor_kyc nil: the request alone
  def kyc_type_locked?(investor_kyc)
    return true if investor_kyc&.persisted?

    params[:kyc_type_locked].present? || (action_name == "new" && params.dig(:investor_kyc, :kyc_type).present?)
  end
  helper_method :kyc_type_locked?

  # Same for the form: locked on an existing KYC, and on a new one whose New KYC menu item named it
  # ("Individual (GIFT)" - shown when a KYC type has several forms)
  def kyc_form_locked?(investor_kyc)
    return true if investor_kyc&.persisted?

    params[:kyc_form_locked].present? || (action_name == "new" && params.dig(:investor_kyc, :form_type_id).present?)
  end
  helper_method :kyc_form_locked?

  # The new KYC screen's Form select options: the firm's form types for this KYC's type only. A generic
  # "InvestorKyc" form type (from before the Individual / Non Individual split) is never offered. An existing KYC
  # shows its own form greyed out instead (_form.html.erb): its form is frozen.
  def kyc_form_type_choices(investor_kyc)
    investor_kyc.entity.form_types.where(name: investor_kyc.type).order(:id).to_a
  end
  helper_method :kyc_form_type_choices

  # Sets the KYC type and form of a KYC about to be sent, from the popup's one choice (params[:kyc_form], see
  # InvestorKycsHelper#kyc_form_options). The KYC type comes from the form, so the two can't disagree.
  # @return [Boolean] false when nothing usable was chosen: no choice, or a form that is not one of the firm's KYC forms
  def apply_sent_kyc_form(investor_kyc)
    choice = params[:kyc_form].presence || investor_kyc.form_type_id
    # A request from outside the popup that names only a KYC type: the type's Default form, set on save
    return investor_kyc_params[:kyc_type].present? if choice.blank?

    # A KYC type the firm has no form for: the save picks the older shared form
    if InvestorKyc.kyc_types.value?(choice)
      investor_kyc.assign_attributes(kyc_type: choice, form_type: nil)
      return true
    end

    # A form type id: only the firm's own Individual / Non Individual KYC forms
    type_names = InvestorKycsHelper::KYC_FORM_TYPE_NAMES
    form_type = investor_kyc.entity.form_types.find_by(id: choice, name: type_names.values)
    return false if form_type.nil?

    investor_kyc.assign_attributes(form_type:, kyc_type: type_names.key(form_type.name))
    true
  end

  # Nothing was created or sent: back to the page the popup was on, saying why
  def refuse_kyc_form_choice
    message = "KYC not sent. Choose one of your KYC forms and try again."
    respond_to do |format|
      format.html { redirect_back_or_to(investor_kycs_path, alert: message) }
      format.json { render json: { error: message }, status: :unprocessable_entity }
    end
  end

  # The Form select reloads the page with ?form_type_id= (investor_kycs_controller.js form_type_changed). Applied
  # only for staff (InvestorKycPolicy#change_form_type?) and only when it is one of kyc_form_type_choices - another
  # firm's or the other KYC type's form type is ignored. In memory only; saving the KYC saves it.
  def apply_chosen_form_type(investor_kyc)
    # current_user guard: a magic-link visitor may have none, and the policy refuses a nil user by raising
    return if params[:form_type_id].blank? || current_user.nil? || !policy(investor_kyc).change_form_type?

    chosen = kyc_form_type_choices(investor_kyc).detect { |form_type| form_type.id == params[:form_type_id].to_i }
    investor_kyc.form_type = chosen if chosen
  end

  # E4: browser Back usually re-fetches the new-KYC page, which would hand out a fresh token. So a new lookup
  # form for an investor whose KYC this session started in the last LOOKUP_CONTINUE_WITHIN (and is not yet
  # submitted) carries that KYC's token, and the form says so with a "Start a separate KYC instead" link
  # (fresh=1). Returns [token, continuing_kyc or nil].
  def new_kyc_lookup(investor_kyc)
    @new_kyc_lookup ||= if lookup_token
                          [lookup_token, nil] # the same form re-rendered after an input error
                        else
                          token, kyc = recent_lookup_for(investor_kyc.investor_id)
                          [token || SecureRandom.urlsafe_base64(16), kyc]
                        end
  end

  def recent_lookup_for(investor_id)
    return if investor_id.blank? || params[:fresh].present?

    (session[:kyc_lookup_tokens] || {}).to_a.reverse_each do |token, entry|
      next unless entry.is_a?(Hash) && entry["investor_id"].to_i == investor_id.to_i &&
                  entry["at"].to_i > LOOKUP_CONTINUE_WITHIN.ago.to_i

      kyc = policy_scope(InvestorKyc).find_by(id: entry["id"])
      return [token, kyc] if kyc && !kyc.verified && !kyc.submission_completed? && !kyc.submission_verified?
    end
    nil
  end

  # CKYC 1.0 (restored from before #1980): E6 no 10-digit mobile -> no call; X3 a pending OTP is shown again, not
  # re-sent; H6 several records -> choose one; H2 one record -> OTP screen
  def fetch_ckyc_data_v1(compare_path)
    # A business has no OTP: CKYC checks its date of incorporation, so that is what it needs, not a mobile
    if @investor_kyc.non_individual? && @investor_kyc.birth_date.blank?
      # the comparison opens only with some CKYC/KRA data; without any it would replace this message with its own
      return redirect_to(@investor_kyc.kyc_datas.exists? ? compare_path : edit_investor_kyc_path(@investor_kyc), alert: CkycKraService::CKYC_BUSINESS_NEEDS_DOI)
    end

    # D7: the mobile typed on the lookup form is on the CKYC data row (CkycKraService#fetch_ckyc_data), never in the address
    @ckyc_data = ActiveRecord::Base.connected_to(role: :writing) { CkycKraService.new.fetch_ckyc_data(@investor_kyc, create: true) }
    phone = @ckyc_data&.phone
    if !@investor_kyc.non_individual? && (phone.blank? || phone.length != 10)
      no_mobile = "A 10-digit mobile number is needed to send the CKYC OTP."
      # E7 (D7): the mobile is typed on the CKYC data form (the email link opens it too)
      return redirect_to(edit_kyc_data_path(@ckyc_data, back_to: compare_path, **kyc_link_params), alert: no_mobile) if @ckyc_data&.persisted?
      return redirect_to(edit_investor_kyc_path(@investor_kyc, lookup: 1, **kyc_link_params), alert: no_mobile) if @signed_kyc_link

      # the comparison opens only with some CKYC/KRA data; without any it would replace this message with its own
      return redirect_to(@investor_kyc.kyc_datas.exists? ? compare_path : edit_investor_kyc_path(@investor_kyc), alert: no_mobile)
    end

    ActiveRecord::Base.connected_to(role: :writing) do
      UserAlert.new(message: "Initialising CKYC Data Object...", user_id: current_user.id, level: "info").broadcast if current_user.present?

      # a refresh / Back on this GET must not send another OTP while one is still pending
      if (pending_request_id = @ckyc_data&.pending_otp_request_id)
        flash.now[:notice] = "An OTP was already sent to #{@ckyc_data.masked_phone}. Enter it below, or use Resend OTP."
        return render "kyc_datas/enter_ckyc_otp", locals: { ckyc_data: @ckyc_data, request_id: pending_request_id, back_to: compare_path }
      end

      UserAlert.new(message: "Searching CKYC Data...", user_id: current_user.id, level: "info").broadcast if current_user.present?

      @ckyc_success, @ckyc_msg, @request_id = if @ckyc_data.present?
                                                CkycKraService.new.search_ckyc_data_and_send_otp(@ckyc_data)
                                              else
                                                [false, "CKYC data creation failed.", nil]
                                              end
    end

    if @ckyc_data&.status == KycData::MULTIPLE_FOUND
      # no banner: the choose page says how many records there are (as KycDatasController#send_ckyc_otp)
      redirect_to choose_ckyc_record_kyc_data_path(@ckyc_data, back_to: compare_path)
    elsif @ckyc_success && @request_id.blank?
      # A business: its record was downloaded with the date of incorporation, no OTP
      redirect_to compare_path, notice: @ckyc_msg
    elsif @ckyc_success
      flash.now[:notice] = @ckyc_msg
      render "kyc_datas/enter_ckyc_otp", locals: { ckyc_data: @ckyc_data, request_id: @request_id, back_to: compare_path }
    else
      redirect_to compare_path, alert: @ckyc_msg
    end
  end

  # E2: format checks on the initial form's lookup inputs. With KRA on and CKYC off the date of birth is required
  # (E1); with CKYC on it stays optional, as CKYC 2.0 has it. A value that is present must be usable.
  def registry_input_errors(entity)
    errors = []
    pan = KycData.normalize_value_for(:PAN, investor_kyc_params[:PAN])
    errors << [:PAN, "must look like ABCDE1234F (5 letters, 4 digits, 1 letter)"] unless pan.match?(/\A[A-Z]{5}[0-9]{4}[A-Z]\z/)

    # E5: CKYC 1.0 sends the OTP to this mobile; a blank one is asked for again at the CKYC step (E6)
    if entity.permissions.enable_ckyc? && !Ckyc.v2? && investor_kyc_params[:phone].present?
      phone = KycData.normalize_value_for(:phone, investor_kyc_params[:phone])
      errors << [:phone, "must be a 10-digit mobile number"] unless phone.length == 10
    end

    dob = investor_kyc_params[:birth_date]
    if entity.permissions.enable_kra?
      # E1: KRA can't be asked without a date of birth (date of incorporation for companies); skipping is still allowed
      if dob.blank? && !entity.permissions.enable_ckyc?
        errors << [:birth_date, "is required for KRA"]
      elsif parse_date(dob)&.future?
        errors << [:birth_date, "can't be in the future"] # X1
      end
    end
    errors
  end

  def parse_date(value)
    Date.parse(value.to_s)
  rescue Date::Error
    nil
  end
end
