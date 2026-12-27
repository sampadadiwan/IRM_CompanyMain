# frozen_string_literal: true

# A new stakeholder with their basic details, as the New Stakeholder form saves one
class JarvisCreateStakeholder < JarvisAction
  include JarvisStakeholderValues

  KEY = "create_stakeholder"
  LABEL = "Create a stakeholder"
  ABOUT = "a new investor, portfolio company or other stakeholder. No contact is added and nobody is emailed. Look the name up first: they may already be there."
  FIELDS = [
    Field.new(name: "name", type: "line", label: "Name", about: "as the user said it", required: true),
    Field.new(name: "category", type: "line", label: "Category", about: "the kind of stakeholder, in the firm's own words. Ask if the user did not say", required: true),
    Field.new(name: "email", type: "line", label: "Email", about: "their main email address. Read it back to the user letter by letter", required: true),
    Field.new(name: "city", type: "line", label: "City", about: "only if said")
  ].freeze
  def self.creates = "Investor"

  def problem
    return "You can't create stakeholders." unless policy_allows?(build, :create?)

    # Validating one also saves the account it is linked to, so it is tried and taken back
    category_problem || trial { errors_of(build) }
  end

  def preview
    { "icon" => "user-plus", "tone" => "blue", "title" => "Create the stakeholder #{inputs['name'].squish}", "desc" => [category, inputs["email"], inputs["city"]].compact.join(" · "),
      "notes" => [("You already have #{names(similar)}. Check that this is someone else." if similar.any?), "If this email already has a CapHive account, they are linked to it, so check the address.", "No contact is added, and nobody is emailed."].compact,
      "sources" => [source("Name, category and email", HEARD)] }
  end

  def apply = save!(build)

  def draft_record = build

  # The same person twice is a mishearing
  def subject = "Stakeholder:#{inputs['email'].to_s.strip.downcase}"

  private

  def build = Investor.new(entity: user.entity, investor_name: inputs["name"], category:, primary_email: inputs["email"], city: inputs["city"])

  # The first word is what is usually heard right: "Arora Holding" and "Arora Holdings"
  def similar
    word = inputs["name"].split.first.to_s
    return [] if word.length < 4

    @similar ||= Pundit.policy_scope!(user, Investor).where("investor_name LIKE ?", "#{Investor.sanitize_sql_like(word)}%").order(:investor_name).limit(6).pluck(:investor_name)
  end
end
