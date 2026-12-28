# frozen_string_literal: true

# Jarvis's three tools for making changes. It SUGGESTS steps from the catalogue; the server checks them and draws the card; the person
# approves the whole plan there. No tool here approves, starts or stops anything (X9). Same shape as JarvisDistributionTools.
#
#   suggest_plan(steps)                    one plan of 1 to 10 steps, replacing any draft
#   revise_plan(changes?, remove?, add?)   the draft on screen, as a new version
#   plan_status()                          the latest plan and what each step did
module JarvisPlanTools
  # Asked once, for everything, before there is a plan
  ASK = "If a value is missing or unclear, ask the user for ALL of it in ONE short question, then call this again. Never make a value up."
  # The summary is said as the card appears: the card is only a draft, so there is nothing to agree to first
  SUMMARISE = "Now tell the user in one or two sentences what the steps will do, and any value they did not give (a default you or CapHive used), so they can correct it."
  NOT_YET = "It is on screen as a card. You cannot approve it: the user must press the button on the card. Nothing has been done yet."

  SAME_VALUES = { type: "object", description: "The same value names as in suggest_plan" }.freeze

  NAMES = %w[suggest_plan revise_plan plan_status].freeze

  module_function

  def step_schema(user)
    { type: "object", required: %w[action values],
      properties: { action: { type: "string", enum: JarvisActionCatalogue.offered(user), description: "What to do" },
                    values: { type: "object", properties: JarvisActionCatalogue.value_properties(user), description: "Only the values that action takes" } } }
  end

  # The long list of values is sent once, with suggest_plan. Every value is checked by its action whichever tool it comes through
  def revised_step_schema(user)
    { type: "object", required: %w[action values],
      properties: { action: { type: "string", enum: JarvisActionCatalogue.offered(user), description: "What to do" }, values: SAME_VALUES } }
  end

  def declaration(name, user)
    case name
    when "suggest_plan"
      { description: "Prepare one or more changes the user asked for, as ONE plan on a card. YOU CANNOT carry it out: the user approves it on screen. Put everything " \
                     "from one request in one plan, in order. Nothing can be deleted or cleared. " \
                     "Where an id is needed for something an earlier step makes, write \"step 1\". Actions:\n#{JarvisActionCatalogue.words(user)}",
        parameters: { type: "object", required: %w[steps], properties: { steps: { type: "array", items: step_schema(user), description: "1 to #{JarvisPlan::MAX_STEPS} steps, in order" } } } }
    when "revise_plan"
      { description: "Change the plan waiting on screen when the user corrects it (\"make it the 15th\", \"leave out the note\"). Step numbers are those on the card now. The user must then approve the new version.",
        parameters: { type: "object",
                      properties: { changes: { type: "array", description: "Steps to change, with only the values that change",
                                               items: { type: "object", required: %w[step values],
                                                        properties: { step: { type: "integer", description: "The step's number" },
                                                                      values: SAME_VALUES } } },
                                    remove: { type: "array", items: { type: "integer" }, description: "Numbers of the steps to leave out" },
                                    add: { type: "array", items: revised_step_schema(user), description: "New steps, put at the end" } } } }
    else
      { description: "How the user's latest plan stands: waiting for approval, running, done or stopped, and what each step did.", parameters: { type: "object", properties: {} } }
    end
  end

  class Tool
    attr_reader :name

    def initialize(name, user, session)
      @name = name
      @user = user
      @session = session
      @turn_seq = 0
    end

    def description = declared[:description]
    def parameters_schema = @parameters_schema ||= declared[:parameters].deep_stringify_keys

    def bind(turn_seq:)
      @turn_seq = turn_seq
    end

    # The shape only; what is inside a step is checked by its action
    # @return [String, nil]
    def check(args)
      allowed = parameters_schema["properties"].keys
      unknown = args.keys - allowed
      return "unknown argument: #{unknown.join(', ')}. Allowed: #{allowed.join(', ')}" if unknown.any?
      return if name == "plan_status"
      return ("steps must be a list of {action, values}" unless steps?(args["steps"])) if name == "suggest_plan"
      return "say what to change: changes, remove or add" if args.values.all?(&:blank?)
      return "add must be a list of {action, values}" if args.key?("add") && !steps?(args["add"])
      return "remove must be a list of step numbers" unless Array(args["remove"]).all? { |number| number.to_s.match?(/\A\d+\z/) }

      "changes must be a list of {step, values}" unless args["changes"].nil? || changes?(args["changes"])
    end

    def execute(**args) = send(name, args.stringify_keys)

    private

    def declared = @declared ||= JarvisPlanTools.declaration(name, @user)

    def steps?(list) = list.is_a?(Array) && list.any? && list.all? { |step| step.is_a?(Hash) && step["values"].is_a?(Hash) }

    def changes?(list) = list.is_a?(Array) && list.all? { |change| change.is_a?(Hash) && change["step"].to_s.match?(/\A\d+\z/) && change["values"].is_a?(Hash) }

    def planner = JarvisPlanner.new(@user, session: @session, turn_seq: @turn_seq)

    def plans = Pundit.policy_scope!(@user, JarvisPlan)

    def suggest_plan(args) = card(planner.suggest(args["steps"].map(&:deep_stringify_keys)), "Nothing was prepared.")

    def revise_plan(args)
      plan = plans.where(status: "draft").order(:id).last
      return said("There is no plan waiting. Use suggest_plan.") unless plan

      result = planner.revise(plan, changes: Array(args["changes"]).to_h { |change| [change["step"].to_i, change["values"]] },
                                    remove: Array(args["remove"]).map(&:to_i), add: Array(args["add"]).map(&:deep_stringify_keys))
      card(result, "The plan on screen is as it was.")
    end

    def plan_status(_args)
      plan = plans.where.not(status: %w[superseded dismissed]).order(:id).last
      plan ? drawn(plan, JarvisPlanWords.for_model(plan)) : said("There is no plan yet.")
    end

    def card(result, otherwise)
      return said("#{result.refusal} #{ASK} #{otherwise}") unless result.ok?

      passkey = "It needs the user's passkey." if result.plan.passkey_needed?
      drawn(result.plan, [JarvisPlanWords.for_model(result.plan), result.note, passkey, SUMMARISE, NOT_YET].compact.join("\n"))
    end

    def drawn(plan, words)
      html = ApplicationController.render(partial: "jarvis_plans/card", formats: [:html], locals: { plan: })
      { "data" => {}, "rows" => [], "words" => words, "screen_html" => html, "slot" => "outbox", "figures" => [plan.steps.size] }
    end

    def said(text) = { "data" => {}, "rows" => [], "words" => text }
  end

  # @return [Hash{String => Tool}]
  def for(user:, session:) = NAMES.index_with { |name| Tool.new(name, user, session) }
end
