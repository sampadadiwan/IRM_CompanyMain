# The "Your Slack app" page (openspec/changes/slack-firm-owned-app, design card ①): the app description a
# firm creates its own Slack app from, its keys, its channels and the Saving check. The record is always
# the signed-in firm's (SlackApp.for_entity), never one named by a parameter (security item 2).
# Worked examples H1, H2, H3, E1, E2, E3, E4, X1–X4.
class SlackAppsController < ApplicationController
  SUPPORT_MESSAGE = "Slack app details can't be changed while CapHive support is signed in as you.".freeze
  UPDATE_NOTICES = {
    saved: "Slack app details saved. Next: connect a channel.",
    replaced: "Slack app secrets replaced. Type /caphive help in Slack to check saving still works.",
    unchanged: "Nothing changed: the Slack app details are as saved."
  }.freeze

  after_action :verify_authorized
  before_action :set_slack_app

  # GET /integrations/slack/app — H1: the firm's address is created on the first visit and kept
  def show
    authorize @slack_app
    persist_slack_app
    load_page
  end

  # GET /integrations/slack/app/manifest — the same description as a file
  def manifest
    authorize @slack_app
    persist_slack_app
    send_data SlackAppManifest.for(@slack_app), filename: "caphive-slack-app.yaml", type: "text/yaml", disposition: "attachment"
  end

  # PATCH /integrations/slack/app — H2, H3, E1, E2; X1 format, X3 support, X4 another app with channels
  def update
    return refuse_support_session if support_session?

    authorize @slack_app
    result = @slack_app.replace_keys!(key_params, user: current_user)
    return render_errors unless result

    redirect_to slack_app_path, notice: UPDATE_NOTICES.fetch(result)
  end

  # DELETE /integrations/slack/app — E4: every Slack channel is disconnected (each asks Slack to revoke its token,
  # outside any transaction), then the keys and the address are deleted; the next visit makes a new address
  def destroy
    return refuse_support_session if support_session?

    authorize @slack_app
    count = @slack_app.remove!(current_user)
    redirect_to integration_connections_path, notice: "Slack app removed. #{helpers.pluralize(count, 'channel')} disconnected."
  end

  private

  # Found or built for the signed-in firm; created only once the policy allows (persist_slack_app)
  def set_slack_app
    @slack_app = SlackApp.find_by(entity_id: current_user.entity_id) || SlackApp.new(entity_id: current_user.entity_id)
  end

  # A GET runs on the reading role (DatabaseSelector); creating the firm's app (its address) is a write
  def persist_slack_app
    return if @slack_app.persisted?

    @slack_app = ActiveRecord::Base.connected_to(role: :writing) { SlackApp.for_entity(current_user.entity) }
  end

  def key_params
    params.require(:slack_app).permit(:client_id, :client_secret, :signing_secret)
  end

  def load_page
    @connections = @slack_app.keys_saved? ? @slack_app.live_connections : []
    @can_connect = @slack_app.keys_saved? && policy(IntegrationConnection.new(entity_id: current_user.entity_id)).connect?
    @bread_crumbs = { Settings: nil, Integrations: integration_connections_path, Slack: integration_system_path("slack"), 'Your Slack app': nil }
  end

  def render_errors
    load_page
    render :show, status: :unprocessable_content
  end

  def support_session?
    current_user.support_user_id.present?
  end

  def refuse_support_session
    skip_authorization
    redirect_to slack_app_path, alert: SUPPORT_MESSAGE
  end
end
