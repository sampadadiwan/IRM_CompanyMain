class KycDatasController < ApplicationController
  include SignedKycLink # the CKYC/KRA lookup steps from the KYC email link

  # The KYC email link's lookup steps run without signing in, as the person the link was sent to;
  # SignedKycLink checks the step acts on the link's KYC. CKYC 2.0 actions stay sign-in only (D9).
  skip_before_action :authenticate_user!, only: SignedKycLink::LINK_ACTIONS["kyc_datas"], if: -> { params[:signed_id].present? }
  # H31: a bearer-token caller of these actions is still authenticated (the skip above drops it for them)
  before_action :authenticate_api_caller, only: SignedKycLink::LINK_ACTIONS["kyc_datas"], if: :api_request?
  before_action :set_kyc_data, only: %i[show edit update toggle_approved refresh send_ckyc_otp download_ckyc_with_otp destroy choose_ckyc_record select_ckyc_record
                                        ckyc_consent send_ckyc_consent_form use_ckyc_uploaded_form ckyc_face_auth]
  after_action :verify_authorized, except: %i[index search show]

  def index
    @kyc_datas = policy_scope(KycData).includes(:investor_kyc)
    authorize(KycData)
    @kyc_datas = @kyc_datas.where(investor_kyc_id: params[:investor_kyc_id]) if params[:investor_kyc_id].present?
    @kyc_datas = @kyc_datas.where(source: params[:source]) if params[:source].present?
    @pagy, @kyc_datas = pagy(@kyc_datas) if params[:all].blank?
    respond_to do |format|
      format.html
      format.turbo_stream
      format.json
    end
  end

  def search
    if params[:query].present?
      entity_ids = [current_user.entity_id]

      @kyc_datas = KycData.filter(terms: { entity_id: entity_ids })
                          .query(simple_query_string: {
                                   fields: KycDataIndex::SEARCH_FIELDS,
                                   query: params[:query],
                                   default_operator: 'and'
                                 })
      @pagy, @kyc_datas = pagy(@kyc_datas.page(params[:page]).objects)
      # B4-4: only the hits this user's list would show (PolicyScopedSearch).
      @kyc_datas = PolicyScopedSearch.restrict(current_user, KycData, @kyc_datas)

      render :index
    else
      redirect_to kyc_datas_path(request.parameters)
    end
  end

  def show
    authorize(@kyc_data)
    respond_to do |format|
      format.html
      # The call log is for support only, as on the page's debug rows
      format.json { render json: @kyc_data.as_json(except: (%i[request_data response_data] unless current_user&.support?)) }
    end
  end

  # Renders the form for creating a new KYCData record
  def new
    @kyc_data = KycData.new(kyc_data_params)
    @kyc_data.api_version = 2 if @kyc_data.ckyc? && Ckyc.v2? # CKYC 2.0: no mobile number needed (E13: 1.0 rows stay 1)

    # If the entity is not explicitly set, inherit it from the linked investor_kyc
    @kyc_data.entity ||= @kyc_data.investor_kyc.entity
    prefill_company_date

    # Authorization check
    authorize(@kyc_data)

    # Set up breadcrumbs for UI navigation
    bread_crumb_text = if @kyc_data.kra?
                         "New KRA Data"
                       elsif @kyc_data.ckyc?
                         "New CKYC Data"
                       else
                         "New KYC Data"
                       end

    @bread_crumbs = {
      KYCs: investor_kycs_path,
      "#{@kyc_data.investor_kyc.full_name}": investor_kyc_path(@kyc_data.investor_kyc),
      "#{bread_crumb_text}": new_kyc_data_path
    }
  end

  # Handles submission of the new KYCData form
  def create
    @kyc_data = KycData.new(kyc_data_params)
    @kyc_data.api_version = 2 if @kyc_data.ckyc? && Ckyc.v2? # CKYC 2.0: no mobile number needed (E13: 1.0 rows stay 1)
    authorize(@kyc_data)

    if KycDataCorrection.new(@kyc_data, user: current_user).save
      if @kyc_data.kra?
        # If KRA, immediately fetch the KRA data
        kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data)
        return kyc_data_api_answer(kra_success ? :created : :unprocessable_entity, kra_success ? "kra_fetched" : "kra_failed", msg) if api_request?

        if kra_success
          redirect_to kyc_data_path(@kyc_data), notice: "KRA Data fetched successfully."
        elsif @kyc_data.kra_registered_result?
          redirect_to kyc_data_path(@kyc_data), flash: { warning: msg }
        else
          redirect_to kyc_data_path(@kyc_data), alert: "Failed to fetch KRA Data. #{msg}"
        end
      else
        # If CKYC, start OTP process (a company has none: CKYC checks its date of incorporation)
        UserAlert.new(message: ckyc_progress_message, user_id: current_user.id, level: :info).broadcast
        return kyc_data_api_answer(:accepted, "otp_required", nil) if api_request?

        redirect_to send_ckyc_otp_kyc_data_path(id: @kyc_data.id, back_to: kyc_data_path(@kyc_data))
      end
    else
      return render(json: @kyc_data.errors, status: :unprocessable_entity) if api_request?

      # Show form again with validation errors
      render :new, status: :unprocessable_entity
    end
  end

  # Renders edit form for KYCData, allowing correction of PAN, DOB, etc.
  def edit
    authorize(@kyc_data)
    prefill_company_date
    respond_to do |format|
      format.html
    end
  end

  # Handles updating an existing KYCData record
  def update
    authorize(@kyc_data)

    @kyc_data.assign_attributes(kyc_data_update_params)
    if KycDataCorrection.new(@kyc_data, user: current_user).save
      if @kyc_data.kra?
        kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data)
        return kyc_data_api_answer(kra_success ? :ok : :unprocessable_entity, kra_success ? "kra_fetched" : "kra_failed", msg) if api_request?

        if kra_success
          redirect_to after_fetch_path, notice: "KRA Data was successfully fetched."
        elsif @kyc_data.kra_registered_result?
          redirect_to after_fetch_path, flash: { warning: msg }
        else
          # Refused: back on this form, to correct the details and try again
          redirect_to edit_kyc_data_path(@kyc_data, back_to: safe_back_to, **kyc_link_params), alert: "Failed to Fetch KRA Data. #{msg}"
        end
      elsif @kyc_data.ckyc?
        # If CKYC, re-trigger OTP flow (performs search if CKYC Number is not set)
        UserAlert.new(message: ckyc_progress_message, user_id: current_user.id, level: :info).broadcast
        return kyc_data_api_answer(:accepted, "otp_required", nil) if api_request?

        # from_form: a refused send comes back to this form (send_ckyc_otp)
        redirect_to send_ckyc_otp_kyc_data_path(id: @kyc_data.id, back_to: after_fetch_path, from_form: 1, **kyc_link_params)
      end
    else
      return render(json: @kyc_data.errors, status: :unprocessable_entity) if api_request?

      render :edit, status: :unprocessable_entity
    end
  end

  # Compares CKYC and KRA data side-by-side for an InvestorKYC
  # Falls back to fetch if either is missing
  def compare_ckyc_kra
    @ckyc_data = nil
    @kra_data = nil

    if params[:investor_kyc_id].present?
      @investor_kyc = InvestorKyc.find(params[:investor_kyc_id])
      # Authorize against this KYC before reading any of its data: the screen opens for the users who
      # can open the KYC itself (KycDataPolicy#compare_ckyc_kra?). It used to be a class-level check
      # ("KYCs are on for me"), which let any firm's user read any KYC's CKYC/KRA data by id.
      # Worked examples C7-1, C7-5, C7-H — features/security/kyc_data_access.feature
      authorize(KycData.new(investor_kyc: @investor_kyc, entity: @investor_kyc.entity), :compare_ckyc_kra?)

      @ckyc_data = @investor_kyc.ckyc_data
      @kra_data = @investor_kyc.kra_data

      if @ckyc_data.blank? && @kra_data.blank?
        msg = "No CKYC/KRA Data found"
        msg = "Skipped CKYC/KRA as PAN is not provided." if @investor_kyc.PAN.blank?
        redirect_to edit_investor_kyc_path(@investor_kyc, **kyc_link_params), alert: msg
      else
        # Prepare breadcrumb navigation
        bread_crumb_text = if @ckyc_data.present? && @kra_data.present?
                             "CKYC - KRA Data"
                           elsif @ckyc_data.present?
                             "CKYC Data"
                           elsif @kra_data.present?
                             "KRA Data"
                           else
                             "KYC Data"
                           end

        @bread_crumbs = {
          KYCs: investor_kycs_path,
          "#{@investor_kyc.full_name}": investor_kyc_path(@investor_kyc, **kyc_link_params),
          # the KYC data list is a sign-in page: from the email link the crumb is plain text
          "#{bread_crumb_text}": (kyc_datas_path(investor_kyc_id: @investor_kyc.id) unless @signed_kyc_link)
        }

        respond_to do |format|
          format.html do
            render :compare_ckyc_kra,
                   locals: {
                     investor_kyc: @investor_kyc,
                     ckyc_data: @ckyc_data,
                     kra_data: @kra_data
                   }
          end
        end
      end
    else
      # No KYC named, so nothing is shown: keep the old feature-level check for this redirect only
      authorize(KycData, :index?)
      redirect_to investor_kycs_path, status: :unprocessable_entity, alert: "Investor KYC ID is required."
    end
  end

  # Sends OTP to retrieve CKYC data, either by searching or directly using identifier
  def send_ckyc_otp
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)

    # E6: a GET (a redirect, refresh or Back) re-shows a pending OTP instead of sending another; only the
    # Resend OTP button (PUT) asks for a new one
    if request.get? && (pending_request_id = @kyc_data.pending_otp_request_id)
      flash.now[:notice] = "An OTP was already sent to #{@kyc_data.ckyc_v1? ? @kyc_data.masked_phone : 'the investor'}. Enter it below, or use Resend OTP."
      return render :enter_ckyc_otp, locals: { ckyc_data: @kyc_data, request_id: pending_request_id, back_to: }
    end

    success, msg, request_id = ActiveRecord::Base.connected_to(role: :writing) do
      if @kyc_data.external_identifier.blank?
        # If CKYC Number is not present, search by PAN and send OTP
        CkycKraService.new.search_ckyc_data_and_send_otp(@kyc_data)
      else
        # If CKYC Number already known, directly send OTP
        CkycKraService.new.send_ckyc_otp(@kyc_data)
      end
    end

    # E8: CKYC found several records for the PAN - the user picks one before an OTP is sent
    # (no banner: the choose page says how many records there are)
    return redirect_to(choose_ckyc_record_kyc_data_path(@kyc_data, back_to:, **kyc_link_params)) if @kyc_data.status == KycData::MULTIPLE_FOUND
    # CKYC 2.0: no mobile/email on the record - consent by form or face check
    return redirect_to(ckyc_consent_kyc_data_path(@kyc_data, back_to:), notice: msg) if @kyc_data.status == KycData::CONSENT_NEEDED

    if success && request_id.blank?
      # Consent already on file: the record was downloaded without an OTP
      redirect_to back_to, notice: msg
    elsif success
      # Show OTP entry page
      flash.now[:notice] = msg
      render :enter_ckyc_otp, locals: { ckyc_data: @kyc_data, request_id: request_id, back_to: back_to }
    else
      # Log and redirect on failure
      UserAlert.new(message: msg, user_id: current_user.id, level: :danger).broadcast
      # Sent from the CKYC data form (a corrected PAN or mobile): back on the form, to correct them again
      return redirect_to(edit_kyc_data_path(@kyc_data, back_to:, **kyc_link_params), alert: msg) if params[:from_form].present?

      redirect_to back_to, alert: msg
    end
  end

  # After user enters OTP, this action is triggered to download CKYC data.
  # A missing or wrong OTP keeps the user on the OTP screen with the same request_id, so they can retry
  # without a new OTP (each one is a paid call and an SMS). Only success leaves the screen.
  def download_ckyc_with_otp
    otp = params[:otp]
    # The OTP's request id is read from the record (logged when the OTP was sent). CKYC 1.0's is the fund's request
    # counter, so it can be guessed: a posted one would download another investor's record onto this KYC. CKYC 2.0's
    # ids are random, and a posted one is still accepted for API callers that saved it from the OTP step.
    request_id = @kyc_data.pending_otp_request_id
    request_id ||= params[:request_id] unless @kyc_data.ckyc_v1?
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)

    # Without a request_id there is no OTP to check: the OTP step has to start again
    return redirect_to(back_to, alert: "This OTP session has ended. Please request a new OTP.") if request_id.blank?
    return render_otp_screen(request_id, back_to, "Please enter the OTP #{@kyc_data.ckyc_v1? ? "sent to the investor's mobile" : 'the investor received'}.") if otp.blank?

    success, msg = CkycKraService.new.get_ckyc_data(otp.to_s.strip, @kyc_data, request_id, channel: params[:otp_channel].presence || "MOBILE")
    # E28: CKYC cancelled the OTP after too many wrong ones, so there is nothing left to enter it against
    return redirect_to(back_to, alert: msg) if !success && @kyc_data.ckyc_v1? && @kyc_data.reload.pending_otp_request_id.nil?
    return render_otp_screen(request_id, back_to, msg) unless success

    redirect_to back_to, notice: msg
  end

  # E8: CKYC returned several records for the PAN; show them so the user can pick the investor's
  def choose_ckyc_record
    @candidates = @kyc_data.ckyc_search_candidates
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)
    return redirect_to(back_to, alert: "There are no CKYC records to choose from. Please search again.") if @candidates.empty?

    render :choose_ckyc_record, locals: { ckyc_data: @kyc_data, candidates: @candidates, back_to: }
  end

  # E8: the chosen record gets the OTP
  def select_ckyc_record
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)
    success, msg, request_id = CkycKraService.new.choose_ckyc_record_and_send_otp(@kyc_data, params[:ckyc_reference_id])

    if @kyc_data.reload.status == KycData::CONSENT_NEEDED
      redirect_to ckyc_consent_kyc_data_path(@kyc_data, back_to:), notice: msg
    elsif success && request_id.blank?
      redirect_to back_to, notice: msg
    elsif success
      flash.now[:notice] = msg
      render :enter_ckyc_otp, locals: { ckyc_data: @kyc_data, request_id:, back_to: }
    else
      redirect_to choose_ckyc_record_kyc_data_path(@kyc_data, back_to:, **kyc_link_params), alert: msg
    end
  end

  # ── CKYC 2.0 consent fallbacks (phase 4, design ⑥) ──

  # The consent step for a record without mobile/email: a consent form (fund users) or a live photo
  # (the investor on their own KYC, never while support is signed in as them)
  def ckyc_consent
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)
    render :ckyc_consent, locals: { ckyc_data: @kyc_data, back_to:, uploaded_form: Ckyc::ConsentDocuments.uploaded_form(@kyc_data.investor_kyc),
                                    face_check: policy(@kyc_data).ckyc_face_auth? && !impersonating?,
                                    consent_form: policy(@kyc_data).send_ckyc_consent_form? }
  end

  # H14: generate the consent form and send it for e-signing
  def send_ckyc_consent_form
    result = Ckyc::Lookup.new(@kyc_data).send_consent_form(current_user)
    redirect_to ckyc_consent_kyc_data_path(@kyc_data, back_to: safe_back_to), (result.success? ? :notice : :alert) => result.message
  end

  # E22: download with a signed form the fund uploaded (owner tag "CKYC Download Consent")
  def use_ckyc_uploaded_form
    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)
    form = Ckyc::ConsentDocuments.uploaded_form(@kyc_data.investor_kyc)
    if form.nil?
      return redirect_to(ckyc_consent_kyc_data_path(@kyc_data, back_to:),
                         alert: "Upload the signed form to the KYC with the tag \"#{Ckyc::ConsentDocuments::UPLOADED_TAG}\" first.")
    end

    result = Ckyc::Lookup.new(@kyc_data).download_with_form(Ckyc::ConsentDocuments.base64(form))
    return redirect_to(back_to, notice: result.message) if result.downloaded?

    redirect_to ckyc_consent_kyc_data_path(@kyc_data, back_to:), alert: result.message
  end

  # H13: the investor's live photo as consent. X27: never while support is signed in as the investor.
  def ckyc_face_auth
    raise Pundit::NotAuthorizedError, "A face check can't be done while signed in as someone else" if impersonating?

    back_to = safe_back_to || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params)
    photo = params[:photo].to_s.sub(/\Adata:[^,]*,/, "")
    result = Ckyc::Lookup.new(@kyc_data).face_check(photo)
    return redirect_to(back_to, notice: result.message) if result.downloaded?

    redirect_to ckyc_consent_kyc_data_path(@kyc_data, back_to:), alert: result.message
  end

  # Used to re-fetch CKYC or KRA data again based on existing KycData record
  def refresh
    back_to = safe_back_to || kyc_data_path(@kyc_data)

    if @kyc_data.kra?
      # X3: inside the reuse window the stored answer comes back with why KRA wasn't asked again.
      # H7/X9: force is honoured only for support (KycDataPolicy#force_refetch?).
      force = ActiveModel::Type::Boolean.new.cast(params[:force]) && policy(@kyc_data).force_refetch?
      reuse_reason = @kyc_data.kra_refetch_block_reason unless force
      kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data, force:)
      msg = [reuse_reason, msg].compact_blank.join(" ") if reuse_reason

      UserAlert.new(
        message: msg,
        user_id: current_user.id,
        level: kra_refetch_alert_level(kra_success)
      ).broadcast

      flash[{ success: :notice, warning: :warning, danger: :alert }.fetch(kra_refetch_alert_level(kra_success))] = msg
      redirect_to back_to
    elsif @kyc_data.ckyc?
      # Re-trigger CKYC OTP flow
      redirect_to send_ckyc_otp_kyc_data_path(id: @kyc_data.id, back_to: back_to, **kyc_link_params)
    end
  end

  def destroy
    @kyc_data.destroy
    redirect_path = params[:investor_kyc_id].present? ? investor_kyc_path(id: @kyc_data.investor_kyc_id) : kyc_datas_path
    respond_to do |format|
      format.html { redirect_to redirect_path, notice: "Kyc Data was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  def kra_refetch_alert_level(kra_success)
    return :success if kra_success

    @kyc_data.kra_registered_result? ? :warning : :danger
  end

  # back_to comes back to us in links and redirects ("Skip for now", after a download): only a path on
  # this site is kept, so it can't carry a javascript: URL or send the user to another site
  def safe_back_to
    path = params[:back_to].to_s
    path if path.start_with?("/") && !path.start_with?("//") && path.exclude?("\\") && !path.match?(/[\r\n]/)
  end

  # Support signed in as this user (UsersController#login_as)
  def impersonating?
    session[:support_user_id].present?
  end

  def render_otp_screen(request_id, back_to, alert)
    flash.now[:alert] = alert
    render :enter_ckyc_otp, status: :unprocessable_entity, locals: { ckyc_data: @kyc_data.reload, request_id:, back_to: }
  end

  def set_kyc_data
    @kyc_data = KycData.find(params[:id])
    # Authorizes the loaded record for this action (refresh?, send_ckyc_otp?, download_ckyc_with_otp?,
    # destroy?, …), so the KYC-level rules in KycDataPolicy apply before any CKYC/KRA call
    # (C7-2, C7-3, C7-4 — features/security/kyc_data_access.feature)
    authorize(@kyc_data)
    # the KYC data page is a sign-in page: from the email link its crumb is plain text
    @bread_crumbs = { KYCs: investor_kycs_path, "#{@kyc_data.investor_kyc.full_name}": investor_kyc_path(@kyc_data.investor_kyc, **kyc_link_params),
                      "#{@kyc_data.source.upcase} Data": (kyc_data_path(@kyc_data) unless @signed_kyc_link) }
  end

  def kyc_data_params
    params.require(:kyc_data).permit(:investor_kyc_id, :entity_id, :source, :PAN, :birth_date, :phone)
  end

  # Saving the form changes what is looked up, never which KYC the data belongs to or its source (the email
  # link edits this form: a different investor_kyc_id would move the data to another KYC)
  def kyc_data_update_params
    params.require(:kyc_data).permit(:PAN, :birth_date, :phone)
  end

  # A company's CKYC form always shows its date of incorporation: the data's own, else the KYC's (the link from the
  # KYC's Kyc Data tab passes none). Only in memory: nothing is saved until the form is submitted.
  def prefill_company_date
    return unless @kyc_data.ckyc_business? && @kyc_data.birth_date.blank?

    @kyc_data.birth_date = @kyc_data.investor_kyc.birth_date
  end

  # A company has no OTP; CKYC is asked with its date of incorporation
  def ckyc_progress_message
    @kyc_data.ckyc_business? ? "Fetching CKYC Data" : "Sending OTP"
  end

  # After a fetch from the form: where it was opened from (the lookup's "Change it" / "Re-fetch"), else this
  # data's page, which from the email link (a sign-in page) is the CKYC/KRA review instead
  def after_fetch_path
    return safe_back_to if safe_back_to
    return compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id, **kyc_link_params) if @signed_kyc_link

    kyc_data_path(@kyc_data)
  end

  # phase 9 (#22 H33): a bearer-token caller gets the outcome as JSON instead of a 302 to an HTML page;
  # the website keeps its redirects. otp_required carries the OTP step's URL.
  def kyc_data_api_answer(status, outcome, message)
    body = { id: @kyc_data.id, status: outcome, message: }.compact
    body[:next] = send_ckyc_otp_kyc_data_url(id: @kyc_data.id) if outcome == "otp_required"
    render json: body, status:
  end
end
