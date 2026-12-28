class DemoEntity
  # What happens in a demo firm: who invests, what is called and paid, which companies do well, which loans go wrong, and the rates.
  # DemoEntity and its desks do the work through the app's own services; this file holds only the choices.
  #
  # Why: Jarvis is tested on several firms with the SAME names and different data (docs/modules/ai/jarvis/jarvis_evaluation_framework.md), so that a good
  # score can't come from having seen one firm's figures. STANDARD is the firm the task has always built. The others (setups/*.rb) say only what
  # is different.
  #
  # Dates are [quarter, days]: days after the end of one of the twelve finished quarters (0 is the oldest). [:today, days] is relative to today.
  # Amounts are in crores of the story (see Market). Companies and investors are always named as in India; Market#local renames them where asked.
  class Setup
    STANDARD = {
      # nil: the currency given to the task. names: :indian keeps the Indian names in any currency. foreign: [currency, commitment of the foreign folio]
      currency: nil, names: nil, foreign: nil, about: "Growth equity in Indian mid-market companies",
      # classes: [name, fee % a year, carry %, sponsor's own?]. fee_on: :commitment or :invested (cost of what is held when the quarter starts).
      # catch_up: once past the hurdle, carry on the whole profit (true) or only on the part above it (false)
      fund_one: { classes: [["Class A", 2, 20, false], ["Class B", 0, 0, true]], hurdle: 0.08, fee_on: :commitment, catch_up: true },
      fund_two: {
        classes: [["Class A", 2, 20, false], ["Class B", 0, 0, true]], hurdle: 0.08, fee_on: :commitment, catch_up: true,
        opens: [9, 20], folios: FUND_TWO, call: 8, more_calls: [], outcomes: {}, costs: 0.05,
        # Days after the fund opens. Meridian is always bought: a deal and its early-stage KPIs hang on it
        buys: [{ company: "Kirana", shares: 120_000, after: 30, premium: 1.02, notes: "Cross-fund round; advisory committee consent obtained" }],
        meridian: { shares: 40_000, crores: 6, after: 45 }
      },
      lps: LPS, late_close: { folio: "BR1-010", at: [1, 5], paid_after: 20 },
      secondary: { buyer: SECONDARY_BUYER, folio: "BR1-011", from: "BR1-009", ratio: 50, at: [7, 12] },
      top_ups: [{ folio: "BR1-006", crores: 2, at: [4, 30], reason: "Investor raised commitment after the first-year results" }],
      # outcomes: folio => what it did (FundBook::PAID_ON_TIME otherwise). days_to_pay: from the call to its due date
      calls: [
        { number: 1, purpose: "Initial drawdown", pct: 24, at: [0, 15] },
        { number: 2, purpose: "Retail and lending deals", pct: 18, at: [1, 8] },
        { number: 3, purpose: "Tandoor and Aster Labs", pct: 12, at: [3, 2], outcomes: { "BR1-009" => { pay: 1.02 } } },
        { number: 4, purpose: "CareFirst and follow-ons", pct: 11, at: [5, 2], outcomes: { "BR1-005" => { pay: 0 }, "BR1-007" => { pay: 0.6 } }, excluded: ["BR1-003"] },
        { number: 5, purpose: "Fees and reserves", pct: 4, at: [:today, -25], days_to_pay: 20, secondary: true,
          outcomes: { "BR1-005" => { pay: 0 }, "BR1-004" => { verify: false }, "BR1-002" => { pay: 0, notice: false, verify: false } } },
        { number: 6, purpose: "New platform deal", pct: 5, at: [:today, 7], secondary: true, approve: false }
      ],
      # profile: index in PortcoDemo::PROFILES. rerate: the price runs ahead of the profile's by this much a year. written_off: cut hard, then nothing.
      # last_priced: no valuation after that quarter. kpis: changes to the profile's figures
      purchases: [
        { profile: 1, at: [0, 40], stake: 0.08, rerate: 0.25 }, { profile: 5, at: [0, 65], stake: 0.07 }, { profile: 4, at: [1, 30], stake: 0.08 },
        { profile: 7, at: [1, 45], stake: 0.06, written_off: true }, { profile: 3, at: [1, 75], stake: 0.05, last_priced: 7 }, { profile: 2, at: [3, 25], stake: 0.07 },
        { profile: 0, at: [3, 50], stake: 0.12, foreign: true, rerate: 0.2 }, { profile: 6, at: [5, 25], stake: 0.07, rerate: 0.2 }
      ],
      # Changes the made-up KPI history of every company; nil keeps the one the profiles always give
      kpi_seed: nil,
      follow_ons: [{ company: "Kirana", shares: 150_000, at: [5, 30], premium: 1.04, notes: "Follow-on round at a 4% step-up" }],
      bridge: { company: "CareFirst", crores: 3, notes: 300_000, at: [10, 5], converted: [10, 65], discount: 0.2 },
      exits: [
        { company: "Sahaay", share: 0.4, at: [7, 45], premium: 1.05, title: "Distribution 1 — Sahaay partial exit", unpaid: [] },
        { company: "SwiftRoute", share: 1, at: [8, 40], premium: 1.1, title: "Distribution 2 — SwiftRoute sale", unpaid: ["BR1-006"] }
      ],
      last_payout: { title: "Distribution 3 — Escrow release", crores: 1, in_days: 10, approve: false },
      split: { company: "Kirana", into: 5 },
      # Crores a quarter; audit once a year in the March quarter, broken_deal in the sixth quarter
      costs: { legal: 0.03, trustee: 0.015, custody: 0.02, audit: 0.08, set_up: 0.6, broken_deal: 0.18, interest: 0.12, equalisation: 0.2 },
      ledger_issues: true,
      # budgets: actual x factor is the plan. missing: [company, quarter]. silent: asked for the last two quarters, never sent. restated: [company, quarter, factor]
      kpis: { budgets: { "Tandoor" => 1.22, "Kirana" => 0.97, "Sahaay" => 1.10 }, missing: [["Urban", 7]], silent: ["SkillSprout"], waiting: ["Sahaay"], restated: ["CareFirst", 9, 0.8] },
      # expects: the checks of the fund agreement that Fund I breaks. late, unsigned, unread, over_approval: whose committee note is what
      compliance: { company_limit: 13, late: "SkillSprout", unsigned: "CareFirst Bridge Note", unread: "CareFirst Clinics Pvt Ltd Equity", over_approval: "Tandoor",
                    expects: %w[lpa_ic_amount lpa_ic_note lpa_single_company], note_problems: %w[missing not_signed signed_late], costs_entered: true },
      scenarios: { sell: ["Aster", 3, 6], write_off: "Urban", mark_down: ["Tandoor", -25], follow_on: ["Kirana", 2, 30] },
      side_letters: {
        "BR1-001" => [
          ["reporting", "Quarterly portfolio report within 45 days of quarter end", "calendar_event", { quarterly: true }, true],
          ["mfn", "Most favoured nation: offer any better fee term given to a smaller investor", "ongoing", { mfn_relevant: true }, true],
          ["notice", "Send the annual ESG statement", "one_time", { due_in: -12 }, true]
        ],
        "BR1-002" => [["fees", "Management fee reduced to 1.75% from the third year", "ongoing", {}, false]]
      },
      # [what, due in days (or :last_quarter: 15 days after it ended), category, done?]
      tasks: [["Chase Malhotra Holdings for Calls 4 and 5; default notice drafted by counsel", -3, "IR", false],
              ["Match the unidentified receipt to Iyer Family Office and verify it", 1, "Finance", false],
              ["Clear the AML name match for Coromandel Capital", 2, "Compliance", false],
              ["Get an independent valuation of Urban Loom", -30, "Portfolio Company", false],
              ["File the quarterly regulatory report", :last_quarter, "Compliance", true]],
      # [folio, days ago, what was said]
      notes: [["BR1-005", 6, "Spoke to the finance head: liquidity problem, asked for 60 more days. We have not agreed."],
              ["BR1-001", 6, "Annual review went well. Wants more detail on the SkillSprout write-off."]],
      # [title, in days]
      meetings: [["Advisory committee: cross-fund Kirana round", 21]],
      deals: { monsoon: {}, meridian: {}, monsoon_crores: 40, monsoon_pre_money: 160, meridian_crores: 3.5 },
      # The debt fund. nil: DemoEntity::CreditDesk's own story
      credit: {},
      # Changes to EvergreenDemoFund's amounts for the currency
      open_fund: {},
      # nil: none (they are added with ONLY=advisors)
      advisors: nil,
      # nil: the list DemoEntity#issues has always printed
      issues: nil
    }.freeze

    KEYS = %w[simple complex messy].freeze

    # @param key [String, nil] one of KEYS; blank is the standard firm
    def self.fetch(key)
      return new({}) if key.blank?
      raise ArgumentError, "SETUP must be one of #{KEYS.join(', ')} (got #{key.inspect})" unless KEYS.include?(key.to_s)

      require_relative "setups/#{key}"
      new(const_get(key.to_s.upcase), key: key.to_s)
    end

    attr_reader :key

    # Hashes are merged one level at a time; a list, or the folios of a fund, replaces the standard one whole
    def initialize(changes, key: nil)
      unknown = changes.keys - STANDARD.keys
      raise ArgumentError, "Unknown in the setup: #{unknown.join(', ')}" if unknown.any?

      @key = key
      @choices = STANDARD.merge(changes) do |name, standard, changed|
        standard.is_a?(Hash) && changed.is_a?(Hash) && %i[lps side_letters].exclude?(name) ? standard.merge(changed) : changed
      end
    end

    def [](name) = @choices.fetch(name)
    def standard? = key.nil?
  end
end
