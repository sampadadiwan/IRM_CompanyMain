# frozen_string_literal: true

# Changes a deal's name, amount, status or start date, as its edit form does (UpdateDeal)
class JarvisUpdateDeal < JarvisAction
  include JarvisDealValues

  KEY = "update_deal"
  LABEL = "Change a deal"
  ABOUT = "changes a deal's name, amount, status or start date. Send only what changes. Archiving it is done on its page."
  FIELDS = [
    DEAL,
    Field.new(name: "name", type: "line", label: "Name", about: "the new name"),
    Field.new(name: "amount", type: "number", label: "Deal amount", about: "in the deal's currency, in full"),
    Field.new(name: "status", type: "line", label: "Status", about: "such as Open or Closed"),
    Field.new(name: "start_date", type: "date", label: "Start date", about: "YYYY-MM-DD")
  ].freeze

  def problem
    return deal_problem if deal_problem
    return "Step #{self.class.step_number(inputs['deal_id'])} creates that deal: change the values there instead." if promised?("deal_id")
    return "Say what to change: the name, the amount, the status or the start date." if attributes.empty?
    return "That is already so. Nothing would change." if changed.empty?
    return "The amount must be more than 0." if inputs["amount"] && !inputs["amount"].to_d.positive?

    copy = Deal.find(deal.id)
    copy.assign_attributes(attributes)
    errors_of(copy)
  end

  def preview
    { "icon" => "edit", "tone" => "blue", "title" => "Change a deal", "desc" => deal.name,
      "changes" => changed.map { |name, after| { "label" => name.delete_suffix("_cents").humanize, "before" => shown(name, deal[name]), "after" => shown(name, after) } },
      "sources" => [source(deal.name, LOOKED_UP), source("New values", HEARD)] }
  end

  def apply
    deal.assign_attributes(attributes)
    result = UpdateDeal.call(deal:)
    raise Failed, "#{result[:errors].presence || deal.errors.full_messages.to_sentence}." unless result.success?

    deal
  end

  def figures = attributes.keys.index_with { |name| deal[name].to_s }

  def subject = "Deal:#{inputs['deal_id']}"

  private

  def attributes
    @attributes ||= { "name" => inputs["name"], "status" => inputs["status"], "start_date" => inputs["start_date"]&.to_date, "amount_cents" => inputs["amount"] && (inputs["amount"].to_d * 100) }.compact
  end

  def changed = attributes.reject { |name, after| deal[name] == after }

  def shown(name, value)
    return "Not set" if value.blank?
    return money(value, deal.currency) if name == "amount_cents"

    value.is_a?(Date) ? day(value) : value.to_s
  end
end
