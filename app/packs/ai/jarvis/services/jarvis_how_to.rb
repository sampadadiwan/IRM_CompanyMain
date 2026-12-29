# frozen_string_literal: true

# The "How to use" guide in the Jarvis panel: example questions, each sent to Jarvis with a click. The wording comes from the
# business test note (docs/modules/ai/jarvis/jarvis_business_test_note.md), without its tester-only parts.
#
# An example names a real record the user may open (their latest call, fund, investor ...), so a click gets an answer rather
# than "I can't find that". An example with no such record is left out, and a section with none is not shown.
#
# @example
#   JarvisHowTo.for(user) # => [{ title: "Ask", icon: "ti-message-question", tone: "primary", questions: ["Who is late on Call 4?", ...] }]
class JarvisHowTo
  # title, icon, Bootstrap tone, example questions; %{name} is filled from #names
  SECTIONS = [
    ["Ask anything", "ti-message-question", "primary",
     ["Who is late on %{call}?", "How much is outstanding on %{fund}, and how many investors are late?",
      "Show me the commitments for %{investor}", "What do we hold in %{fund}, at cost and fair value?"]],
    ["Filter a list", "ti-filter", "info",
     ["Show unverified KYCs of %{fund}", "Who are the investors in %{fund}?", "Which portfolio companies are held by %{fund}?"]],
    ["Your day", "ti-sun", "warning",
     ["Brief me", "Brief me since my last update", "What is waiting for my approval?", "Which uploads failed?"]],
    ["Get a review", "ti-checklist", "success",
     ["Review %{call}", "Review fund %{fund}", "Review investor %{investor}", "Review %{company}"]],
    ["How do I ...", "ti-help-circle", "secondary", ["How do I reissue a call notice?", "How do I record a payment from an investor?"]]
  ].freeze

  # Examples shown only to a user whose lookups include that area
  AREAS = { "What is waiting for my approval?" => "approvals", "Which uploads failed?" => "imports" }.freeze

  def self.for(user, reviews:) = new(user).sections(reviews:)

  def initialize(user)
    @user = user
  end

  # @param reviews [Boolean] whether this firm's Jarvis runs reviews
  def sections(reviews:)
    values = names
    SECTIONS.filter_map do |title, icon, tone, templates|
      next if title == "Get a review" && !reviews

      questions = templates.filter_map { |template| fill(template, values) if AREAS[template].nil? || McpAreas.open?(@user, AREAS[template]) }
      { title:, icon:, tone:, questions: } if questions.any?
    end
  end

  private

  def fill(template, values)
    keys = template.scan(/%\{(\w+)\}/).flatten.map(&:to_sym)
    format(template, values) if keys.all? { |key| values[key].present? }
  end

  # One name each, newest first: a few single-row reads through the user's own scopes
  def names
    # A call past its due date, so "who is late" has something to say
    call = scoped(CapitalCall).includes(:fund).where(due_date: ...Time.zone.today).order(due_date: :desc).first
    fund = call&.fund || scoped(Fund).order(id: :desc).first
    commitment = fund && scoped(CapitalCommitment).where(fund_id: fund.id).order(:id).first
    company = scoped(Investor).portfolio_companies.order(id: :desc).first
    { call: call && "#{call.name} of #{call.fund.name}", fund: fund&.name, investor: commitment&.investor_name, company: company&.investor_name }
  end

  def scoped(model) = Pundit.policy_scope(@user, model)
end
