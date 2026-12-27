# frozen_string_literal: true

# Changes a call's name or dates, as its edit form does. Figures stay on the form: they change what every investor pays.
class JarvisUpdateCapitalCall < JarvisCallAction
  KEY = "update_capital_call"
  LABEL = "Change a capital call"
  ABOUT = "changes a call's name, due date or call date. Send only what changes. Percentages and amounts are changed on the call's page."
  FIELDS = [
    CALL,
    Field.new(name: "name", type: "line", label: "Name", about: "the new name"),
    Field.new(name: "due_date", type: "date", label: "Due date", about: "YYYY-MM-DD"),
    Field.new(name: "call_date", type: "date", label: "Call date", about: "YYYY-MM-DD")
  ].freeze
  NAMES = { "name" => "Name", "due_date" => "Due date", "call_date" => "Call date" }.freeze

  def problem
    return call_problem if call_problem
    return "Step #{self.class.step_number(inputs['capital_call_id'])} creates that call: change the values there instead." if promised_call?
    return "Say what to change: the name, the due date or the call date." if given.empty?
    return "That is already so. Nothing would change." if changed.empty?
    # It withdraws a second approver's approval, and re-dates amounts investors were told
    return "#{call.name} is approved. Its call date can only be changed on its page." if changed.key?("call_date") && call.approved

    copy = CapitalCall.find(call.id)
    copy.assign_attributes(given)
    return "The due date is before the call date." if copy.due_date && copy.call_date && copy.due_date < copy.call_date

    errors_of(copy)
  end

  def preview
    { "icon" => "edit", "tone" => "blue", "title" => "Change a capital call", "desc" => name,
      "changes" => changed.map { |key, after| { "label" => NAMES.fetch(key), "before" => shown(call.public_send(key)), "after" => shown(after) } },
      "notes" => notes, "expect" => { "redated" => changed.key?("call_date") }, "sources" => [call_source, source("New values", HEARD)] }
  end

  def apply
    call.assign_attributes(given)
    result = CapitalCallUpdate.call(capital_call: call, current_user: user)
    raise Failed, "#{result[:errors].presence || call.errors.full_messages.to_sentence}." unless result.success?

    call
  end

  # A new call date is copied to every investor's amount in the background
  def waiting_for(record, shown = {})
    return unless shown.dig("expect", "redated")

    left = record.capital_remittances.where.not(remittance_date: record.call_date).or(record.capital_remittances.where(remittance_date: nil)).count
    "#{count_of(left, 'folio')} still to be given the new call date." if left.positive?
  end

  def figures = given.keys.index_with { |key| call.public_send(key).to_s }

  private

  def given = inputs.slice(*NAMES.keys)

  def changed = given.reject { |key, after| call.public_send(key).to_s == after }

  def shown(value) = value.is_a?(String) && !value.match?(/\A\d{4}-\d{2}-\d{2}\z/) ? value : day(value)

  def notes
    list = ["No investor is told about the change."]
    list << "The notices already made still show the old details. Make them again if investors should see the new ones." if generated_notices(call).exists?
    list << "Fees that depend on the call date are worked out again." if changed.key?("call_date")
    list
  end
end
