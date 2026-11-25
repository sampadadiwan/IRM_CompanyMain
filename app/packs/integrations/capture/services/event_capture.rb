# A calendar event on an investor, captured from another system: title, start and end (or all day) in
# the firm's time zone. slack-capture *Extending*, built with M1. Worked examples H12, E21, E22.
module EventCapture
  MAX_TITLE = 100

  module_function

  def label = "event"
  def plural = "events"
  def owner_types = ["Investor"]

  def validate(attrs)
    title = attrs[:text].to_s.strip
    return "Add a title for the event." if title.empty?
    return "Event titles are limited to 100 characters." if title.length > MAX_TITLE
    return "Give the event a date." unless attrs[:on]
    return "The event ends before it starts." if attrs[:start_time] && attrs[:end_time] && attrs[:end_time] < attrs[:start_time]

    nil
  end

  def build(user:, owner:, attrs:, system:, context:)
    event = Event.new(entity_id: owner.entity_id, user:, owner:, source: "slack")
    apply(event, attrs, system:, context:)
  end

  def apply(event, attrs, system:, context:)
    event.title = attrs[:text].to_s.strip
    if attrs[:start_time]
      event.all_day = false
      event.start_time = attrs[:start_time]
      event.end_time = attrs[:end_time] || (attrs[:start_time] + 1.hour)
    else
      event.all_day = true
      event.start_time = attrs[:on].in_time_zone.beginning_of_day
      event.end_time = attrs[:on].in_time_zone.end_of_day
    end
    event.description = IntegrationCaptureKinds.source_line(system, context, attrs[:on])
    event
  end

  def fingerprint(event)
    Digest::SHA256.hexdigest([event.title, event.start_time&.utc&.iso8601, event.end_time&.utc&.iso8601, event.all_day].to_json)
  end

  def summary(event, user) = "Event saved · #{event.owner.investor_name} · by #{user.full_name}"

  def saved_message(event)
    when_text = I18n.l(event.start_time.to_date, format: :email, locale: :en)
    when_text += " #{event.start_time.strftime('%H:%M')}-#{event.end_time.strftime('%H:%M')}" unless event.all_day
    "Saved to #{event.owner.investor_name}'s calendar: #{event.title}, #{when_text}."
  end
end
