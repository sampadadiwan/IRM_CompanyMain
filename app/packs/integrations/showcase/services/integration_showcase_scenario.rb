# Base for showcase scenarios (integration-showcase, cards ② ③). A scenario is an ordered list of steps;
# each step does one real thing — through CapHive's own services or the simulated vendor — then checks
# its outcome and returns what to show in the CapHive and vendor columns.
class IntegrationShowcaseScenario
  # A step's check failed: shown as ✗ with what was expected and what happened (X1)
  class Failed < StandardError
    attr_reader :expected, :got

    def initialize(expected:, got:)
      @expected = expected
      @got = got
      super("Expected: #{expected} · Got: #{got}")
    end
  end

  Step = Data.define(:title, :side, :method_name)
  Result = Data.define(:caphive, :vendor, :links) do
    def self.of(caphive: nil, vendor: nil, links: []) = new(caphive:, vendor:, links:)
  end

  class << self
    attr_reader :key, :title, :milestone, :description, :vendor

    # vendor: the simulated system in the scenario's right-hand column
    def scenario(key:, title:, milestone:, description:, vendor: "Slack")
      @key = key
      @title = title
      @milestone = milestone
      @description = description
      @vendor = vendor
    end

    def steps = @steps ||= []

    def step(title, side:, method_name:)
      steps << Step.new(title:, side:, method_name:)
    end
  end

  # The features this scenario exercises exist in this codebase (D7); else "Coming in <milestone>"
  def available? = true

  attr_reader :entity, :showcase, :user, :ctx

  def initialize(entity:, showcase:, user:, ctx:)
    @entity = entity
    @showcase = showcase
    @user = user
    @ctx = ctx
  end

  # [{ok:, label:, fix:}] — what must be true before the scenario can run
  def ready_checks
    [{ ok: showcase&.ready?, label: "Showcase prepared", fix: :prepare }]
  end

  def ready? = ready_checks.all? { |check| check[:ok] }

  private

  def check!(condition, expected:, got:)
    raise Failed.new(expected:, got:) unless condition
  end

  def url_helpers = Rails.application.routes.url_helpers
end
