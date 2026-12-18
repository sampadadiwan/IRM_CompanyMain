# frozen_string_literal: true

# Passkey sudo window (docs/security/passkey_sudo_window.md). Every browser approve / delete must be preceded by a passkey
# confirmation made in the last 10 minutes. When it was not, the action does NOT run: the person gets the confirm prompt,
# whose hidden replay form re-sends the very same request once the passkey is verified, so the ~190 existing delete and
# approve buttons need no change. Off unless the firm switched on `enable_passkey_sudo`.
module WithPasskeySudo
  extend ActiveSupport::Concern

  # Controllers whose destroy/approve touches no business record, so they never ask. Why each:
  #  - passkey_sudo: the prompt's own endpoints (confirm / End now must work while no window is open)
  #  - *sessions: sign-out is a DELETE; it must never be blocked
  #  - favorites, notifications, grid_view_preferences, viewed_bies, chats, kpi_chart_settings:
  #    personal housekeeping (own shortcuts, read marks, layouts, chat history)
  #  - jarvis_sessions: ends the person's own voice session
  #  - jarvis_deep_offers: "approve" accepts an AI deep-dive run offer; it approves no business record
  #  - report_builder: its DELETEs edit the report wizard's draft (remove a column, filter or join), not saved data
  #  - support_console: stop_turn (DELETE) stops a running support chat answer
  PASSKEY_SUDO_EXEMPT = %w[
    passkey_sudo users/sessions devise/sessions api/mobile/v1/sessions
    favorites notifications grid_view_preferences viewed_bies
    jarvis_sessions jarvis_deep_offers chats kpi_chart_settings report_builder support_console
  ].freeze

  # Action names that approve, reject or delete, whatever verb routes them (e.g. funds#delete_all is a POST, kpis#reject a DELETE).
  # A name-only list missed delete_all / delete_data / reject in review, so DELETE requests are also gated by verb below.
  GATED_ACTION_PREFIXES = %w[destroy delete approve unapprove reject purge].freeze
  GATED_BULK = /approve|delete|destroy/

  # Approvals made through `update`: the action is only "update", the param says it approves. They are gated only when the request
  # CHANGES the approved flag, because an ordinary edit form posts the checkbox every time and must not ask on each save.
  # documents#update: the Approve / UnApprove buttons on a document; investor_accesses#update: the Approved checkbox.
  UPDATE_APPROVALS = {
    "documents#update" => ["Document", :document],
    "investor_accesses#update" => ["InvestorAccess", :investor_access]
  }.freeze

  included do
    before_action :require_passkey_sudo, if: :passkey_sudo_gated?
  end

  private

  # Does this request need a passkey window? The firm's switch is read FIRST: with it off nothing else is looked at, so
  # employees see no change at all (no prompt, no event, no session write).
  def passkey_sudo_gated?
    return false unless current_user&.entity&.permissions&.enable_passkey_sudo? # off by default: zero change for firms that did not opt in
    return false if api_request? || devise_controller? || request.get? || request.head?
    return false if PASSKEY_SUDO_EXEMPT.include?(controller_path) || controller_path.end_with?("sessions")

    gated_action? && !PasskeySudo.open?(session, current_user)
  end

  # Gated: any DELETE request (whatever the action is called), any action named destroy*/delete*/approve*/unapprove*/reject*/
  # purge*, and bulk_actions whose chosen bulk action approves or deletes. request.delete? reads the effective verb, so a POST
  # form carrying _method=delete counts too.
  def gated_action?
    return params[:bulk_action].to_s.downcase.match?(GATED_BULK) if action_name == "bulk_actions"

    request.delete? || action_name.start_with?(*GATED_ACTION_PREFIXES) || changes_approval?
  end

  # Is this an update that flips the record's approved flag (either way: approving and un-approving are both approvals)?
  def changes_approval?
    model, key = UPDATE_APPROVALS["#{controller_path}##{action_name}"]
    return false unless model && params[key].respond_to?(:key?) && params[key].key?(:approved)

    wanted = ActiveModel::Type::Boolean.new.cast(params[key][:approved]) || false
    # Read within the user's own firm only: an unscoped read would let the held-or-not answer reveal whether another firm's
    # record is approved. A record outside the firm reads as "not approved"; Pundit refuses the update itself anyway.
    current = model.constantize.where(id: params[:id], entity_id: current_user.entity_id).pick(:approved) || false
    wanted != current
  end

  # Refuses to run the action and shows the prompt in the form the caller can render
  def require_passkey_sudo
    SecurityEvents.record("passkey.sudo_required", user: current_user, details: { what: "#{controller_path}##{action_name}" })
    locals = passkey_sudo_locals
    if request.format.turbo_stream?
      render turbo_stream: turbo_stream.append_all("body", partial: "passkey_sudo/modal", locals:), status: :forbidden
    elsif request.format.html?
      render template: "passkey_sudo/required", locals:, status: :forbidden
    else
      render json: { error: "passkey_required", message: "Confirm it's you with your passkey, then try again." }, status: :forbidden
    end
  end

  # Everything the prompt needs: what it is for, the replay form data, and which variant (no passkey / Login-as) to show
  def passkey_sudo_locals
    { verb: passkey_sudo_verb, subject: passkey_sudo_subject, replay: passkey_sudo_replay_fields,
      method: request.request_method, path: request.path, turbo: request.format.turbo_stream?,
      has_passkey: current_user.webauthn_credentials.exists?, login_as: current_user.support_user_id.present?,
      bulk: action_name == "bulk_actions" }
  end

  # "approve" for approve*/unapprove* (and approving bulk actions), "delete" otherwise
  def passkey_sudo_verb
    return "approve" if changes_approval?

    name = action_name == "bulk_actions" ? params[:bulk_action].to_s.downcase : action_name
    name.include?("approve") ? "approve" : "delete"
  end

  # Human name of what is touched, e.g. "Capital call"; generic when the controller has no model
  def passkey_sudo_subject
    controller_name.classify.constantize.model_name.human
  rescue NameError
    controller_name.humanize.singularize
  end

  # Replay form data as [name, value] pairs, as Rack's to_query would send them. Dropped: the CSRF token (the replay form
  # carries a fresh one), routing keys already in the path, uploaded files.
  def passkey_sudo_replay_fields
    skip = %w[authenticity_token controller action _method] + request.path_parameters.keys.map(&:to_s)
    pairs = []
    passkey_sudo_flatten(request.parameters.except(*skip), nil, pairs)
    pairs
  end

  # Nested hashes become a[b], arrays a[] (same shape Rack parses back), uploaded files are skipped
  def passkey_sudo_flatten(value, prefix, pairs)
    case value
    when Hash
      value.each { |k, v| passkey_sudo_flatten(v, prefix ? "#{prefix}[#{k}]" : k.to_s, pairs) }
    when Array
      value.each { |v| passkey_sudo_flatten(v, "#{prefix}[]", pairs) }
    when ActionDispatch::Http::UploadedFile, nil
      nil
    else
      pairs << [prefix, value.to_s]
    end
  end
end
