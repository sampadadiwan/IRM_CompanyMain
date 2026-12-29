class DocumentsController < ApplicationController
  include ActiveStorage::SetCurrent
  include DocumentHelper
  # Saves from the Quick add popup (quick=1) answer as a turbo stream; see create_quick_document
  include QuickCaptureResponder

  skip_before_action :verify_authenticity_token, :authenticate_user!, :set_current_entity, only: %i[signature_progress]
  before_action :set_document, only: %w[show row_actions list_row update destroy edit send_for_esign fetch_esign_updates force_send_for_esign cancel_esign extend_esign_expiry send_esign_reminder send_document_notification resend_for_esign show_email_list verify_accessibility run_fix]
  # Before the NDA gate, which reads the folder_id this fills in
  around_action :with_record_folder, only: [:folder]
  # Changed: Added NDA gate for LP folder access.
  # Why: Module 2 — LPs must accept an NDA before viewing NDA-protected folder contents.
  before_action :ensure_nda_accepted, only: [:folder]
  # H6 — bulk_actions is not exempt: WithBulkActions#bulk_actions authorizes Document :bulk_actions? first
  # H1 — approve is not exempt either: it authorizes the folder tree or the firm-wide bulk approval
  after_action :verify_authorized, except: %i[index search investor folder signature_progress download show_email_list]
  after_action :verify_policy_scoped, only: []

  def signature_progress
    if zoho_webhook?
      # CapHive's platform Zoho account posts here; companies with their own account post to
      # ZohoSignWebhooksController. Verified, then applied in the background so Zoho gets its 200
      # within its 5 second limit (E33).
      unless ZohoEsignHelper.verify_signature(request.raw_post, request.headers["X-ZS-WEBHOOK-SIGNATURE"], ZohoSignAccount.platform.webhook_secret)
        Rails.logger.warn "Zoho Sign webhook signature verification failed"
        return render json: "Invalid signature", status: :unauthorized
      end

      # L9-2 — a byte-identical resend of a verified body is acknowledged but not applied again
      ZohoWebhookJob.perform_later(nil, request.raw_post) if ZohoEsignHelper.claim_webhook_body(request.raw_post)
    else
      # M1 — DocuSign and Digio posts were applied unverified (a forged "completed"/"voided"/"signed")
      return render json: "Unauthorized", status: :unauthorized unless esign_webhook_authentic?

      # Check response  - if contains proper info then update doc esign status
      # if not then just respond with 200 OK. The URL's secret is not passed on (esign logs).
      EsignHelper.update_signature_progress(params.except(:webhook_token))
    end
    # Always respond with 200 OK - Expected from Digio
    render json: "Ok"
  end

  def fetch_esign_updates
    DocumentEsignUpdateJob.new.perform(@document.id, current_user.id)
    redirect_to [@document, { tab: "signatures-tab" }], notice: "Fetching Updates for eSignatures"
  end

  # GET /documents or /documents.json
  def index
    @bread_crumbs = { Documents: documents_path }
    fetch_rows

    # If card view is requested then we paginate the results
    @pagy, @documents = pagy(@documents, limit: params[:per_page]) if (params[:card_view].to_s.downcase == "true") && params[:all].blank?
    # M10 — render only a template the app itself links to (the e-signature stats cards); a blank value
    # is the plain index, anything else is a 404 rather than a render of a request-named template
    # (M10-X2, M10-H2)
    template = params[:template].presence || "index"
    return head(:not_found) unless INDEX_TEMPLATES.include?(template)

    render template
  end

  # M10 — templates documents#index may render: the default list and the e-signatures page
  INDEX_TEMPLATES = %w[index /e_signatures/e_signatures].freeze

  # L14 — owner types ?owner_type= may name on the documents list: every owner type stored on documents
  # in production, plus the models that include WithFolder (has_many :documents, as: :owner) and the
  # KYC subclasses a KYC page may name
  DOCUMENT_OWNER_TYPES = %w[AggregatePortfolioInvestment Allocation AmlReport Approval ApprovalResponse
                            CapitalCall CapitalCommitment CapitalDistribution CapitalDistributionPayment
                            CapitalRemittance CustomNotification Deal DealActivity DealInvestor Entity
                            ExchangeRate ExpressionOfInterest Fund FundLedgerJournal FundRatio IncomingEmail Interest
                            IndividualKyc InvestmentOpportunity Investor InvestorKyc KpiReport Loan
                            NonIndividualKyc Offer OptionPool
                            PortfolioCashflow PortfolioInvestment PortfolioReport PortfolioReportTemplate
                            SecondarySale SupportAgent Task].freeze

  def folder
    if params[:folder_id].present?
      @folder = Folder.find(params[:folder_id])
      @entity = @folder.entity

      @documents = if @folder.entity_id == current_user.entity_id
                     policy_scope(Document)
                   elsif !current_user.investor_advisor? || Pundit.policy(current_user, @folder).show? || (@folder.owner && Pundit.policy(current_user, @folder.owner).show?) || Folder.for_investor(current_user, @entity).exists?(id: @folder.id)
                     # Ensure that the IA user has access to the folder, as IAs can only access certain funds/deals etc
                     Document.for_investor(current_user, @folder.entity).not_template
                   else
                     Document.none
                   end

      # Search box and the LP "latest documents" list both cover the whole folder tree, not one folder
      search_tree = params[:search].present? || params[:latest_first].present?

      @documents = if search_tree
                     folder_tree_documents(@documents)
                   elsif params[:no_folders].present? || (params[:show_root_docs].presence && current_user.has_cached_role?(:company_admin) && current_user.entity_id == @entity.id)
                     # if the user is company admin and viewing his own company data then the tree view wil render fullt and we fetch only the root docs
                     @documents.where(folder_id: params[:folder_id])
                   elsif params[:show_root_docs].presence
                     # if the user is an investor he should only see the tree view for the docs he has access to (no matter if he is company admin of his own company or not)
                     folder_ids = Folder.descendants_of(params[:folder_id]).pluck(:id) + [params[:folder_id].to_i]
                     @documents.where(folder_id: folder_ids)
                   else
                     @documents.joins(:folder).merge(Folder.descendants_of(params[:folder_id]))
                     # @documents = @documents.or(Document.where(folder_id: params[:folder_id]))
                   end
      # The panel lists only what the user could open (DocumentPolicy#show?) - nothing else
      @documents = only_documents_user_can_open(@documents)
      # Newest docs first
      @documents = @documents.includes(:folder)
      @documents = if params[:documents_as_tags].present?
                     @documents.order(name: :asc)
                   else
                     @documents.order(id: :desc)
                   end

      # Tree-wide lists span many folders: retitle the panel and show each doc's folder
      @docs_title = if params[:search].present?
                      "Search results"
                    elsif params[:latest_first].present?
                      "Latest Documents"
                    end
      @show_doc_folder = search_tree

    else
      # Newest docs first
      @documents = Document.none
    end

    @no_folders = false
    render "index"
  end

  def verify_accessibility
    if @document.file.present?
      PdfAccessibilityCheckJob.perform_later(@document.id, current_user.id)
      redirect_to document_url(@document), notice: "PDF accessibility verification enqueued. You will receive an alert with the results shortly."
    else
      redirect_to document_url(@document), alert: "Document does not have an attached file to verify."
    end
  end

  def investor
    # Every link here passes entity_id; without it the page raised NoMethodError on nil (500) - 400 instead
    params.require(:entity_id)
    if params[:entity_id].present?
      @entity = Entity.find(params[:entity_id])
      @documents = Document.for_investor(current_user, @entity)
    end

    @documents = @documents.order(id: :desc)
    @no_folders = false
    render "index"
  end

  def search
    # S4: search is excluded from verify_authorized, so entity_id from the request was trusted as-is
    # and returned another tenant's documents. Only support may search another entity; everyone
    # else searches their own (every in-app search link already omits entity_id).
    # Worked example S4 — openspec/changes/fix-tenant-isolation-batch1/report.md#verification
    @entity = params[:entity_id].present? && current_user.support? ? Entity.find(params[:entity_id]) : current_user.entity
    query = params[:query]
    if query.present?
      @documents = DocumentIndex.filter(term: { entity_id: @entity.id })
                                .query(simple_query_string: { fields: DocumentIndex::SEARCH_FIELDS,
                                                              query:, default_operator: 'and' })

      @pagy, hits = pagy(@documents.page(params[:page]).objects)
      # Chewy gives nil for an indexed id whose row is gone
      ids = hits.to_a.compact.map(&:id)
      # Search narrows the Documents list, never shows more than it: a non-admin employee's list is
      # only their own uploads, so the firm-wide hits are re-checked against that same rule. Support
      # searching a client firm (S4) sees that firm's hits, as before.
      scope = current_user.support? ? Document.where(entity_id: @entity.id) : own_uploads_unless_admin(policy_scope(Document))
      # A relation (the index views join and page it), in the search's own order
      @documents = scope.where(id: ids).in_order_of(:id, ids)
      # @no_folders = true
      render "index"
    else
      redirect_to documents_path
    end
  end

  # GET /documents/1 or /documents/1.json
  def show
    ActiveRecord::Base.connected_to(role: :writing) do
      vb = ViewedBy.where(owner: @document, user: current_user, entity_id: @document.entity_id).first_or_initialize
      vb.count += 1
      vb.save
    end
  end

  def send_for_esign
    if @document.send_for_esign(user_id: current_user.id)
      redirect_to [@document, { tab: "signatures-tab" }], notice: "Document - #{@document.name} was queued for eSignature."
    else
      redirect_to [@document, { tab: "signatures-tab" }], notice: "Document was NOT sent for eSignature."
    end
  end

  def force_send_for_esign
    if @document.send_for_esign(force: params[:force], user_id: current_user.id)
      redirect_to [@document, { tab: "signatures-tab" }], notice: "Document - #{@document.name} was queued for eSignature."
    else
      redirect_to [@document, { tab: "signatures-tab" }], notice: "Document was NOT sent for eSignature."
    end
  end

  def resend_for_esign
    if @document.resend_for_esign?
      result = ResendDocumentForEsign.call(document: @document, user_id: current_user.id)
      if result.success?
        redirect_to [@document, { tab: "signatures-tab" }], notice: "Document - #{@document.name} was queued for eSignature."
      else
        redirect_to [@document, { tab: "signatures-tab" }], alert: "Document - #{@document.name} cannot be sent for eSignature - #{result[:errors]}"
      end
    else
      redirect_to [@document, { tab: "signatures-tab" }], alert: "Document - #{@document.name} cannot be sent for eSignature."
    end
  end

  def send_all_for_esign
    authorize(Document)
    if params[:folder_id].present?
      folder = Folder.find(params[:folder_id])
      authorize(folder, :send_for_esign?)
      EsignJob.perform_later(nil, current_user.id, folder_id: params[:folder_id])
      redirect_to request.referer, notice: "Documents under folder - #{folder.name} queued for eSignature"
    else
      redirect_to request.referer, alert: "Folder not found!"
    end
  end

  # allows to add a button to cancel esigning on document
  def cancel_esign
    eligible_for_update = true
    eligible_for_update = @document.last_status_updated_at.nil? || @document.last_status_updated_at < 900.seconds.ago if @document.entity.entity_setting.esign_provider == "Docusign"
    # update the esign status of the document before cancelling
    if @document.eligible_for_esign_update? && eligible_for_update
      begin
        EsignHelper.new(@document).update_esign_status
      rescue ZohoSignClient::Error => e
        # The recall below still runs; if Zoho is down it fails too and the user sees the error.
        Rails.logger.warn("eSign status refresh before cancel failed for document #{@document.id} - #{e.message}")
      end
      @document.reload
    end
    if @document.eligible_for_esign_update?
      EsignHelper.new(@document).cancel_esign
      if @document.esign_status.casecmp?("cancelled")
        redirect_to [@document, { tab: "signatures-tab" }], alert: "Document's eSignature(s) was cancelled"
      else
        redirect_to [@document, { tab: "signatures-tab" }], alert: "Error cancelling eSignature(s)"
      end
    else
      redirect_to [@document, { tab: "signatures-tab" }], alert: "Document's eSignature(s) cannot be cancelled - status is #{@document.esign_status}"
    end
  end

  # allows a button to push out the expiry of an already-sent Zoho eSign request
  def extend_esign_expiry
    result = EsignHelper.new(@document).extend_expiry(params[:expire_by])
    if result.success?
      redirect_to [@document, { tab: "signatures-tab" }], notice: result.message
    else
      redirect_to [@document, { tab: "signatures-tab" }], alert: result.errors
    end
  end

  # allows a button to trigger an immediate reminder email to whichever signer(s) are pending
  def send_esign_reminder
    if EsignHelper.new(@document).send_reminder
      redirect_to [@document, { tab: "signatures-tab" }], notice: "Reminder was sent to pending signer(s)"
    else
      redirect_to [@document, { tab: "signatures-tab" }], alert: "Error sending reminder"
    end
  end

  # GET shows the "Approve Generated Documents" form; POST approves, in the background, every unapproved
  # generated document of the user's firm in the date range (optionally one folder tree / owner type),
  # emailing the owners when notification=1.
  # H1: both verbs are authorized - the page names the folder, and the POST approves and emails.
  # Worked examples H1-1, H1-2, H1-3, H1-H, H1-H2, H1-X, H1-X2 — docs/security/security_review_2026_10.md#h1--bulk-document-approval
  def approve
    if params[:parent_folder_id].present?
      # One folder tree: the folder must be the user's firm's, and the user an approver (H1-2, H1-3).
      # The view shows @folder, so it is only loaded and shown once authorized.
      @folder = Folder.find(params[:parent_folder_id])
      authorize @folder, :approve_documents?
    else
      # The whole firm: approver employees and support only (H1-1, H1-X, H1-X2)
      authorize Document, :bulk_approve?
    end

    # GET: just the form
    return unless request.post?

    # The approver is always the signed-in user, never a user_id from the request
    options = params.to_unsafe_h.slice(:user_id, :notification, :owner_type, :parent_folder_id)
    options[:user_id] = current_user.id

    # Approves only inside the user's firm; the job re-checks the folder's firm (H1-4)
    DocumentApprovalJob.perform_later(current_user.entity_id, params[:start_date], params[:end_date], options)

    job_started_flash("Document approval")
    redirect_to documents_path
  end

  # GET /documents/new
  def new
    @document = Document.new(document_params)
    @bread_crumbs = { Documents: documents_path }
    @bread_crumbs[@document.owner.to_s] = polymorphic_path(@document.owner) if @document.owner.present?
    @bread_crumbs[:New] = nil

    @document.setup_folder_defaults
    setup_custom_fields(@document)
    authorize @document
  end

  # GET /documents/1/row_actions - the Edit / Delete items of a list row's Actions menu, loaded into the
  # row's lazy turbo-frame when that menu is first opened. Asking update?/destroy? here, for one row,
  # instead of while rendering the list keeps every row of the list free of permission queries.
  def row_actions
    render partial: "documents/row_actions", locals: { document: @document }
  end

  # GET /documents/name_pattern_help - the Template section's document naming panel
  # (documents/_name_pattern_help) for the "Document For" tag just picked on the form, so the token list
  # follows the tag without a reload. Read-only: an unsaved Document carrying the tag, owner type and the
  # pattern typed so far, which the panel re-renders into its input.
  def name_pattern_help
    authorize(Document, :index?)
    document = Document.new(entity_id: current_user.entity_id, template: true,
                            owner_tag: params[:owner_tag].presence, owner_type: params[:owner_type].presence,
                            json_fields: { GeneratedDocumentName::PATTERN_FIELD => params[:pattern].to_s })
    render partial: "documents/name_pattern_help", locals: { document: }
  end

  # GET /documents/1/list_row - this document's row of a Documents list (documents/_document), as the
  # current user sees it. The "document generated" toast (DocumentGeneratedAlert) fetches it to put a
  # job's new document at the top of the list already on the page, so the user need not refresh.
  def list_row
    render partial: "documents/document", locals: { document: @document, lp_view: current_user.curr_role == "investor" }
  end

  # GET /documents/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
    setup_custom_fields(@document)
  end

  # POST /documents or /documents.json
  def create
    return create_quick_document if quick_capture_request?

    @document = Document.new(document_params.except(:e_signatures_attributes))
    @document.entity_id = @document.owner&.entity_id || current_user.entity_id
    @document.user_id = current_user.id

    # SECURITY (finding H7): a document cannot be self-approved at creation — approval is granted
    # later via the approver-gated flow. And only company admins may publish a document
    # (public_visibility); reset it for anyone else. entity_id is set above, so the policy check
    # evaluates against the correct entity.
    @document.approved = false
    @document.approved_by_id = nil
    @document.public_visibility = false unless policy(@document).set_public_visibility?

    authorize @document

    respond_to do |format|
      ActiveRecord::Base.transaction do
        if @document.save
          # Create e-signatures after document is saved
          if document_params[:e_signatures_attributes].present?
            document_params[:e_signatures_attributes].each_value do |signature_attrs|
              next if signature_attrs['_destroy'] == 'true'

              @document.e_signatures.create!(
                label: signature_attrs['label'],
                signature_type: signature_attrs['signature_type'],
                notes: signature_attrs['notes']
              )
            end
          end

          format.html { save_and_upload }
          format.json { render :show, status: :created, location: @document }
        else
          format.html { render :new, status: :unprocessable_entity }
          format.json { render json: @document.errors, status: :unprocessable_entity }
        end
      end
    rescue ActiveRecord::RecordInvalid => e
      @document.errors.add(:base, "Failed to create signatures: #{e.message}")
      format.html { render :new, status: :unprocessable_entity }
      format.json { render json: @document.errors, status: :unprocessable_entity }
    end
  end

  def download
    rows = fetch_rows
    document_ids = rows.pluck(:id)
    DocumentDownloadJob.perform_later(params[:folder_id], current_user.id, document_ids:)
    # M11 D2 — a bulk document download (the count, not the names)
    SecurityEvents.record("data.exported", user: current_user, details: { what: "documents#download", name: "#{document_ids.size} documents" })
    redirect_to params[:back_to], notice: "You will be sent a download link for the documents in a few minutes."
  end

  # PATCH/PUT /documents/1 or /documents/1.json
  def update
    # SECURITY (finding H7): approval and public visibility are privileged and were previously
    # settable by plain mass assignment, letting any user with update? self-approve (bypassing the
    # approver workflow) or publish a document. Apply them here with their own authorization.
    apply_privileged_document_attrs!

    # Not for general consumption: the _form only shows this field when
    # document.template? && params[:debug].present?, but that's UI-only -- anyone with
    # ordinary update? rights on a template could otherwise PATCH pdf_conversion_engine
    # directly. Gate it server-side the same way, same pattern as the H7 attrs above.
    apply_pdf_conversion_engine!

    respond_to do |format|
      # SECURITY (finding H6): strip entity_id so an existing document cannot be relocated to
      # another tenant via mass assignment. entity_id is set once at #create (owner-derived) and
      # is immutable thereafter. NOTE: this only affects documents_controller — the portfolio
      # company's KPI magic-link upload uses nested documents_attributes (Document::NESTED_ATTRIBUTES)
      # on kpi_reports#update, a separate path that is intentionally left unchanged.
      # H7: approved/approved_by_id/public_visibility are applied above (gated), never mass-assigned.
      # pdf_conversion_engine is applied above (gated), never mass-assigned.
      journey_started_at = Time.current
      if @document.update(document_params.except(:entity_id, :approved, :approved_by_id, :public_visibility, :pdf_conversion_engine))
        evaluate_journey_if_notice_unapproved(journey_started_at)
        evaluate_journey_if_notice_approved
        format.html { save_and_upload }
        format.json { render :show, status: :ok, location: @document }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @document.errors, status: :unprocessable_entity }
      end
    end
  end

  def save_and_upload
    if params[:commit] == "Save & Upload More"
      fields = %w[entity_id owner_id owner_type description owner_tag orignal download printing]
      # From Quick add's More options: the next document goes into the same folder, not the record's main one
      from_quick_add = params[:source] == "quick_capture"
      fields << "folder_id" if from_quick_add
      dup = @document.duplicate(fields)
      redirect_to new_document_url({ document: dup.attributes.slice(*fields), source: ("quick_capture" if from_quick_add) }.compact), notice: "Document #{@document.name} was successfully saved. Please upload new document below."
    elsif params[:redirect_to].present?
      redirect_to params[:redirect_to], notice: "Document was successfully saved."
    elsif @document.owner
      redirect_to polymorphic_url(@document.owner, tab: "docs-tab", format: :html), notice: "Document was successfully saved."
    else
      redirect_to document_url(@document), notice: "Document was successfully saved."
    end
  end

  # DELETE /documents/1 or /documents/1.json
  def destroy
    @document.destroy

    respond_to do |format|
      format.html do
        if @document.owner
          redirect_to [@document.owner, { tab: "docs-tab" }], notice: "Document was successfully deleted."
        else
          redirect_to documents_url, notice: "Document was successfully deleted."
        end
      end
      format.json { head :no_content }
    end
  end

  def send_document_notification
    DocumentSender.send(@document, current_user.id, params[:custom_notification_id])

    redirect_to document_url(@document), notice: "Document will be sent to the email addresses as requested."
  rescue StandardError => e
    redirect_to document_url(@document), alert: e.message
  end

  # AI "Fix Me": kicks off TemplateFixAgent against this template document with
  # the user-described problem. Runs in the background — TemplateFixJob sends
  # a UserAlert when the resulting draft (or failure) is ready.
  def run_fix
    issue_description = params[:issue_description].to_s.strip
    if issue_description.blank?
      redirect_to document_url(@document), alert: "Please describe the issue before running Fix Me."
      return
    end

    support_agent = SupportAgent.find_or_create_by!(entity_id: current_user.entity_id, agent_type: "TemplateFixAgent") do |sa|
      sa.name = "Template Fix Agent"
      sa.category = "Ops"
      sa.llm_model = "gemini-helium"
      sa.enabled = true
    end

    TemplateFixJob.perform_later(
      support_agent_id: support_agent.id,
      document_id: @document.id,
      issue_description: issue_description,
      llm_model: params[:llm_model].presence,
      user_id: current_user.id
    )

    redirect_to document_url(@document), notice: "Fix Me is running in the background — you'll get a notification when it's done."
  end

  def share_by_email
    authorize @document, :share_by_email? # Authorize the action
    result = DocShareCreationService.wtf?(document: @document, emails: document_params[:emails], user_id: current_user.id)

    if result.success?
      redirect_to document_url(@document), notice: "Document shared successfully with selected emails."
    else
      redirect_to document_url(@document), alert: "Failed to share document: #{result.errors}"
    end
  end

  # One row per email that will actually go out, not per person: the same contact appears once
  # for each stakeholder they represent, because each of those emails carries a different cc
  # list. See docs/modules/notifications/document_notification_cc_resolution.md.
  def show_email_list
    @notification_recipients = @document.notification_recipients
  end

  # WithBulkActions#bulk_actions, plus a marker for the page it redirects back to: an approver sent
  # here by a journey's "Approve notices" step sees "approval started — close this tab" instead of
  # the "these still need approval" banner while the job runs (documents/_approval_hint).
  def bulk_actions
    super
    flash[:bulk_approve_started] = true if params[:bulk_action].to_s.casecmp?("approve")
  end

  private

  # The Quick add popup's Document tab: one file onto one record. Takes only the tab's own fields, so
  # approval, public visibility, emails and templates stay with the full form.
  def create_quick_document
    fields = params.require(:document).permit(:owner_type, :owner_id, :folder_id, :name, :tag_list, :file)
    # The record comes from the browser: through the user's scope and its own show?, never a bare find
    owner = QuickCaptureOwner.resolve(current_user, fields[:owner_type], fields[:owner_id])
    target = QuickCaptureDocument.new(current_user, owner)
    folder = target.folder_for(fields[:folder_id]) if target.accepted?
    return refuse_quick_document(owner, target, fields) unless folder

    @document = Document.new(fields.slice(:name, :tag_list, :file))
    @document.assign_attributes(owner:, folder:, entity_id: owner.entity_id, user_id: current_user.id)
    # Download / print settings as the full form starts with: the folder's; a KYC's file in its own format
    @document.setup_folder_defaults
    @document.orignal = true if @document.owner_type == "InvestorKyc"
    authorize @document, :create?

    @document.save ? respond_quick_saved(@document, :document) : respond_quick_invalid(@document, :document)
  end

  # Nothing to authorize yet: no usable record, or a folder that isn't one of its own. Never names a
  # record the user can't open.
  def refuse_quick_document(owner, target, fields)
    skip_authorization
    reason = if owner.nil?
               fields[:owner_id].blank? ? "document_personal" : "document_hidden"
             else
               target.accepted? ? "document_folder" : "document_unsupported"
             end
    respond_quick_refused(t("quick_capture.refused.#{reason}", record: owner.to_s))
  end

  # Documents anywhere in params[:folder_id]'s tree (e.g. the whole fund folder) that the user may
  # see, narrowed by the search box text if any. Used by the panel search and the LP latest list.
  def folder_tree_documents(accessible)
    # The folder and every folder below it - search never leaves this tree
    folder_ids = Folder.descendants_of(params[:folder_id]).pluck(:id) + [params[:folder_id].to_i]
    in_tree = accessible.where(folder_id: folder_ids)
    in_tree = in_tree.name_or_tags_matching(params[:search]) if params[:search].present?

    # for_investor joins access rights, so a doc granted twice would repeat; dedup by id in SQL
    # (an IN subquery, not DISTINCT over the wide documents row)
    Document.where(id: in_tree.select(:id))
  end

  # Use callbacks to share common setup or constraints between actions.
  # Zoho signs its webhooks with this header; an unsigned Zoho update is recognised by its payload.
  def zoho_webhook?
    request.headers["X-ZS-WEBHOOK-SIGNATURE"].present? ||
      (params.dig(:notifications, :operation_type).present? && params.dig(:requests, :request_id).present?)
  end

  # M1 — whether a DocuSign / Digio post really comes from the provider.
  # docs/security/security_review_2026_10.md "Authentication and session — Medium / Low", M1.
  def esign_webhook_authentic?
    # DocuSign Connect HMAC, checked whenever DocuSign sent one and this environment has its key.
    # DocuSign sends one X-DocuSign-Signature-N header per HMAC key on the account (N = 1, 2, …
    # while keys are rotated).
    signatures = (1..10).filter_map { |n| request.headers["X-DocuSign-Signature-#{n}"].presence }
    connect_key = Rails.application.credentials.dig(:esign, :docusign_connect_key)
    if signatures.any? && connect_key.present?
      expected = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", connect_key, request.raw_post))
      # M1-3 (happy half) — a valid HMAC is proof enough, with or without the URL token
      return true if signatures.any? { |signature| ActiveSupport::SecurityUtils.secure_compare(expected, signature) }
      # M1-3 — a forged or stale HMAC is refused once enforcement is on, whatever the URL says
      return false unless WebhookToken.accept_unauthenticated?("DocuSign Connect webhook", "HMAC signature mismatch")
    end

    # Digio, and DocuSign without HMAC: the per-environment secret in the callback URL (M1-H, M1-2)
    WebhookToken.accept?(params[:webhook_token], Rails.application.credentials.dig(:esign, :webhook_token), source: "eSign webhook")
  end

  def set_document
    @document = Document.find(params[:id])
    authorize @document
    @bread_crumbs = { Documents: documents_path }
    @bread_crumbs[@document.owner.to_s] = polymorphic_path(@document.owner) if @document.owner.present?
    @bread_crumbs[@document.name.to_s] = document_path(@document)
  end

  def entity_documents
    # We are trying to get documents that belong to some entity
    @entity = Entity.find(params[:entity_id])
    # Show all the documents for the investor for that entity
    @documents = Document.entity_documents(current_user, @entity.id)
  end

  def owner_documents
    # We are trying to get documents that belong to some entity
    @owner = nil
    if params[:owner_type].present? && params[:owner_id].present?
      # L14 — only a model documents are owned by (DOCUMENT_OWNER_TYPES); anything else is a 404 (L14-2)
      owner_class = ApplicationRecord.model_class_from_param(params[:owner_type], allowed: DOCUMENT_OWNER_TYPES)
      raise ActiveRecord::RecordNotFound, "Unknown owner type" unless owner_class

      # Show all the documents for the owner for that entity
      @owner = owner_class.find(params[:owner_id])
      @entity = @owner.entity

      @documents = if policy(@owner).show?
                     Document.owner_documents(@owner)
                   else
                     Document.none
                   end
      # An LP viewing a commitment/investor etc. does not see the stray import zips; the fund does
      fund_side = current_user.entity_id == @entity.id || (current_user.entity_type == "Group Company" && current_user.entity.child_ids.include?(@entity.id))
      @documents = @documents.not_import_archive unless fund_side || current_user.support?
    end
  end

  # Used for bulk actions and index
  def fetch_rows
    if params[:owner_id].present? && params[:owner_type].present?
      # This is typicaly for investors to view documents of a sale, offer, commitment etc
      owner_documents
    else
      # See your own docs
      @entity = current_user.entity
      @q = Document.ransack(params[:q])
      @documents = policy_scope(@q.result)
      authorize(Document)
    end

    if params[:folder_id].present?
      @folder = Folder.find(params[:folder_id])
      # in widgers card view if we only want to see the docs in the folder and not the subfolders then we send include_sub_folders as false
      @documents = if params[:include_sub_folders].to_s.downcase == "false"
                     @documents.where(folder_id: params[:folder_id])
                   else
                     @documents.joins(:folder).merge(Folder.subtree_of(params[:folder_id]))
                   end
    elsif params[:selected_folder_id].present?
      # selected_folder_id highlights the tree without scoping it; show only that folder's direct documents
      @folder = Folder.find(params[:selected_folder_id])
      @documents = @documents.where(folder_id: params[:selected_folder_id])
    end

    # Filter by owner_tag
    @documents = filter_params(@documents, :entity_id, :owner_id, :owner_type, :import_upload_id, :owner_tag)
    # This is specifically for non company_admins
    @documents = own_uploads_unless_admin(@documents)

    # Documents page search box: narrow this same list by name/tag, so it spans every folder
    if params[:search].present?
      @documents = @documents.name_or_tags_matching(params[:search])
      # Results mix folders: retitle the panel and show each doc's folder
      @docs_title = "Search results"
      @show_doc_folder = true
    end

    # Newest docs first
    @documents = @documents.includes(:folder).order(id: :desc)
    @documents
  end

  # Narrows a folder panel's list to the documents DocumentPolicy#show? lets current_user open.
  # The base lists are wider than show?: fund-side staff get every document of the firm, and an
  # LP's for_investor list includes generated documents still awaiting approval.
  def only_documents_user_can_open(documents)
    user = current_user
    if @folder.entity_id == user.entity_id
      # A company admin opens every document of their own firm
      return documents if user.enable_documents && user.has_cached_role?(:company_admin)

      # show? restated in SQL over the whole list (a folder tree can hold thousands of documents);
      # only the owners are checked in Ruby, once each
      DocumentPolicy.openable_by_firm_staff(user, documents)
    elsif user.investor_advisor?
      # for_investor already filtered a switched advisor's list through show?
      documents
    elsif user.enable_documents
      # The list is for_investor, so show? reduces to: public (opens regardless of approval), or
      # show_investor? (for_investor + not pending approval)
      documents.where(public_visibility: true).or(documents.not_pending_approval)
    else
      Document.where(id: DocumentPolicy.ids_user_can_open(user, documents))
    end
  end

  # The Documents list's own visibility rule: a company admin sees every firm document, anyone else
  # only the ones they uploaded. Shared by the list (fetch_rows) and the global search.
  def own_uploads_unless_admin(documents)
    current_user.has_cached_role?(:company_admin) ? documents : documents.where(user_id: current_user.id)
  end

  # Only allow a list of trusted parameters through.
  # SECURITY (finding H7): applies the privileged document attributes (approval + public
  # visibility) that must never be mass-assigned. Each change is authorized on its own and only
  # when the value actually changes, so an ordinary edit that merely re-submits an unchanged
  # public_visibility checkbox is not blocked for non-privileged editors. approved_by_id is always
  # set server-side, never trusted from the client. Raises Pundit::NotAuthorizedError otherwise.
  def apply_privileged_document_attrs!
    bool = ActiveModel::Type::Boolean.new

    if document_params.key?(:approved)
      approving = bool.cast(document_params[:approved])
      if approving != @document.approved
        authorize @document, approving ? :approve? : :unapprove?
        @document.approved = approving
        @document.approved_by_id = approving ? current_user.id : nil
      end
    end

    if document_params.key?(:public_visibility)
      make_public = bool.cast(document_params[:public_visibility])
      if make_public != @document.public_visibility
        authorize @document, :set_public_visibility?
        @document.public_visibility = make_public
      end
    end
  end

  # Internal debugging knob (docs/modules/documents/m365_graph_pdf_conversion.md,
  # docs/modules/documents/google_docs_pdf_conversion.md), not a feature for general editors: only
  # settable on a document that is already a template, and only when the request explicitly
  # carries params[:debug] -- mirrors the same gate the form field itself is rendered behind,
  # enforced here since the form-level gate alone is not a security boundary.
  def apply_pdf_conversion_engine!
    return unless document_params.key?(:pdf_conversion_engine)
    return unless @document.template? && params[:debug].present?

    @document.pdf_conversion_engine = document_params[:pdf_conversion_engine]
  end

  def document_params
    params.require(:document).permit(:name, :text, :entity_id, :video, :form_type_id, :tag_list, :template, :template_docs_to_append, :template_commitment_docs_to_append, :require_kyc_verified,
                                     :pdf_conversion_engine,
                                     :signature_enabled, :public_visibility, :send_email, :display_on_page, :embed,
                                     :download, :printing, :orignal, :owner_id, :owner_type, :owner_tag, :approved, :approved_by_id,
                                     :tag_list, :folder_id, :file, :force_esign_order, :as_of, :esign_expiration_days, :esign_reminder_period, :esign_email_reminders, properties: {}, e_signatures_attributes: %i[id user_id label signature_type notes _destroy], stamp_papers_attributes: %i[id tags sign_on_page notes note_on_page _destroy], emails: [])
  end

  # A record page's Documents tab names the record while it has no folder yet (DocumentHelper#record_documents_path):
  # its folder is created here, when the tab is opened, not on every first view of the page.
  def with_record_folder
    return yield if params[:folder_id].present? || params[:owner_id].blank?

    # The record comes from the browser: through the user's scope and its own show?, and fund-side only like the tab
    owner = QuickCaptureOwner.resolve(current_user, params[:owner_type], params[:owner_id])
    allowed = QuickCaptureDocument.accepts?(owner) && helpers.belongs_to_entity_id?(current_user, owner.entity_id)
    return head(:not_found) unless allowed

    # A GET reads from the replica, which may not have the new folder yet: stay on the primary for this request
    ActiveRecord::Base.connected_to(role: :writing) do
      params[:folder_id] = owner.document_folder.id
      yield
    end
  end

  # @return [void] NDA gate — redirects LP to acceptance screen if folder has an active NDA
  #   that the user has not yet accepted at the current version, or whose acceptance has expired.
  # Gate order: GP bypass → investor_ids lookup → exemption check (by investor_id) →
  #   revoked check → acceptance exists+accepted → version match → time expiry → pass.
  # Exemption is checked by investor_id, not user_id, so that if ANY InvestorAccess record
  #   for the user's investor is exempt, all users under that investor bypass the gate.
  # Version is checked before time because version mismatch is more actionable
  #   (LP needs to read the new document).
  # @see InvestorAccess#exempt_from_nda
  # @see NdaConfig#version
  def ensure_nda_accepted
    return if params[:folder_id].blank?

    @folder ||= Folder.find(params[:folder_id])

    return unless @folder.in_data_room?
    return if @folder.entity_id == current_user.entity_id

    nda_config = @folder.effective_nda_config
    return if nda_config.nil?
    return unless nda_config.enabled?

    investor_ids = InvestorAccess
                   .where(user_id: current_user.id, entity_id: nda_config.entity_id, approved: true)
                   .pluck(:investor_id)

    return if investor_ids.empty?

    # Stakeholder-level exemption — checks by investor_id so all users under an exempt
    # investor bypass the gate, even if the exempt flag is on a different user's record.
    return if InvestorAccess.exists?(investor_id: investor_ids, entity_id: nda_config.entity_id, approved: true, exempt_from_nda: true)

    # Changed: Module 9 — resolve whether the current user is a designated NDA signatory.
    # Why: Only signatories can accept/decline. Non-signatories must see the blocked page
    #   instead of the acceptance screen. This flag is checked before every redirect below
    #   (revoked, not-accepted, version mismatch, expired) so non-signatories never reach
    #   the acceptance screen regardless of the re-acceptance reason.
    is_signatory = NdaSignatory.exists?(nda_config_id: nda_config.id, user_id: current_user.id)

    latest = NdaAcceptance
             .where(nda_config_id: nda_config.id, investor_id: investor_ids)
             .order(created_at: :desc)
             .limit(1)
             .first

    # Changed: Module 8 — revoked acceptance check. LP sees a contextual note on the
    # acceptance screen explaining their NDA was revoked and they must re-accept.
    # Why: Without this, revoked LPs see a generic first-time acceptance screen with no
    #   context about why they lost access.
    # Changed: Module 9 — non-signatories see the blocked page instead.
    if latest&.revoked?
      redirect_to is_signatory ? nda_acceptance_url(nda_config, @folder, reason: "revoked") : nda_blocked_url(nda_config, @folder)
      return
    end

    # No accepted acceptance → redirect to acceptance screen (first-time or post-decline).
    # Changed: Module 9 — non-signatories see the blocked page instead.
    unless latest&.accepted?
      redirect_to is_signatory ? nda_acceptance_url(nda_config, @folder) : nda_blocked_url(nda_config, @folder)
      return
    end

    # Changed: Module 4 — version mismatch check. LP's acceptance is at an older NDA version.
    # Why: GP uploaded a new PDF, version incremented, LP must re-read and re-accept.
    # Changed: Module 9 — non-signatories see the blocked page instead.
    unless acceptance_version_current?(latest, nda_config)
      redirect_to is_signatory ? nda_acceptance_url(nda_config, @folder, reason: "version_mismatch") : nda_blocked_url(nda_config, @folder)
      return
    end

    # Changed: Module 4 — time-based expiry check. Specific-date lapsed = dead-end page.
    # Why: specific_date past means re-accepting would create an immediately-expired record
    #   (infinite loop), so redirect to the lapsed page instead of the acceptance screen.
    # Changed: Module 9 — non-signatories see the blocked page instead of lapsed or expired.
    unless acceptance_time_valid?(latest, nda_config)
      if is_signatory
        if nda_config.validity_type == "specific_date" && nda_config.validity_date < Date.current
          redirect_to lapsed_nda_acceptances_path(
            nda_config_id: nda_config.id,
            folder_id: @folder.id
          )
        else
          redirect_to nda_acceptance_url(nda_config, @folder, reason: "expired")
        end
      else
        redirect_to nda_blocked_url(nda_config, @folder)
      end
      return
    end
  end

  # @param nda_config [NdaConfig] the NDA config to build the acceptance URL for
  # @param folder [Folder] the folder being accessed
  # @param reason [String, nil] optional reason param for contextual re-acceptance note
  # @return [String] the NDA acceptance screen URL with query params
  def nda_acceptance_url(nda_config, folder, reason: nil)
    params = { nda_config_id: nda_config.id, folder_id: folder.id, return_to: request.fullpath }
    params[:reason] = reason if reason.present?
    nda_acceptances_path(params)
  end

  # Changed: Module 9 — helper to build the blocked page URL for non-signatories.
  # Why: Mirrors nda_acceptance_url but targets the blocked action instead of index.
  #   No return_to param needed — the blocked page has no "try again" flow, only "Back to Data Rooms".
  #
  # @param nda_config [NdaConfig] the NDA config the blocked page relates to
  # @param folder [Folder] the folder being accessed
  # @return [String] the NDA blocked page URL with query params
  def nda_blocked_url(nda_config, folder)
    blocked_nda_acceptances_path(nda_config_id: nda_config.id, folder_id: folder.id)
  end

  # Changed: Version check now respects per-version resign_required flag.
  # Why: When a GP uploads a new PDF without requiring re-sign, existing acceptances
  #   should remain valid. The gate queries NdaConfigVersion records between the
  #   acceptance's version and the current version — if any required resign, the
  #   acceptance is stale. Falls back to strict equality when no version records
  #   exist (pre-feature data or missing backfill).
  #
  # @param acceptance [NdaAcceptance] the LP's latest acceptance record
  # @param nda_config [NdaConfig] the NDA config to check against
  # @return [Boolean] true if the acceptance is still valid for the current version
  def acceptance_version_current?(acceptance, nda_config)
    return true if acceptance.nda_version == nda_config.version

    resign_exists = NdaConfigVersion.where(
      nda_config_id: nda_config.id,
      version: (acceptance.nda_version + 1)..nda_config.version,
      resign_required: true
    ).exists?

    return false if resign_exists

    NdaConfigVersion.where(nda_config_id: nda_config.id).exists?
  end

  # @param acceptance [NdaAcceptance] the LP's latest acceptance record
  # @param nda_config [NdaConfig] the NDA config to check against
  # @return [Boolean] true if the acceptance has not expired per the config's validity settings
  def acceptance_time_valid?(acceptance, nda_config)
    case nda_config.validity_type
    when "until_revoked"
      true
    when "fixed_period"
      acceptance.accepted_at + nda_config.validity_days.days > Time.current
    when "specific_date"
      nda_config.validity_date >= Date.current
    else
      true
    end
  end

  # @param path [String, nil] The return_to path from params.
  # @return [String] A validated relative path, or the data rooms fallback.
  #   Rejects nil, empty, external URLs, and protocol-relative URLs to prevent open redirects.
  def safe_return_to(path)
    return data_rooms_folders_path if path.blank?
    return data_rooms_folders_path unless path.start_with?("/")
    return data_rooms_folders_path if path.start_with?("//")
    return data_rooms_folders_path if path.include?("://")

    path
  end

  # Approving a generated notice moves its call's or distribution's journey on (real time; no-op
  # without a journey); unapproving one is an undoing action for that journey.
  # Worked examples E7, E10, J2.2 — openspec/changes/archive/2026-10-02-capital-call-journey/design.md#worked-examples
  # Worked examples E12 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
  def evaluate_journey_if_notice_approved
    return unless @document.saved_change_to_approved? && @document.approved

    @document.notice_journey_record&.journey_progress!(actor: current_user)
  end

  def evaluate_journey_if_notice_unapproved(started_at)
    return unless @document.saved_change_to_approved? && !@document.approved

    @document.notice_journey_record&.journey_undo_evaluate(note: "Notice unapproved by #{current_user.full_name}",
                                                           actor: current_user, started_at:)
  end
end
# rubocop:enable Metrics/ClassLength
