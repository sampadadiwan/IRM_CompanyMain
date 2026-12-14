# Drives layouts/_alerts.html.erb: which flash keys become page alerts, how each one looks
# (Bootstrap colour + Tabler icon), and the optional action button a controller can attach.
#
# Keys (see ApplicationController add_flash_types):
#   notice      - info, or success when the text reads as a completed create/update/delete
#   success     - green, closes itself after a few seconds
#   warning     - amber
#   job_started - a background job was queued (WithFlashMessages#job_started_flash)
#   alert       - red, stays until dismissed
#
# The DOM ids stay `notice` (for notice/success/job_started) and `alert`: features and the
# stale-notice Stimulus controller look them up.
module FlashAlertsHelper
  FlashEntry = Struct.new(:key, :level, :icon, :message, :dom_id, :auto_dismiss, keyword_init: true)

  STYLES = {
    success: { level: "success", icon: "ti-circle-check", dom_id: "notice", auto_dismiss: true },
    info: { level: "info", icon: "ti-info-circle", dom_id: "notice", auto_dismiss: false },
    job_started: { level: "info", icon: "ti-hourglass", dom_id: "notice", auto_dismiss: false },
    warning: { level: "warning", icon: "ti-alert-triangle", dom_id: "warning", auto_dismiss: false },
    danger: { level: "danger", icon: "ti-alert-circle", dom_id: "alert", auto_dismiss: false }
  }.freeze

  # "Fund was successfully updated.", "Document - X saved.", "Interest deleted" ...
  # A plain `notice:` that reads like one of these is shown as a success, so the ~300 existing
  # call sites get the green style without being edited.
  SUCCESS_NOTICE = /\bsuccessfully\b|\b(created|updated|saved|deleted|destroyed|removed|restored|added)[.!]?\s*\z/i
  # ... unless it says nothing happened: "No records were deleted.", "Fund could not be updated."
  NOT_DONE_NOTICE = /\b(not|no|nothing|none|never|failed|unable|cannot|can't|couldn't)\b/i

  # Rendered keys, in display order. Keys not listed here (switch_persona, cross_region, ...)
  # are data for other partials and never rendered as text.
  ALERT_KEYS = %i[alert warning job_started success notice].freeze

  def flash_alert_entries(notice: nil, alert: nil)
    # The turbo-stream partial renders pass notice:/alert: as locals; a page render reads the flash.
    values = {
      alert: alert || flash[:alert],
      warning: flash[:warning],
      job_started: flash[:job_started],
      success: flash[:success],
      notice: notice || flash[:notice]
    }

    ALERT_KEYS.filter_map do |key|
      message = values[key]
      next if message.blank?

      style = STYLES.fetch(flash_alert_style(key, message))
      FlashEntry.new(key:, message:, **style)
    end
  end

  def flash_alert_style(key, message)
    case key
    when :alert then :danger
    when :notice then success_notice?(message) ? :success : :info
    else key
    end
  end

  def success_notice?(message)
    text = message.to_s
    text.match?(SUCCESS_NOTICE) && !text.match?(NOT_DONE_NOTICE)
  end

  # The record a create/update/destroy notice is about (WithFlashMessages#annotate_crud_flash):
  # its name, linked when the page shown is not the record's own.
  def flash_subject_for(entry)
    subject = flash[:subject]
    return unless subject.is_a?(Hash) && %i[notice success].include?(entry.key)

    subject = subject.with_indifferent_access
    return if subject[:label].blank?

    if subject[:path].present?
      link_to(subject[:path], class: "flash-subject ms-1") do
        safe_join([subject[:label], tag.i(class: "ti ti-arrow-right ms-1", aria: { hidden: true })])
      end
    else
      tag.strong(subject[:label], class: "flash-subject ms-1")
    end
  end

  # flash[:action] = { label:, path:, method: :get|:post, params: {}, turbo: true }
  # (set via WithFlashMessages#flash_action). The flash round-trips through the session, so keys
  # come back as strings.
  def flash_action_for(entry)
    action = flash[:action]
    return unless action.is_a?(Hash)

    action = action.with_indifferent_access
    return if action[:label].blank? || action[:path].blank?
    # An action belongs to one message: the error when there is one, else the notice.
    return unless (action[:for] || default_action_target).to_s == entry.key.to_s

    flash_action_button(action)
  end

  private

  def default_action_target
    %i[alert warning job_started success notice].find { |k| flash[k].present? }
  end

  def flash_action_button(action)
    html_class = "btn btn-sm btn-light rounded-pill px-3 ms-2 flash-action"
    method = (action[:method] || :get).to_sym
    if method == :get
      link_to(action[:label], action[:path], class: html_class, id: action[:id],
                                             data: (action[:turbo] == false ? { turbo: false } : {}))
    else
      button_to(action[:label], action[:path], method:, params: action[:params] || {}, id: action[:id],
                                               form: { class: "d-inline", data: { turbo: action[:turbo] != false } },
                                               class: html_class)
    end
  end
end
