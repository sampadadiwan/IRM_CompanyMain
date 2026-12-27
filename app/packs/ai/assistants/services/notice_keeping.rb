# frozen_string_literal: true

# What the notice records can and cannot tell. Two things made the lookups say wrong things as facts (Dec 27, 2026):
#
#   deleted  the nightly job deletes a firm's notices after its keeping time (DailyMorningJob, 2 months unless changed). With none on
#            record for a call of last year, "nobody was notified" is a guess: it is too old to tell.
#   sandbox  while a firm is in sandbox its emails go to its own test address (ApplicationMailer#setup_defaults), and are still recorded as
#            sent to the investor.
#
# Read by explain_notice_status, list_notifications and investor_people. The test address itself is never returned.
module NoticeKeeping
  TOO_OLD = "too old to tell"
  SANDBOX = "Sandbox is on: every email goes to the firm's own test address and not to the person named, and copies are dropped. " \
            "An email is still recorded as sent to that person."

  module_function

  # What the setting is for a firm that never chose one (the column's own default)
  DEFAULT_MONTHS = 2

  # @param entity [Entity] the firm that sent the notices
  def months(entity) = entity.entity_setting.notification_retention_months || DEFAULT_MONTHS

  # The first day whose notices are all still held
  def kept_since(entity) = Time.zone.today - months(entity).months

  # @param day [Date, Time, nil] when the notice would have gone out
  def too_old?(entity, day) = day.present? && day.to_date < kept_since(entity)

  def sandbox?(entity) = entity.entity_setting.sandbox ? true : false

  # @return [String, nil]
  def sandbox_note(entity) = (SANDBOX if sandbox?(entity))

  # What an empty list of notices means
  def none_on_record(entity)
    "CapHive deletes this firm's notices after #{months(entity)} months, so none from before #{I18n.l(kept_since(entity))} can be on record. " \
      "None on record does not prove that none was sent."
  end
end
