class IncomingEmailsController < ApplicationController
  before_action :set_incoming_email, only: %i[show edit update destroy move_form move]
  before_action :authenticate_user!, except: [:sendgrid]
  skip_before_action :verify_authenticity_token, only: [:sendgrid]
  skip_before_action :set_current_entity, only: [:sendgrid]
  skip_after_action :verify_authorized, only: [:sendgrid]
  # H2: SendGrid has no user; it proves itself with the webhook token instead
  before_action :verify_sendgrid_token, only: [:sendgrid]

  def sendgrid
    Rails.logger.debug { "Processing incoming email, to: #{params[:to]}, from: #{params[:from]}, subject: #{params[:subject]}" }

    # Deal Update Agent — an email to a deal's address (To) goes to the deal ingest pipeline, unless a firm or a
    # record already has that address (smart-email-filing design.md, D5).
    # @see DealIngestAuthenticator
    DealIngestAuthenticator.call(params) if deal_ingest_email?(params[:to])

    # Everything else: saved on the record it is for, or in Needs Filing. An address nobody uses, or a repeat,
    # saves nothing and is still accepted. A failure raises, so SendGrid sends the email again (E7).
    InboundEmailReceive.call(params)
    head :ok
  end

  # GET /incoming_emails
  # One record's emails (its Emails tab), or the whole firm's for a company admin
  def index
    @q = IncomingEmail.ransack(params[:q])
    @incoming_emails = policy_scope(@q.result)

    if params[:owner_type].present? && params[:owner_id].present?
      # X9 — another firm's record, or one this user can't see, is refused. An unknown type is a 404
      @owner = EmailFiling.find_record(params[:owner_type], params[:owner_id]) || raise(ActiveRecord::RecordNotFound)
      raise Pundit::NotAuthorizedError unless IncomingEmailPolicy.staff_may_file?(current_user, @owner)

      @incoming_emails = @incoming_emails.where(owner: @owner)
    else
      authorize IncomingEmail, :index?
      @bread_crumbs = { Stakeholders: investors_path, 'Incoming Emails': nil }
    end
    # Owners and filers for the rows, in one query each; file counts in one grouped query
    @pagy, @incoming_emails = pagy(@incoming_emails.includes(:owner, :filed_by_user).order(id: :desc))
    @file_counts = helpers.incoming_email_file_counts(@incoming_emails)
  end

  # GET /incoming_emails/1
  def show
    # Back to the record it is on, or to the list it waits in
    owner = @incoming_email.owner
    @bread_crumbs = if owner
                      { Stakeholders: investors_path, helpers.email_record_label(owner) => polymorphic_path(owner), Email: nil }
                    else
                      { Stakeholders: investors_path, 'Needs Filing': needs_filing_path, Email: nil }
                    end
  end

  # GET /incoming_emails/new
  def new
    # M22 — the blank form is the user's own firm's (IncomingEmailPolicy#create? checks the firm)
    @incoming_email = IncomingEmail.new(entity_id: current_user.entity_id)
    authorize @incoming_email
  end

  # GET /incoming_emails/1/edit — the only thing to change about an email is where it is filed
  def edit
    redirect_to move_form_incoming_email_path(@incoming_email)
  end

  # GET /incoming_emails/1/move_form — the "File" / "Move" popup, or a page of its own from an email link
  # H5, H6 — Happy path: choose the record yourself
  #   openspec/changes/smart-email-filing/business-rules.md#2-needs-filing-and-moving--phase-1
  def move_form
    load_move_choices
  end

  # PATCH /incoming_emails/1/move — files it on params[:target], "InvestorKyc:5"
  def move
    # EmailFiling.find_record only knows the four record types, so the target can't name any other class (X7)
    owner = EmailFiling.find_record(*params[:target].to_s.split(":", 2))
    result = IncomingEmailMove.call(user: current_user, incoming_email: @incoming_email, owner:)

    if result.success?
      @notice = "Email filed on #{helpers.email_record_label(owner)}."
      respond_to do |format|
        format.turbo_stream
        format.html { redirect_to @incoming_email, notice: @notice, status: :see_other }
      end
    else
      # Refused: the popup stays open and says why (E12)
      @error = result[:errors]
      load_move_choices
      render :move_form, formats: :html, status: :unprocessable_entity
    end
  end

  # POST /incoming_emails
  def create
    if params[:investor_id].present?
      investor = Investor.find(params[:investor_id])
      authorize investor, :update?

      # M22 — build fully (owner and firm from the investor, never from the form), then authorize
      @incoming_email = IncomingEmail.new(incoming_email_params.except(:owner_id, :owner_type, :entity_id))
      @incoming_email.owner = investor
      @incoming_email.entity = investor.entity
      @incoming_email.filed_by_user = current_user
      @incoming_email.received_at ||= Time.current
      authorize @incoming_email

      respond_to do |format|
        if @incoming_email.save
          format.json { render json: { success: true, id: @incoming_email.id } }
        else
          format.json { render json: { success: false, errors: @incoming_email.errors.full_messages }, status: :unprocessable_content }
        end
      end
    else
      # M22 — the firm is pinned from the owner (the form's entity_id is ignored), or is the user's own
      # when there is no owner; IncomingEmailPolicy#create? then checks the owner's firm and that the
      # user may update the owner (M22-1, M22-H)
      @incoming_email = IncomingEmail.new(incoming_email_params.except(:entity_id))
      @incoming_email.entity_id = incoming_email_owner_firm_id(@incoming_email.owner) || current_user.entity_id
      authorize @incoming_email
      if @incoming_email.save
        redirect_to @incoming_email, notice: "Incoming email was successfully created."
      else
        Rails.logger.debug @incoming_email.errors.full_messages
        render :new, status: :unprocessable_entity
      end
    end
  end

  # PATCH/PUT /incoming_emails/1
  def update
    # The record is changed only by #move, which checks the user may see it (X7)
    if @incoming_email.update(incoming_email_params.except(:owner_id, :owner_type, :entity_id))
      redirect_to @incoming_email, notice: "Incoming email was successfully updated.", status: :see_other
    else
      render :show, status: :unprocessable_entity
    end
  end

  # DELETE /incoming_emails/1
  def destroy
    owner = @incoming_email.owner
    waiting = @incoming_email.waiting?
    # E14 — with its own files, but not the folder other emails from this sender share
    @incoming_email.destroy_filing!
    # E32 — back to a page this person may open: the firm's whole list is for company admins only
    back_to = if waiting then needs_filing_path
              elsif policy(IncomingEmail).index? then incoming_emails_path
              else polymorphic_path(owner)
              end
    redirect_to back_to, notice: "Email deleted.", status: :see_other
  end

  private

  # H2 — authenticates the SendGrid Inbound Parse webhook. The Inbound Parse URL configured in the
  # SendGrid dashboard carries a secret, either as ?token=<token> or as the Basic auth password
  # (https://sendgrid:<token>@host/incoming_emails/sendgrid). It is compared in constant time with
  # credentials[:sendgrid_inbound][:tokens], a list so a token can be rotated: list the new one
  # next to the old, change the URL, then drop the old one.
  # While ENV["SENDGRID_INBOUND_ENFORCE"] is not "1" an unauthenticated post is only logged and
  # carries on, so mail keeps being filed until ops have configured the URL and watched the log;
  # once it is "1" the post is refused with 401 (SendGrid retries non-2xx, so a misconfiguration
  # delays mail rather than losing it). Same shape as GrafanaAlertsController#verify_token.
  # Worked examples H2-1, H2-2, H2-R, H2-7 — docs/security/security_review_2026_10.md#h2--sendgrid-inbound-email
  def verify_sendgrid_token
    # 1. The token as SendGrid sends it: the URL's ?token= first, else the Basic auth password
    received = params[:token].presence || sendgrid_basic_auth_password
    # 2. Authenticated if it matches any configured token - the previous one too while rotating (H2-7)
    return if received.present? && sendgrid_inbound_tokens.any? { |token| ActiveSupport::SecurityUtils.secure_compare(received.to_s, token) }

    # 3. Not authenticated. Never log the token itself - only whether one was sent.
    reason = received.present? ? "wrong token" : "no token"
    if ENV["SENDGRID_INBOUND_ENFORCE"] == "1"
      # Enforced: refused, nothing is filed (H2-1 no token, H2-2 wrong token)
      Rails.logger.warn "[SendgridInbound] unauthenticated (#{reason}) from #{request.remote_ip}: refused with 401"
      head :unauthorized
    else
      # Not yet enforced: accepted as before, logged so ops can see who still posts without it (H2-R)
      Rails.logger.warn "[SendgridInbound] unauthenticated (#{reason}) from #{request.remote_ip}: accepted, SENDGRID_INBOUND_ENFORCE is off"
    end
  end

  # The password of a Basic Authorization header, or nil when there is none
  def sendgrid_basic_auth_password
    return unless ActionController::HttpAuthentication::Basic.has_basic_credentials?(request)

    ActionController::HttpAuthentication::Basic.user_name_and_password(request).last
  end

  # The accepted webhook tokens from this environment's credentials (IN and US have their own).
  # Blank entries are dropped so an empty token can never match.
  def sendgrid_inbound_tokens
    Array(Rails.application.credentials.dig(:sendgrid_inbound, :tokens)).map(&:to_s).compact_blank
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_incoming_email
    @incoming_email = IncomingEmail.find(params[:id])
    authorize @incoming_email
  end

  # The popup's choices: the stakeholders this user can see, then that stakeholder's KYCs and commitments
  def load_move_choices
    visible = policy_scope(Investor).where(entity_id: @incoming_email.entity_id)
    @investor_options = visible.order(:investor_name).pluck(:investor_name, :id)

    investor_id = params[:investor_id].presence || helpers.likely_investor_id(@incoming_email)
    @investor = visible.find_by(id: investor_id)
    @targets = @investor ? helpers.email_move_targets(@investor) : []
  end

  # M22 — the firm an owner belongs to: an Entity owner (investor presentations) is the firm itself
  def incoming_email_owner_firm_id(owner)
    return nil if owner.nil?

    owner.is_a?(Entity) ? owner.id : owner.entity_id
  end

  # Only allow a list of trusted parameters through.
  def incoming_email_params
    params.require(:incoming_email).permit(:from, :to, :subject, :body, :owner_id, :owner_type, :entity_id, :cc_emails, :message_id, :internet_message_id, :received_at)
  end

  # Whether the inbound email is addressed to a deal ingest address.
  # Extracts the local part (16-hex token) from the To field and checks
  # for an active DealIngestAddress record. This allows the deal update
  # pipeline to share the same email domain as regular incoming emails,
  # routing by address rather than by domain.
  #
  # @param to_field [String] the To field from SendGrid (may include display name)
  # @return [Boolean]
  def deal_ingest_email?(to_field)
    return false if to_field.blank?

    email = to_field.match(/<([^>]+)>/)&.[](1) || to_field.strip
    local_part = email.split("@").first&.downcase
    return false if local_part.blank?
    # D5 — the address is a firm's or a record's: theirs, even if a deal took the same name later
    return false if InboundEmailRoute.known?([email.strip.downcase])

    DealIngestAddress.for_lookup(local_part).exists?
  end
end
