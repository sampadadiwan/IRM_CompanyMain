class UsersController < ApplicationController
  # Why the terms popup on an emailed link's page could not be accepted (authenticate_terms_user)
  TERMS_ACCESS_OFF = "Your access is switched off. Please contact your fund manager. " \
                     "Once they switch it back on, this same link will work again.".freeze
  TERMS_LINK_INVALID = "This link has expired or is invalid. " \
                       "Please contact your fund manager to request a new invitation link.".freeze

  # Roles column badges (UserDecorator#role_names) - named here so it never depends on helper :all
  helper RoleBadgesHelper
  # Shared 2FA mode dispatch, also used by Users::SessionsController for password login.
  include TwoFactorDispatch

  before_action :authenticate_user!, except: %w[magic_link no_password_login welcome cross_site_login redirect_to_subdomain accept_terms]
  # The terms popup also shows on pages opened from an emailed link (KYC, KPI report), with nobody signed in
  before_action :authenticate_terms_user, only: %i[accept_terms]
  # skip_before_action :verify_authenticity_token, only: %i[magic_link]

  skip_before_action :verify_authenticity_token, :authenticate_user!, only: %i[signature_progress whatsapp_webhook]
  skip_before_action :set_current_entity, only: %i[whatsapp_webhook]

  before_action :set_user, only: %w[show update destroy edit reset_two_factor disable_two_factor send_two_factor_code
                                    start_two_factor_setup]
  # X21 / X23 — turning two-factor off is a website security action: a bearer token (API token,
  # add-in, app) is refused before anything else, as Users::ApiTokensController does
  before_action :refuse_bearer_tokens, only: %i[disable_two_factor send_two_factor_code]
  after_action :verify_authorized, except: %i[welcome index search reset_password accept_terms set_persona magic_link no_password_login whatsapp_webhook cross_site_login redirect_to_subdomain]

  def welcome; end

  def chat
    authorize(User)

    # chat_class = current_user.curr_role == "Investor" ? InvestorLlmChat : InvestorLlmChat
    chat_class = InvestorLlmChat
    @response = chat_class.new(user: current_user).query(params[:query])
  end

  # WATI posts every inbound WhatsApp message here. M1: the callback URL configured in that
  # environment's WATI dashboard carries ?webhook_token=<credentials.whatsapp.webhook_token>, so a
  # forged post can no longer drive any user's WhatsApp agent by phone number (see WebhookToken).
  def whatsapp_webhook
    # M1-H / M1-1 / M1-E — refused only once WEBHOOK_TOKEN_ENFORCE=1; logged and accepted before that
    expected = Rails.application.credentials.dig(:whatsapp, :webhook_token)
    return render json: "Unauthorized", status: :unauthorized unless WebhookToken.accept?(params[:webhook_token], expected, source: "WhatsApp webhook")

    # The secret stays out of the job's arguments (Sidekiq's queue and its logs)
    WhatsappAgentJob.perform_later(params.except(:webhook_token).to_json)

    render json: "Ok"
  end

  # GET /users or /users.json
  def index
    @bread_crumbs = { Users: users_path }
    authorize(User)
    @users = policy_scope(User).includes(:entity, :roles)
  end

  def search
    query = params[:query]
    if query.present?
      @users = UserIndex.filter(term: { entity_id: current_user.entity_id })
                        .query(simple_query_string: { fields: %i[first_name last_name email],
                                                      query:, default_operator: 'and' })

      render "index"
    else
      redirect_to users_path
    end
  end

  def magic_link
    # Security fix (Finding 3 — email enumeration): the original code returned a different
    # flash message depending on whether the email was registered:
    #   found     → "Login link sent, please check your mailbox."
    #   not found → "User not found. Please signup."
    # An unauthenticated attacker could probe this endpoint to determine which addresses are
    # in the system, especially because the per-email Rack::Attack throttle was broken for
    # this action (it read params['email'] but the form sends user[email]).
    #
    # Fix: the browser always receives the same response. For the not-found case we send a
    # "no account found" email to the submitted address instead of disclosing anything in the
    # HTTP response. A legitimate user who mistyped their address learns about it in their own
    # inbox; an attacker probing the endpoint gains no information from the HTTP response.
    email = params.dig(:user, :email).to_s.strip.downcase
    @user = User.find_by(email:)

    if @user
      # Security fix (Finding 7 — redirect_to phishing): do not forward params[:redirect_to]
      # into the magic link email. See the no_password_login action below for the full
      # rationale. The destination after login is handled server-side via session[:user_return_to].
      @user.send_magic_link(params[:current_entity_id])
    else
      UserMailer.with(email:).no_account_found.deliver_later
    end

    # Identical flash for both branches — no enumeration oracle.
    redirect_to new_session_path(User, display_status: true),
                notice: "If that address is registered, a login link is on its way."
  end

  # ---------------------------------------------------------------------------------------
  # Cross-region hand-off. Three hops, in order:
  #   cross_site_link        (origin region)      mint a credential, redirect to the peer
  #   redirect_to_subdomain  (destination region) work out the user's company site there
  #   cross_site_login       (company site)       validate, claim, sign in
  # See openspec/changes/fix-cross-site-login-expiry/design.md for the full flow.
  # ---------------------------------------------------------------------------------------

  # Mints a hand-off credential for the requested region and sends the browser there.
  def cross_site_link
    # M5-1 — no region hand-off while support is impersonating: the credential names only the
    # impersonated user's email, so the other region would sign support in AS that user with no
    # support_user_id and no audit trail of who acted. Support signs into the other region
    # themselves. (The selector is hidden in layouts/modernize/_topbar for the same session.)
    if session[:support_user_id].present?
      skip_authorization
      return redirect_back_or_to(root_path, alert: t("cross_region.impersonating"))
    end

    code = SiteRegistry.normalize(params[:site])

    # Without the shared secret there is nothing to sign with, and CrossSiteLink.new would raise
    # ArgumentError into a 500. The peer region cannot verify anything we mint anyway, so refuse
    # here with the same message an undeployed region gets.
    unless CrossSiteTrust.configured?
      Rails.logger.error("[cross_region] CROSS_INSTANCE_SECRET is not configured on #{SiteRegistry.current_code}")
      return redirect_back_or_to(root_path, alert: t("cross_region.unavailable"))
    end

    # SiteRegistry, not eval(ENV["SITES"]): the old line evaluated an environment variable as
    # Ruby at request time, and resolved an unknown region to nil - so a bad code produced
    # `nil + "/users/..."`, a 500, rather than a refusal.
    return redirect_back_or_to(root_path, alert: t("cross_region.unavailable")) unless SiteRegistry.known?(code)

    # Pundit's `authorize` cannot pass the requested destination, and the destination IS the
    # thing being authorised here, so the policy is invoked directly. skip_authorization tells
    # verify_authorized this action has been authorised - by the line below it, not instead of
    # it.
    skip_authorization
    unless policy(current_user).cross_site_link?(site: code)
      raise Pundit::NotAuthorizedError.new(query: :cross_site_link?, record: current_user,
                                           policy: policy(current_user))
    end

    token = CrossSiteLink.new.generate(current_user.email, purpose: CrossSiteLink::PURPOSE,
                                                           site: code, from: SiteRegistry.current_code)

    # Route through redirect_to_subdomain so the destination region can resolve the user's
    # company site from ITS own database. `from` rides along unsigned so a failed hand-off can
    # still offer a way back - see CrossSiteRejection#origin_url.
    redirect_to handoff_url(SiteRegistry.url_for(code), "redirect_to_subdomain", token, SiteRegistry.current_code),
                allow_other_host: true
  end

  # Resolves which company site in THIS region the user belongs to, and forwards there.
  # Reads the credential without consuming it: the browser has not yet reached the host that
  # will establish the session, so claiming it here would break every switch.
  def redirect_to_subdomain
    return reject_handoff(:secret_mismatch) unless CrossSiteTrust.configured?

    result = CrossSiteLink.new.peek(params[:token])
    return reject_handoff(result.reason) unless result.ok?

    user = User.find_by(email: result.email)
    return reject_handoff(:no_account, email: result.email) if user.nil?

    # The entity's sub_domain in THIS region, falling back to the region's default site.
    # H3 (OWASP 2026-11): only a single DNS label; anything else falls back to the default site
    sub = user.entity&.safe_sub_domain.presence || "app"
    host = request.host.sub(/\A[^.]+\./, "#{sub}.")

    redirect_to handoff_url("#{request.protocol}#{host}", "cross_site_login", params[:token], params[:from]),
                allow_other_host: true
  end

  # Validates the credential, claims it exactly once, and signs the user in.
  def cross_site_login
    # An unconfigured secret cannot verify anything, so it is a configuration problem rather
    # than a bad link - and the banner must not invite a retry that cannot work.
    return reject_handoff(:secret_mismatch) unless CrossSiteTrust.configured?

    # GET, but sign_in writes, so pin to the primary - and the nonce claim must be on the
    # primary too, or the DatabaseSelector middleware could read the claim from a lagging
    # replica and let a used credential through.
    outcome = ActiveRecord::Base.connected_to(role: :writing) do
      result = CrossSiteLink.new.verify(params[:token], purpose: CrossSiteLink::PURPOSE,
                                                        site: SiteRegistry.current_code)
      next result.reason unless result.ok?

      user = User.find_by(email: result.email)
      next :no_account if user.nil?

      # Claimed LAST, after every other check, so a credential rejected for any other reason is
      # not also burned - and BEFORE sign_in, so the worst case is a burned credential with no
      # session (the user retries) rather than a session from a credential someone else can
      # still redeem.
      next :already_used unless CrossSiteLink::Nonce.claim(params[:token])

      sign_in(user)
      Rails.logger.info("cross_region_handoff ok from=#{result.origin_code} " \
                        "to=#{SiteRegistry.current_code} email=#{user.email}")
      CrossSiteMetrics.handoff(result: :ok, region: SiteRegistry.current_code)
      # M11 S1h / H7 — recorded in the destination region, naming where the user came from
      SecurityEvents.record("sign_in.succeeded", user:, door: "cross_region", details: { origin: result.origin_code })
      nil
    end

    return reject_handoff(outcome) if outcome

    redirect_to root_path
  end

  def no_password_login
    # Security fix (Finding 5): Capture the support user identity before any sign_in call
    # changes current_user. We need both the id (for the audit session) and the full object
    # (to run the allow_login_as check).
    # LA3 — a signed-in super user is staff here too: without the :super check they were signed in
    # as the client with no support_user_id and no support.signed_in_as event (LA3-X2)
    staff = current_user&.has_cached_role?(:support) || current_user&.has_cached_role?(:super)
    support_user = staff ? current_user : nil

    unless params[:signed_id]
      # M11 S2b / E7
      record_magic_link_failure("invalid_link")
      redirect_to new_session_path(User), notice: "Invalid login link"
      return
    end

    # Find user by signed id — see https://kukicola.io/posts/signed-urls-with-ruby/
    # SECURITY (finding M1): verify with the dedicated login purpose so ONLY tokens minted for
    # login (magic-link email / WhatsApp) are accepted — a User#signed_id created for any other
    # purpose can no longer be replayed here. Must match User::MAGIC_LINK_PURPOSE at the mints.
    @user = User.find_signed(params[:signed_id], purpose: User::MAGIC_LINK_PURPOSE)

    if @user.blank?
      # M11 S2b / E7 — a bad, expired or wrong-purpose link (no account can be named from it)
      record_magic_link_failure("invalid_link")
      redirect_to new_session_path(User), notice: "Invalid login link"
      return
    end

    # Security fix (Finding 5): SupportClientMapping#allow_login_as was never called in this
    # action, making the enable_user_login / user_emails whitelist completely unenforced. Any
    # user with the :support role could log in as any client user regardless of what the
    # administrator configured on the mapping. Now we look up the active mapping for this
    # support user and the target user's entity and reject the login if the support user's
    # email is not whitelisted (or if login delegation is disabled on the mapping entirely).
    #
    # LA3 — staff opening their OWN link is an ordinary sign-in, not support access
    support_user = nil if support_user&.id == @user.id
    support_user_id = support_user&.id
    # LA3 — one rule for both doors: the link decides with the same UserPolicy#login_as? as the
    # Login as button, so it also gets the actor's own two-factor (D7, LA3-X1), the advisor's home
    # firm (R5) and the target-role rule (LA1), on top of the mapping allowlist (Finding 5).
    if support_user.present? && !UserPolicy.new(support_user, @user).login_as?
      # M11 S2b / E8 — the support user is Done by; the client user is the account
      record_magic_link_failure("delegation_refused", user: @user, actor: support_user)
      redirect_to root_path, alert: "Login delegation not permitted for this account."
      return
    end

    # Security (Finding 7 follow-up): the link itself never carries a destination — see
    # User#send_magic_link — so anything in params[:redirect_to] was appended by whoever
    # is holding the URL. Accept it only as a same-origin path; an external host would
    # otherwise 500 on Rails' open-redirect guard after a successful code, and a
    # protocol-relative "//evil" must not slip through as a "path".
    return_to = local_path_or_nil(params[:redirect_to])

    ActiveRecord::Base.connected_to(role: :writing) do
      # Shared with the password-login path in Users::SessionsController — see
      # TwoFactorDispatch for why this branch is not written out twice. No sign_out
      # here: on the magic-link path the user was never signed in to begin with.
      two_factor_path = two_factor_challenge_path_for(@user)
      if two_factor_path == :undeliverable
        redirect_to new_session_path(User),
                    alert: Users::SessionsController::UNDELIVERABLE_MESSAGE
        return
      elsif two_factor_path
        # The link's own redirect_to only survives this request. Park it where
        # after_sign_in_path_for (used by TwoFactorController#complete_login) will find
        # it, so a 2FA user lands on the linked page rather than the dashboard.
        session[:user_return_to] = return_to if return_to
        redirect_to two_factor_path
        return
      end

      sign_in @user
      # Set support_user_id in session so the audit trail records who actually made changes.
      # See ApplicationController#current_user_or_support_user and config/initializers/audited.rb
      session[:support_user_id] = support_user_id if support_user_id.present?
      # M11 P1 / E29 — support signed in through a link is support access; S1c / H3 — else a link sign-in
      if support_user
        SecurityEvents.record("support.signed_in_as", user: @user, actor: support_user, door: "magic_link", details: { via: "magic_link" })
      else
        SecurityEvents.record("sign_in.succeeded", user: @user, door: "magic_link")
      end
    end

    redirect_to(return_to || session[:user_return_to].presence || root_path,
                notice: "Signed in successfully")
  end

  # POST /users/:id/login_as
  # Authenticated admin/support impersonation.
  #
  # SECURITY (finding H2): this replaces the old flow where the admin UI minted a signed_id
  # magic link (user.signed_id) pointing at no_password_login. That link was a bearer token —
  # anyone who obtained the URL while logged out could redeem it because no_password_login only
  # applied the allow_login_as whitelist when a support user was already in session. Here the
  # acting admin must be authenticated and pass UserPolicy#login_as?, so a leaked URL cannot be
  # replayed by an anonymous party. no_password_login is intentionally left unchanged and still
  # serves the email self-login magic link (which is legitimately redeemed while logged out).
  def login_as
    @user = User.find(params[:id])
    begin
      authorize @user, :login_as?
    rescue Pundit::NotAuthorizedError
      # X6 / X7 — a refusal the support user can fix (no verified two-factor method once the date is
      # reached) gets its own message; every other refusal goes to the usual deny_access
      message = policy(@user).login_as_refusal_message
      raise if message.blank?

      # M8 — the alert offers the fix, the same "Set up now" as the banner (drawn by the alerts partial)
      flash_action("Set up now", start_two_factor_setup_user_path(current_user), method: :post, turbo: false,
                                                                                 id: "two_factor_setup_alert_button", target: :alert)
      redirect_to root_path, alert: message
      return
    end

    # Capture the acting (support) user's id BEFORE sign_in swaps current_user, so the audit
    # trail attributes the impersonated actions to the real actor.
    support_user_id = current_user.id
    # M11 — kept for the security event (Done by), captured before sign_in for the same reason
    support_user = current_user

    ActiveRecord::Base.connected_to(role: :writing) do
      # NOTE: we intentionally do NOT trigger the target's 2FA here. A support agent does not
      # have the client's OTP device, so requiring it would make impersonation impossible for
      # any 2FA-enabled client. The security gate for this flow is the acting agent's OWN
      # authenticated session plus UserPolicy#login_as? (role + allow_login_as whitelist), not
      # the target's second factor. (The email self-login flow in no_password_login still
      # enforces 2FA — it is the account owner logging into their own account.)
      sign_in @user
      # Record the real actor for the audit trail (see ApplicationController#current_user_or_support_user).
      session[:support_user_id] = support_user_id
      # M11 P1 / H19 — Done by the support user (current_user is already the client), firm = the client's
      SecurityEvents.record("support.signed_in_as", user: @user, actor: support_user, details: { via: "login_as" })
    end

    redirect_to root_path, notice: "Signed in as #{@user.full_name}"
  end

  # POST /users/1/reset_two_factor
  #
  # Clears the user's two-factor METHOD (not the two-factor flag) so they pick a new one at
  # their next login. Two callers share this action:
  #   * the user themselves, from their own profile page — TwoFactorReset re-checks their
  #     password (params[:password]) and we sign them out immediately so they go straight
  #     to the mode-selection screen rather than sitting in a session whose second factor
  #     is half-configured;
  #   * a company admin / support user, from the target's user page — no password check
  #     (the acting admin's own session + UserPolicy#reset_two_factor? is the gate); the
  #     target's next login lands on mode selection via TwoFactorDispatch.
  # See docs/modules/two_factor_auth/two_factor_authentication.md, "Resetting the two-factor method".
  def reset_two_factor
    authorize @user, :reset_two_factor?

    result = TwoFactorReset.call(user: @user, actor: current_user,
                                 password: params[:password], message: params[:message])

    if result.success?
      if @user.id == current_user.id
        # Self-service: end the session now. Signing back in routes to select_mode
        # because two_factor_mode is nil (TwoFactorDispatch).
        sign_out current_user
        redirect_to new_user_session_path,
                    notice: "Your two-factor method has been reset. Sign in again to choose a new method."
      else
        redirect_to user_path(@user),
                    notice: "Two-factor method reset for #{@user.full_name}. They will choose a new method at their next sign-in."
      end
    else
      redirect_to user_path(@user), alert: result[:errors]
    end
  end

  # POST /users/1/disable_two_factor
  #
  # Turns the user's OWN two-factor off after re-proving their password and a current code
  # (TwoFactorDisable; M8 design card ⑥). Every user who has it on — required roles are refused by
  # the operation (X15) so the message can say why. The model refuses every other route.
  def disable_two_factor
    # Self, website session, not support acting as the user (X16, X17, X24)
    authorize @user, :disable_two_factor?

    # password / otp_code are read here, never mass-assigned; both are filtered from the logs
    result = TwoFactorDisable.call(user: @user, actor: current_user,
                                   password: params[:password], code: params[:otp_code])

    if result.success?
      # H9 / H10 / E30
      redirect_to user_path(@user), notice: "Two-factor authentication is now off. You will sign in with just your password."
    else
      # X11–X15 — the step's own message; a lock (X14) is caught by Devise on the next request
      redirect_to user_path(@user), alert: result[:errors]
    end
  end

  # POST /users/1/send_two_factor_code
  #
  # Sends the current code to a WhatsApp / SMS user for the turn-off popup (they are signed in, so the
  # pre-sign-in send_sms / send_whatsapp actions do not apply — design D6). The same delivery rules
  # as sign-in (TwoFactorVerifier.start); a server-side cooldown, not the cookie, stops repeat sends.
  def send_two_factor_code
    # Same rule as the turn-off itself (X22)
    authorize @user, :disable_two_factor?

    # An authenticator user reads the code from the app; nothing to send
    if @user.two_factor_mode.blank? || @user.authenticator_mode?
      render json: { message: "Use the code shown in your authenticator app." }
      return
    end

    # E37 — one send per window, held server side (WhatsApp 30 s, SMS the durable limiter's window)
    window = @user.whatsapp_mode? ? 30.seconds : OtpSmsRateLimiter.min_number_window
    unless Rails.cache.write("two_factor_disable_send:#{@user.id}", 1, expires_in: window, unless_exist: true)
      render json: { error: "Please wait a moment before requesting another code." }, status: :too_many_requests
      return
    end

    if TwoFactorVerifier.start(@user) == :undeliverable
      # The number is gone or SMS is switched off — recovery is an administrator reset
      render json: { error: "We can't send a verification code to your phone right now. Please contact your administrator." },
             status: :unprocessable_entity
    else
      # Hedged, as on the sign-in screen: the send is asynchronous
      render json: { message: "A new code is on its way. It can take a few seconds to arrive." }
    end
  end

  # POST /users/1/start_two_factor_setup
  #
  # "Set up now" on the required-2FA banner / user page (M8, design card ⑤). Switches the user's own
  # two-factor flag on and signs them out, so the very next sign-in — with a fresh password — goes
  # through the existing choose-a-method set-up. Enrolment never happens inside the current session,
  # so a stolen session cannot enrol an attacker's authenticator app (H5).
  def start_two_factor_setup
    # X8 someone else / X9 acting as a client / X10 not a required role → Access Denied
    authorize @user, :start_two_factor_setup?

    # Flag on (once), so the next sign-in routes to set-up even before the region's date
    ActiveRecord::Base.connected_to(role: :writing) { @user.update!(two_factor_enabled: true) } unless @user.two_factor_enabled?
    # Signed out now; the set-up happens after the next password entry
    sign_out current_user
    redirect_to new_user_session_path, notice: "Sign in again to set up two-factor authentication."
  end

  # GET /users/1 or /users/1.json
  def show
    @bread_crumbs = { Users: users_path, "#{@user.full_name}": user_path(@user) }
    authorize @user
  end

  # GET /users/new
  def new
    @bread_crumbs = { Users: users_path, New: nil }
    @user = params[:user].present? ? User.new(user_params) : User.new
    @user.entity_id = current_user.entity_id
    @user.permissions ||= current_user.permissions
    @user.extended_permissions ||= current_user.extended_permissions
    authorize @user
    setup_custom_fields(@user)
  end

  # GET /users/1/edit
  def edit
    @bread_crumbs = { Users: users_path, "#{@user.full_name}": user_path(@user), Edit: nil }
    authorize @user
    setup_custom_fields(@user)
  end

  # PATCH/PUT /users/1 or /users/1.json
  def update
    authorize @user

    respond_to do |format|
      if @user.update(user_params)

        # Only touch roles when the roles field was actually submitted (it's only rendered for
        # company admins) and only a company admin may change them at all. Any role not in
        # User::UPDATABLE_ROLES (e.g. investor, support, investor_advisor, rm) is left untouched
        # regardless of what was submitted here.
        if current_user.has_cached_role?(:company_admin) && params[:user].key?(:role_name)
          submitted_roles = Array(user_params[:role_name])

          User::UPDATABLE_ROLES.each do |role|
            submitted_roles.include?(role) ? @user.add_role(role) : @user.remove_role(role)
          end
        end
        format.html { redirect_to user_url(@user), notice: "User was successfully updated." }
        format.json { render :show, status: :ok, location: @user }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @user.errors, status: :unprocessable_entity }
      end
    end
  end

  # DELETE /users/1 or /users/1.json
  def destroy
    authorize @user
    @user.destroy

    respond_to do |format|
      format.html { redirect_to users_url, notice: "User was successfully deleted." }
      format.json { head :no_content }
    end
  end

  def accept_terms
    current_user.accept_terms = true
    current_user.accepted_terms_on = Time.zone.now
    saved = current_user.save
    # An older user can fail a newer validation: say so instead of showing the banner again without a reason
    return refuse_terms("Could not save your acceptance: #{current_user.errors.full_messages.to_sentence}") unless saved

    respond_to do |format|
      # Only the banner goes, so whatever is typed in the page's form is kept (the popup closes itself)
      format.turbo_stream { render turbo_stream: turbo_stream.remove("accept_terms_prompt") }
      # Without Turbo: back to the page the popup was on
      format.html { redirect_back_or_to(root_path, allow_other_host: false) }
    end
  end

  # POST /users/set_persona (L7-H). Was a GET, so any link or <img> could flip a signed-in user's
  # persona; the route is POST-only now and the form carries the CSRF token (L7-1).
  def set_persona
    ActiveRecord::Base.connected_to(role: :writing) do
      current_user.set_persona(params[:user][:persona]) if params[:user].present? && params[:user][:persona].present?
    end
    redirect_to request.referer || root_path
  end

  # This is used to reset password only for system generated users on the first login
  def reset_password
    # L3-1 / L3-2 — this sets a password WITHOUT the current one, so it is only for the first-login
    # banner of a system-created user, and never while support is impersonating (that would let
    # support take over the account). Everyone else changes their password on Devise's edit page,
    # which asks for the current password. L3-H continues below.
    unless current_user.reset_password? && session[:support_user_id].blank?
      return redirect_to edit_user_registration_path,
                         alert: "Change your password here: enter your current password, then the new one."
    end

    # L3-H — mint a reset token, sign out, and open the set-password form with it
    raw, hashed = Devise.token_generator.generate(User, :reset_password_token)
    current_user.reset_password_token = hashed
    current_user.reset_password_sent_at = Time.now.utc
    current_user.save

    sign_out current_user

    redirect_to edit_user_password_path(reset_password_token: raw)
  end

  # reset_access_rights_cache action removed: cache no longer exists.
  # Policy checks use live DB queries; manual cache invalidation is not needed.

  private

  # Who is accepting the terms: the person the emailed link was sent to, or else the signed-in user. The link is
  # verified as on its own page (signature, expiry, active user, still entitled) and opens nothing but this action.
  def authenticate_terms_user
    return authenticate_user! if params[:signed_id].blank?

    # Not the controller's find_by_signed_id_for_user: that also switches an advisor's persona and extends the
    # upload window, which only opening the page should do
    _record, @signed_id_user = ApplicationRecord.find_by_signed_id_for_user(params[:signed_id]) # rubocop:disable Rails/DynamicFindBy
    # From here on this request runs as the link's person
    return set_current_user if @signed_id_user

    # Expired, tampered or revoked: nothing is saved, and the page (with its typed values) stays
    # A genuine link whose person's access is switched off says so, as the link's own page does
    access_off = ApplicationRecord.shared_link_access_off?(params[:signed_id])
    refuse_terms(access_off ? TERMS_ACCESS_OFF : TERMS_LINK_INVALID)
  end

  # Shows why the terms were not accepted, without leaving the page. In the layout's #alert slot: #page_alerts
  # (WithTurboFlash) is only on the page when it already shows a message.
  def refuse_terms(message)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.update("alert", partial: "layouts/alerts", formats: [:html], locals: { alert: message }) }
      format.html { redirect_to root_path, alert: message }
    end
  end

  # Builds a hand-off URL. Everything in it is either a SiteRegistry lookup or a value we just
  # minted - nothing is interpolated from request input - which is what keeps
  # `allow_other_host: true` constrained to the configured regions. Query values are escaped
  # rather than concatenated.
  def handoff_url(base, action, token, from)
    query = { token: token, from: SiteRegistry.normalize(from) }.compact
    "#{base}/users/#{action}?#{query.to_query}"
  end

  # The single place a failed hand-off becomes an outcome. Sends the user to this region's own
  # sign-in screen with an explanatory banner and, where retrying can help, a link back to the
  # region they came from - instead of the bare `render plain: "Invalid or expired link"` that
  # used to dead-end here with no log line and nothing to click.
  def reject_handoff(reason, email: nil)
    # M11 S1i / E11 — the account is unknown here; a typed email (no_account) is kept as a digest only
    SecurityEvents.record("sign_in.failed", door: "cross_region", outcome: :failure, actor: nil, email:,
                                            details: { reason: })
    rejection = CrossSiteRejection.for(reason: reason, from: params[:from], email: email)
    Rails.logger.warn(rejection.to_log_line)
    CrossSiteMetrics.handoff(result: :rejected, reason: rejection.reason, region: rejection.region)
    flash[:cross_region] = rejection.flash_payload
    redirect_to new_session_path(User)
  end

  # M11 S2b — a refused email / WhatsApp sign-in link (E7) or support delegation (E8)
  def record_magic_link_failure(reason, user: nil, actor: nil)
    SecurityEvents.record("sign_in.failed", user:, actor:, door: "magic_link", outcome: :failure, details: { reason: })
  end

  # A caller-supplied destination is honoured only when it is a path on this host: it
  # must start with a single "/" (so "//evil.example" and "/\\evil.example", which
  # browsers read as protocol-relative URLs, are refused) and carry no scheme.
  #
  # @return [String, nil]
  def local_path_or_nil(value)
    value = value.to_s.strip
    return nil if value.blank?
    return nil unless value.start_with?("/") && !value.start_with?("//", "/\\")

    value
  end

  # X21 / X23 — copied from Users::ApiTokensController#refuse_bearer_tokens: a bearer-token request
  # never reaches the two-factor turn-off actions
  def refuse_bearer_tokens
    return unless api_request?

    skip_authorization
    render json: { error: "Access Denied" }, status: :forbidden
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_user
    @user = User.find(params[:id])
  end

  # Only allow a list of trusted parameters through.
  # entity_id is deliberately NOT permitted (S3): create sets it server-side from the admin's own
  # entity and the form only carries a hidden copy, so accepting it let a company admin move any user,
  # themselves included, into another tenant while keeping their global company_admin role.
  # Worked example S3 — openspec/changes/fix-tenant-isolation-batch1/report.md#verification
  #
  # email is only permitted on `new`, which prefills the form after a failed create. It is
  # fixed once the user exists (User#email_cannot_change); dropping it here keeps an update
  # from even attempting the change. phone / call_code are dropped likewise once a number exists.
  def user_params
    scalar_fields = %i[first_name last_name phone whatsapp_enabled two_factor_enabled signature call_code
                       dept sale_notification enable_support tag_list]
    scalar_fields << :email if action_name == "new"
    # An existing number only changes through Users::PhoneChangesController (emailed code);
    # the model refuses it anyway (User#existing_phone_change_must_be_verified). A user with
    # no number yet can still have one added here.
    scalar_fields -= %i[phone call_code] if action_name == "update" && @user.phone_in_database.present?
    # PE3 — "Enable support" is the user's own opt-out of Login as; only they may change it
    # (UserPolicy#change_enable_support?), so nobody else's form submission can switch it back on
    scalar_fields -= %i[enable_support] unless @user&.persisted? && policy(@user).change_enable_support?

    # CKYC 2.0's verifying-officer details are set by company admins only
    admin_fields = scalar_fields + (Ckyc.v2? ? User::CKYC_OFFICER_KEYS : [])
    permitted = if current_user.has_cached_role?(:company_admin)
                  params.require(:user).permit(*admin_fields, role_name: [], permissions: [], extended_permissions: [],
                                                              properties: {}, preferences: {})
                else
                  params.require(:user).permit(*scalar_fields, properties: {})
                end

    permitted[:preferences] = sanitized_preferences if current_user.has_cached_role?(:company_admin) && params.dig(:user, :preferences, :dashboard).present?

    protect_ckyc_officer(permitted)
  end

  # CKYC 2.0: the CkycOfficer tag and the officer's details (json_fields ckyc_officer_*) put a person on CERSAI
  # registrations, so only a company admin changes them. Anyone else's submission keeps them as they were, and
  # a properties hash (which replaces json_fields whole) never drops them. Without CKYC 2.0 (CKYC_VERSION=2)
  # nobody changes them (E17).
  def protect_ckyc_officer(permitted)
    admin = Ckyc.v2? && current_user.has_cached_role?(:company_admin)
    unless admin
      if permitted.key?(:tag_list)
        tags = permitted[:tag_list].to_s.split(",").map(&:strip) - [User::CKYC_OFFICER_TAG]
        tags << User::CKYC_OFFICER_TAG if @user&.ckyc_officer?
        permitted[:tag_list] = tags.join(",")
      end
      User::CKYC_OFFICER_KEYS.each { |key| permitted.delete(key) }
    end
    if permitted.key?(:properties)
      kept = (@user&.json_fields || {}).slice(*User::CKYC_OFFICER_KEYS)
      submitted = permitted[:properties].to_h
      submitted = submitted.except(*User::CKYC_OFFICER_KEYS) unless admin
      permitted[:properties] = kept.merge(submitted)
    end
    permitted
  end

  # Safely extracts dashboard preferences from params. Allows updating valid dashboard types
  # while preserving other existing preferences.
  def sanitized_preferences
    prefs = (@user.preferences || {}).deep_dup
    dashboard_prefs = prefs["dashboard"] || {}
    dashboard_params = params.dig(:user, :preferences, :dashboard)

    if dashboard_params.respond_to?(:each)
      dashboard_params.each do |dashboard_type, config|
        next unless DashboardWidget.dashboard_names.include?(dashboard_type)

        dashboard_prefs[dashboard_type] = { "sequence" => config[:sequence].to_s.strip }
      end
    end

    prefs.merge("dashboard" => dashboard_prefs)
  end
end
