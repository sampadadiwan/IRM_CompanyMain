class KycDatasController < ApplicationController
  before_action :set_kyc_data, only: %i[show edit update toggle_approved refresh send_ckyc_otp download_ckyc_with_otp destroy choose_ckyc_record select_ckyc_record]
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
      format.json { render json: @kyc_data }
    end
  end

  # Renders the form for creating a new KYCData record
  def new
    @kyc_data = KycData.new(kyc_data_params)

    # If the entity is not explicitly set, inherit it from the linked investor_kyc
    @kyc_data.entity ||= @kyc_data.investor_kyc.entity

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
    authorize(@kyc_data)

    if @kyc_data.save
      if @kyc_data.kra?
        # If KRA, immediately fetch the KRA data
        kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data)
        return kyc_data_api_answer(kra_success ? :created : :unprocessable_entity, kra_success ? "kra_fetched" : "kra_failed", msg) if api_request?

        if kra_success
          redirect_to kyc_data_path(@kyc_data), notice: "KRA Data fetched successfully."
        else
          redirect_to kyc_data_path(@kyc_data), alert: "Failed to fetch KRA Data. #{msg}"
        end
      else
        # If CKYC, start OTP process
        UserAlert.new(message: "Sending OTP", user_id: current_user.id, level: :info).broadcast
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
    respond_to do |format|
      format.html
    end
  end

  # Handles updating an existing KYCData record
  def update
    authorize(@kyc_data)

    if @kyc_data.update(kyc_data_params)
      if @kyc_data.kra?
        kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data)
        return kyc_data_api_answer(kra_success ? :ok : :unprocessable_entity, kra_success ? "kra_fetched" : "kra_failed", msg) if api_request?

        if kra_success
          redirect_to kyc_data_url(@kyc_data), notice: "KRA Data was successfully fetched."
        else
          @kyc_data.errors.add(:base, msg)
          redirect_to kyc_data_url(@kyc_data), alert: "Failed to Fetch KRA Data"
        end
      elsif @kyc_data.ckyc?
        # If CKYC, re-trigger OTP flow (performs search if CKYC Number is not set)
        UserAlert.new(message: "Sending OTP", user_id: current_user.id, level: :info).broadcast
        return kyc_data_api_answer(:accepted, "otp_required", nil) if api_request?

        redirect_to send_ckyc_otp_kyc_data_path(id: @kyc_data.id, back_to: kyc_data_path(@kyc_data))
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
        redirect_to edit_investor_kyc_path(@investor_kyc), alert: msg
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
          "#{@investor_kyc.full_name}": investor_kyc_path(@investor_kyc),
          "#{bread_crumb_text}": kyc_datas_path(investor_kyc_id: @investor_kyc.id)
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
    back_to = params[:back_to] || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id)

    # E6: a GET (a redirect, refresh or Back) re-shows a pending OTP instead of sending another; only the
    # Resend OTP button (PUT) asks for a new one
    if request.get? && (pending_request_id = @kyc_data.pending_otp_request_id)
      flash.now[:notice] = "An OTP was already sent to #{@kyc_data.masked_phone}. Enter it below, or use Resend OTP."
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
    return redirect_to(choose_ckyc_record_kyc_data_path(@kyc_data, back_to:), notice: msg) if @kyc_data.status == KycData::MULTIPLE_FOUND

    if success
      # Show OTP entry page
      flash.now[:notice] = msg
      render :enter_ckyc_otp, locals: { ckyc_data: @kyc_data, request_id: request_id, back_to: back_to }
    else
      # Log and redirect on failure
      UserAlert.new(message: msg, user_id: current_user.id, level: :danger).broadcast
      redirect_to back_to, alert: msg
    end
  end

  # After user enters OTP, this action is triggered to download CKYC data.
  # A missing or wrong OTP keeps the user on the OTP screen with the same request_id, so they can retry
  # without a new OTP (each one is a paid call and an SMS). Only success leaves the screen.
  def download_ckyc_with_otp
    otp = params[:otp]
    # The OTP's request id is read from the record (logged when the OTP was sent), not from the page address;
    # a posted one is still accepted for API callers that saved it from the OTP step
    request_id = @kyc_data.pending_otp_request_id || params[:request_id]
    back_to = params[:back_to] || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id)

    # Without a request_id there is no OTP to check: the OTP step has to start again
    return redirect_to(back_to, alert: "This OTP session has ended. Please request a new OTP.") if request_id.blank?
    return render_otp_screen(request_id, back_to, "Please enter the OTP sent to the investor's mobile.") if otp.blank?

    success, msg = CkycKraService.new.get_ckyc_data(otp.to_s.strip, @kyc_data, request_id)
    return render_otp_screen(request_id, back_to, msg) unless success

    redirect_to back_to, notice: msg
  end

  # E8: CKYC returned several records for the PAN; show them so the user can pick the investor's
  def choose_ckyc_record
    @candidates = @kyc_data.ckyc_search_candidates
    back_to = params[:back_to] || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id)
    return redirect_to(back_to, alert: "There are no CKYC records to choose from. Please search again.") if @candidates.empty?

    render :choose_ckyc_record, locals: { ckyc_data: @kyc_data, candidates: @candidates, back_to: }
  end

  # E8: the chosen record gets the OTP
  def select_ckyc_record
    back_to = params[:back_to] || compare_ckyc_kra_kyc_datas_path(investor_kyc_id: @kyc_data.investor_kyc_id)
    success, msg, request_id = CkycKraService.new.choose_ckyc_record_and_send_otp(@kyc_data, params[:ckyc_number])

    if success
      flash.now[:notice] = msg
      render :enter_ckyc_otp, locals: { ckyc_data: @kyc_data.reload, request_id:, back_to: }
    else
      redirect_to choose_ckyc_record_kyc_data_path(@kyc_data, back_to:), alert: msg
    end
  end

  # Used to re-fetch CKYC or KRA data again based on existing KycData record
  def refresh
    back_to = params[:back_to] || kyc_data_path(@kyc_data)

    if @kyc_data.kra?
      kra_success, msg = CkycKraService.new.get_kra_data(@kyc_data)

      UserAlert.new(
        message: msg,
        user_id: current_user.id,
        level: kra_success ? :success : :danger
      ).broadcast

      flash[kra_success ? :notice : :alert] = msg
      redirect_to back_to
    elsif @kyc_data.ckyc?
      # Re-trigger CKYC OTP flow
      redirect_to send_ckyc_otp_kyc_data_path(id: @kyc_data.id, back_to: back_to)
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
    @bread_crumbs = { KYCs: investor_kycs_path, "#{@kyc_data.investor_kyc.full_name}": investor_kyc_path(@kyc_data.investor_kyc), "#{@kyc_data.source.upcase} Data": kyc_data_path(@kyc_data) }
  end

  def kyc_data_params
    params.require(:kyc_data).permit(:investor_kyc_id, :entity_id, :source, :PAN, :birth_date, :phone)
  end

  # phase 9 (#22 H33): a bearer-token caller gets the outcome as JSON instead of a 302 to an HTML page;
  # the website keeps its redirects. otp_required carries the OTP step's URL.
  def kyc_data_api_answer(status, outcome, message)
    body = { id: @kyc_data.id, status: outcome, message: }.compact
    body[:next] = send_ckyc_otp_kyc_data_url(id: @kyc_data.id) if outcome == "otp_required"
    render json: body, status:
  end
end
