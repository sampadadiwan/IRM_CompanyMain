# frozen_string_literal: true

# Jarvis's tools for managing a capital distribution. Jarvis reads what can be done and PROPOSES it; it has no tool that approves, pays, emails
# or creates. A proposal becomes a card on the panel; the person opens it and only their passkey applies it (DistributionActionConfirm).
#
#   distribution_options(capital_distribution_id)                                   what can be done now, and what is in the way
#   propose_distribution_action(capital_distribution_id, action, investors?, ...)   one change to a distribution
#   propose_new_distribution(fund_id, title, distribution_date, income?, ...)       a new distribution, shares worked out first
#
# To JarvisToolRunner each looks like a lookup (counted, recorded, replayed on a repeat), the same shape as JarvisOutboxTools::Tool. Nothing the
# model sends is trusted: ids are found in the user's Pundit scope, names must match a payment of that distribution, and an argument the action does
# not take is refused, because "mark Arora paid" with the name dropped would mark everyone.
#
# @see docs/modules/ai/jarvis/jarvis_distribution_management_design.md
module JarvisDistributionTools
  MAX_NAMES = 50
  NOT_YET = "It is on screen as a card. You cannot confirm it: the user must open the card and confirm with their passkey. Nothing has been done yet."

  ID = { type: "integer", description: "The distribution's id, from a list_capital_distributions lookup" }.freeze
  DECLARATIONS = {
    "distribution_options" => {
      description: "What this user can do to one capital distribution now, and what is in the way. Use it for \"what's next on this distribution\" or \"can I approve it\". It changes nothing.",
      parameters: { type: "object", properties: { capital_distribution_id: ID }, required: %w[capital_distribution_id] }
    },
    "propose_distribution_action" => {
      description: "Propose ONE change to a capital distribution, only when the user asks for it. It shows a card on screen; YOU CANNOT carry it out: the user confirms with " \
                   "their passkey. action: approve; request_approval (ask a colleague to approve); generate_notices; mark_payments_completed (records the money as paid out); " \
                   "email_investors; redeem_units; recompute_fees; edit_details (a new name or date).",
      parameters: { type: "object",
                    properties: { capital_distribution_id: ID,
                                  action: { type: "string", enum: DistributionActionPlan::KEYS, description: "The one thing to do" },
                                  investors: { type: "array", items: { type: "string" }, description: "mark_payments_completed only: these investors, as the user said the names. Leave out for every unpaid payment" },
                                  title: { type: "string", description: "edit_details only: the new name" },
                                  distribution_date: { type: "string", description: "edit_details only: the new date, YYYY-MM-DD" },
                                  said_count: { type: "integer", description: "How many payments or investors the user said, if they gave a number" } },
                    required: %w[capital_distribution_id action] }
    },
    "propose_new_distribution" => {
      description: "Propose a new capital distribution for a fund, with each investor's share worked out. It shows a card on screen; YOU CANNOT create it: the user confirms with their " \
                   "passkey. Ask for the name, the date and at least one amount if the user has not said them; never make one up.",
      parameters: { type: "object",
                    properties: { fund_id: { type: "integer", description: "The fund's id, from a list_funds lookup" },
                                  title: { type: "string", description: "Its name" },
                                  distribution_date: { type: "string", description: "YYYY-MM-DD" },
                                  income: { type: "number", description: "Income to distribute, in the fund's currency, in full (2 crore is 20000000)" },
                                  face_value_for_redemption: { type: "number", description: "Face value to redeem, in full" },
                                  reinvestment: { type: "number", description: "Amount reinvested, in full" },
                                  distribution_on: { type: "string", enum: DistributionReview::Preview::BASES, description: "How it is shared. Default Commitment Percentage" },
                                  email_investors: { type: "boolean", description: "Whether investors may be emailed once paid. Default true" } },
                    required: %w[fund_id title distribution_date] }
    }
  }.freeze
  NAMES = DECLARATIONS.keys.freeze

  class Tool
    attr_reader :name

    def initialize(name, user, session)
      @name = name
      @user = user
      @session = session
      @turn_seq = 0
      @page_scope = nil
    end

    def description = DECLARATIONS.fetch(name)[:description]
    def parameters_schema = DECLARATIONS.fetch(name)[:parameters].deep_stringify_keys

    # The runner hands over the turn and the session's "This page" limit
    def bind(turn_seq:, page_scope: nil)
      @turn_seq = turn_seq
      @page_scope = page_scope
    end

    # @return [String, nil] why the arguments are no good, in words the model can act on (nothing is used up)
    def check(args)
      schema = parameters_schema
      unknown = args.keys - schema["properties"].keys
      return "unknown argument: #{unknown.join(', ')}. Allowed: #{schema['properties'].keys.join(', ')}" if unknown.any?

      missing = schema["required"].reject { |key| args[key].to_s.strip.present? }
      return "#{missing.join(', ')} #{missing.one? ? 'is' : 'are'} required" if missing.any?

      id = args["capital_distribution_id"] || args["fund_id"]
      return "the id must be a number from a lookup" unless id.to_s.match?(/\A\d+\z/)

      action_problem(args) if name == "propose_distribution_action"
    end

    def execute(**args) = send(name, args.stringify_keys)

    private

    # An argument that belongs to another action is refused, never ignored
    def action_problem(args)
      action = args["action"]
      return "action must be one of: #{DistributionActionPlan::KEYS.join(', ')}" unless DistributionActionPlan::KEYS.include?(action)
      return "only mark_payments_completed can be limited to some investors; #{action} is for the whole distribution" if args.key?("investors") && action != "mark_payments_completed"
      return "title and distribution_date are for edit_details only" if (args.key?("title") || args.key?("distribution_date")) && action != "edit_details"
      return "said_count must be a whole number" unless args["said_count"].nil? || args["said_count"].to_s.match?(/\A\d+\z/)
      return unless args.key?("investors")

      names = args["investors"]
      # An empty list is "none of them", which must not become "all of them"
      "investors must be a list of 1 to #{MAX_NAMES} names; leave it out for every unpaid payment" unless names.is_a?(Array) && names.size.between?(1, MAX_NAMES) && names.all? { |text| text.is_a?(String) && text.strip.present? }
    end

    # ---- Reading ------------------------------------------------------------------------------------------------------------------------

    def distribution_options(args)
      dist, problem = find_distribution(args)
      return said(problem) if problem

      actions = JourneyReadCache.around { DistributionActionPlan.new(@user, dist).actions }
      lines = actions.reject { |action| action.state == "not_applicable" }.map do |action|
        "#{action.label}: #{action.available? ? "can be done now#{" (#{payments_words(action.payments)})" if action.payments}" : action.reason}"
      end
      words = ["#{dist} of #{dist.fund.name}.", *lines, DistributionActionPlan::ON_SCREEN].join("\n")
      rows = actions.map { |action| { "action" => action.label, "state" => action.state.humanize, "payments" => action.payments, "note" => action.reason } }
      { "data" => {}, "rows" => rows, "words" => words, "figures" => actions.filter_map(&:payments).uniq }
    end

    # ---- Proposing ----------------------------------------------------------------------------------------------------------------------

    def propose_distribution_action(args)
      dist, problem = find_distribution(args)
      return said(problem) if problem

      params = args.slice("title", "distribution_date", "said_count").compact_blank
      if args["investors"]
        ids, problem = payment_ids(dist, args["investors"])
        return said("#{problem} Nothing was proposed.") if problem

        params["payment_ids"] = ids
      end

      result = DistributionActionPropose.act(user: @user, dist:, key: args["action"], params:, jarvis_session: @session, turn_seq: @turn_seq)
      return said("#{result.refusal} Nothing was proposed.") unless result.ok?

      action = result.action
      about = [(payments_words(action.payments) if action.payments), (spoken(action.cents, dist.fund.currency) if action.cents)].compact.join(", ")
      words = ["Proposed: #{action.label.downcase}, #{dist} of #{dist.fund.name}#{" (#{about})" if about.present?}.", *action.effects.map(&:title), NOT_YET].join("\n")
      card(result.proposal, action.effects, words, figures: [action.payments, major(action.cents)])
    end

    def propose_new_distribution(args)
      fund = Pundit.policy_scope!(@user, Fund).find_by(id: args["fund_id"].to_i)
      return said(McpRecordLookup::NOT_FOUND) unless fund
      return said(JarvisPageScope.other_record_refusal(@page_scope)) if @page_scope && !(@page_scope["type"] == "Fund" && @page_scope["id"].to_i == fund.id)

      result = DistributionActionPropose.create(user: @user, fund:, params: args.slice(*DistributionDraft::KEYS), jarvis_session: @session, turn_seq: @turn_seq)
      return said("#{result.refusal} Nothing was proposed.") unless result.ok?

      preview = result.draft.preview
      amounts = DistributionDraft::AMOUNTS.filter_map { |key, label| "#{label.downcase} #{spoken(args[key].to_d * 100, fund.currency)}" if args[key].to_d.positive? }
      words = ["Proposed: create #{args['title']} in #{fund.name}, #{amounts.to_sentence}, for #{preview[:investors_count]} folios by #{preview[:basis]}.",
               "Creating it does not approve it and emails nobody.", (DistributionDraft::NEVER_EMAILED if result.draft.never_emailed?), NOT_YET].compact.join("\n")
      columns = preview[:investors].flat_map(&:keys).uniq
      rows = preview[:investors].map { |row| columns.to_h { |column| [column.to_s, row[column]] } }
      card(result.proposal, result.draft.effects, words, rows:, figures: [preview[:investors_count], *amounts_of(args)])
    end

    def card(proposal, effects, words, figures:, rows: [])
      html = ApplicationController.render(partial: "jarvis/distribution_action_card", formats: [:html], locals: { proposal:, effects:, notes: [] })
      { "data" => {}, "rows" => rows, "words" => words, "screen_html" => html, "slot" => "outbox", "figures" => figures.compact }
    end

    # ---- Finding ------------------------------------------------------------------------------------------------------------------------

    # @return [Array(CapitalDistribution, nil), Array(nil, String)]
    def find_distribution(args)
      dist, message = McpRecordLookup.find(@user, "CapitalDistribution", args["capital_distribution_id"])
      return [nil, message] unless dist
      return [dist, nil] unless @page_scope

      # "This page": the distribution itself, or its fund
      on_page = { "CapitalDistribution" => dist.id, "Fund" => dist.fund_id }[@page_scope["type"]] == @page_scope["id"].to_i
      on_page ? [dist, nil] : [nil, JarvisPageScope.other_record_refusal(@page_scope)]
    end

    # Matched against EVERY payment, paid ones too: with Arora Holdings already paid, "mark Arora paid" must not quietly become Arora Trust.
    # Each name must match one investor here: a folio, the whole name, or words in it ("Arora" for "Arora Holdings").
    # Two investors ask which. One investor's several folios are all theirs, and the card's count shows it.
    # @return [Array(Array<Integer>, nil), Array(nil, String)]
    def payment_ids(dist, names)
      rows = dist.capital_distribution_payments.unscope(:order).pluck(:id, :investor_name, :folio_id, :completed)
      folded = rows.to_h { |id, investor, *| [id, JarvisNameFold.tokens(investor)] }
      ids = names.flat_map do |text|
        found = matches(text, rows, folded)
        return [nil, "No payment for #{text} in #{dist}."] if found.empty?

        investors = found.map(&:second).uniq
        return [nil, "Which #{text}: #{investors.first(5).to_sentence(two_words_connector: ' or ', last_word_connector: ', or ')}?"] if investors.size > 1

        open = found.reject(&:last)
        return [nil, "#{investors.first} is already marked completed in #{dist}."] if open.empty?

        open.map(&:first)
      end
      [ids.uniq, nil]
    end

    def matches(text, rows, folded)
      by_folio = rows.select { |_, _, folio, _| folio.to_s.casecmp?(text.strip) }
      return by_folio if by_folio.any?

      wanted = JarvisNameFold.tokens(text)
      return [] if wanted.empty?

      exact = rows.select { |id, *| folded[id] == wanted }
      exact.any? ? exact : rows.select { |id, *| (wanted - folded[id]).empty? }
    end

    # ---- Words --------------------------------------------------------------------------------------------------------------------------

    def payments_words(count) = "#{count} #{'payment'.pluralize(count)}"

    # In the firm's spoken style ("2 crore rupees"); the card keeps the exact figure
    def spoken(cents, currency)
      rules = JarvisHouseRule.for_session(@session)
      JarvisSpokenMoney.say(major(cents), currency, style: rules.amount_style, decimals: rules.spoken_decimals)
    end

    def major(cents) = cents && (cents.to_d / 100).to_f

    def amounts_of(args) = args.values_at("income", "face_value_for_redemption", "reinvestment").compact.map(&:to_f).select(&:positive?)

    def said(text) = { "data" => {}, "rows" => [], "words" => text }
  end

  # @return [Hash{String => Tool}]
  def self.for(user:, session:) = NAMES.index_with { |name| Tool.new(name, user, session) }
end
