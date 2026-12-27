# frozen_string_literal: true

# Changes a stakeholder's name, category or city, as their edit form does
class JarvisUpdateStakeholder < JarvisAction
  include JarvisStakeholderValues

  KEY = "update_stakeholder"
  LABEL = "Change a stakeholder"
  ABOUT = "changes a stakeholder's name, category or city. Send only what changes. Email, PAN and bank details are changed on their page."
  FIELDS = [
    Field.new(name: "investor_id", type: "id", label: "Stakeholder", about: "the stakeholder's id from a lookup", required: true),
    Field.new(name: "name", type: "line", label: "Name", about: "the new name"),
    Field.new(name: "category", type: "line", label: "Category", about: "the firm's own words"),
    Field.new(name: "city", type: "line", label: "City", about: "the city")
  ].freeze
  COLUMNS = { "name" => "investor_name", "category" => "category", "city" => "city" }.freeze

  def problem
    return "That stakeholder was not found, or you can't open it." unless investor
    return "Step #{self.class.step_number(inputs['investor_id'])} creates them: change the values there instead." if promised?("investor_id")
    return "You can't change #{investor.investor_name}." unless policy_allows?(investor, :update?)
    return category_problem if category_problem
    return "Say what to change: the name, the category or the city." if given.empty?
    return "That is already so. Nothing would change." if changed.empty?
    return "#{investor.investor_name} is a portfolio company. Its category can only be changed on its page." if changed.key?("category") && investor.category == "Portfolio Company"

    copy = Investor.find(investor.id)
    trial { errors_of(copy.tap { |record| record.assign_attributes(attributes) }) }
  end

  def preview
    { "icon" => "edit", "tone" => "blue", "title" => "Change a stakeholder", "desc" => investor.investor_name,
      "changes" => changed.map { |key, after| { "label" => self.class.field(key).label, "before" => investor[COLUMNS[key]].presence || "Not set", "after" => after } },
      "notes" => [("The new name is also shown on their commitments, calls and distributions." if changed.key?("name"))].compact,
      "sources" => [source(investor.investor_name, LOOKED_UP), source("New values", HEARD)] }
  end

  def apply
    investor.assign_attributes(attributes)
    save!(investor)
  end

  def figures = given.keys.index_with { |key| investor[COLUMNS[key]].to_s }

  def subject = "Investor:#{inputs['investor_id']}"

  private

  def investor = defined?(@investor) ? @investor : (@investor = find_record("investor_id", Investor))

  def given = @given ||= inputs.slice(*COLUMNS.keys).merge({ "category" => category }.compact)

  def changed = given.reject { |key, after| investor[COLUMNS[key]].to_s == after }

  def attributes = given.transform_keys { |key| COLUMNS[key] }
end
