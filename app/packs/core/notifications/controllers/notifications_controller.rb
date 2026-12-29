class NotificationsController < ApplicationController
  before_action :set_notification, only: %i[show edit update destroy mark_as_read email whatsapp]

  # GET /notifications or /notifications.json
  def index
    authorize Noticed::Notification
    @q = Noticed::Notification.ransack(params[:q])
    @notifications = policy_scope(@q.result)
    # Filter by entity
    @notifications = if params[:entity_id].present?
                       @notifications.joins(:event).where("JSON_UNQUOTE(JSON_EXTRACT(noticed_events.params, '$.entity_id')) = ?", params[:entity_id])
                     else
                       # Filter by user
                       @notifications.where(recipient_id: current_user.id, recipient_type: "User")
                     end
    # Get only unread notifications
    @notifications = @notifications.unread if params[:all].blank?

    # Mark all as read
    if params[:mark_as_read].present? && params[:user_id].present?
      # A GET, so the request runs on the read replica — the write must go to the primary
      # (raised ActiveRecord::ReadOnlyError before; found by lp-mobile-app E25)
      ActiveRecord::Base.connected_to(role: :writing) do
        @notifications.mark_as_read
        current_user.touch # This is to bust the topbar cache which shows new notifications
      end
    end

    # The cards above the grid total the same list the grid pages through. Computed for every request
    # except JSON (the mobile app's list has no cards): a wildcard Accept (`*/*`, from a bare fetch() or
    # curl) is not request.format.html?, yet Rails still renders index.html.erb for it, and that view
    # reads these totals unguarded
    @delivery_counts = delivery_counts(@notifications) unless request.format.json?

    # Every column but the stored email copy (~11 KB of HTML each; only its popup needs it), plus a
    # flag for whether one was kept, which decides the envelope icon. preload, not includes: the
    # policy scope filters on noticed_events, which would turn includes into one wide JOIN.
    listed = @notifications.select(list_columns).preload(:event, :recipient).order(id: :desc)
    @pagy, @notifications = pagy(listed)
  end

  # GET /notifications/1 or /notifications/1.json
  def show
    if Noticed::NotificationPolicy.new(current_user, @notification).mark_as_read? && params[:debug].blank?
      ActiveRecord::Base.connected_to(role: :writing) do
        @notification.mark_as_read
      end
      redirect_to @notification.url, allow_other_host: true
    end
  end

  # GET /notifications/1/email - popup with the email this notification sent, in its own styles
  # (notifications/email). Never redirects, unlike show, so a recipient can read it too.
  def email; end

  # GET /notifications/1/whatsapp - popup with the WhatsApp message this notification sent
  def whatsapp
    # Stored by WhatsappGeneralNotification as a JSON string; an unreadable one shows as "no copy kept"
    @whatsapp = begin
      JSON.parse(@notification.whatsapp.presence || "{}")
    rescue JSON::ParserError
      {}
    end
  end

  # GET /notifications/new: the route exists but notifications are only ever created by the app, and
  # nothing links here - the template rendered with no record and raised (500). Answer 404.
  def new
    skip_authorization
    head :not_found
  end

  def mark_as_read
    params[:mark] == "read" ? @notification.mark_as_read : @notification.mark_as_unread
    respond_to do |format|
      format.html { redirect_to request.referer, notice: "Notification was successfully marked as #{params[:mark]}." }
      format.json { head :no_content }
    end
  end

  # DELETE /notifications/1 or /notifications/1.json
  def destroy
    @notification.destroy

    respond_to do |format|
      format.html { redirect_to notifications_url, notice: "Notification was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  # Columns the notifications list reads: all but `email`, and email_copy_kept (1 when it was kept)
  def list_columns
    columns = (Noticed::Notification.column_names - ["email"]).map { |c| "noticed_notifications.#{c}" }
    columns << "CASE WHEN noticed_notifications.email IS NULL THEN 0 ELSE 1 END AS email_copy_kept"
    columns
  end

  # Totals for the cards above the grid, in one query over the listed notifications:
  # total, unread, email sent, bounced, skipped, WhatsApp sent. Each card's click filters the grid
  # to exactly what it counted (bounced = bounced_at only, as that is what q[bounced_at_not_null] matches)
  def delivery_counts(scope)
    keys = %i[total unread email_sent bounced skipped whatsapp]
    sums = [
      "COUNT(*)",
      "SUM(CASE WHEN noticed_notifications.read_at IS NULL THEN 1 ELSE 0 END)",
      "SUM(CASE WHEN noticed_notifications.email_sent = TRUE THEN 1 ELSE 0 END)",
      "SUM(CASE WHEN noticed_notifications.bounced_at IS NOT NULL THEN 1 ELSE 0 END)",
      "SUM(CASE WHEN noticed_notifications.skip_reason IS NOT NULL THEN 1 ELSE 0 END)",
      "SUM(CASE WHEN noticed_notifications.whatsapp_sent = TRUE THEN 1 ELSE 0 END)"
    ]
    # unscope(:order): an ORDER BY next to the aggregate is meaningless, and MySQL can reject it
    values = scope.unscope(:order).pick(*sums.map { |s| Arel.sql(s) })
    keys.zip(Array(values).map(&:to_i)).to_h
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_notification
    @notification = Noticed::Notification.find(params[:id])
    authorize @notification, policy_class: Noticed::NotificationPolicy
  end

  # Only allow a list of trusted parameters through.
  def notification_params
    params.require(:notification).permit(:recipient_id, :recipient_type, :type, :params, :read_at)
  end
end
