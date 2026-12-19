# frozen_string_literal: true

# The evidence a Jarvis review is written from (docs/modules/ai/jarvis/jarvis_reviews_design.md §2, §6). Pure Ruby, no model: for one
# record, read by id and as the signed-in user (McpToolBridge, so Pundit scopes and area gates are the ones every lookup has), the pack
# is a list of FACTS and a list of FLAGS.
#
#   fact   { id: "f3", label: "Investors who have not paid", value: 12, unit: "count", currency: nil, as_of: "2026-12-19" }
#          value is a raw number (or a string for text and ISO dates), never "₹56 Cr"; unit is count, days, percent, currency, date or text
#   flag   { id: "g2", severity: "high", section: "Payments", text: "…", fact_ids: ["f3", "f4"],
#            kind: "issue", who: "fund", actions: [{ "label" => "Draft reminders", "path" => "/capital_calls/4" }], key: "unpaid" }
#          kind: issue (Needs you), good (Going well), data (Data issues), info (For information); who acts: fund, investor or company;
#          actions: buttons to the screen where it is fixed; key: a stable name, so the next review can say the problem is new or gone
#   layout verdict, key-number tiles, tables, trends (JarvisReviewLayout): worked out in Ruby, never by the model
#
# Every count, total, age and percentage is worked out here. The writer model never does arithmetic: it explains flags in the order
# given and cites fact ids, and JarvisReviewVerifier checks each figure it writes against the facts it cites. Names never reach a
# filter: a builder takes the record's id.
module JarvisReviewPack
  KINDS = %w[capital_call capital_distribution investor fund_onboarding fund kpi_comparison fund_portfolio portfolio_company].freeze
  # The kinds start_review offers (its enum). Every one has a builder today; NOT_YET stays for a kind added to the enum before its
  # builder. A note is not a kind here: write_note builds it from the sitting (builder_for "note").
  BUILT = KINDS
  NOT_YET = "I can't review that kind of record yet."

  # subject: the record's words ("Capital call Call 4 of Fund II"); sections: the titles the writer must use, in order
  # A note (kind "note") also carries who it is for (audience), what it is about, and its "Data as of" line, all worked out in Ruby
  Pack = Struct.new(:kind, :id, :subject, :as_of, :sections, :facts, :flags, :audience, :about, :data_as_of, :used, :layout, :template, keyword_init: true) do
    def fact(id) = facts.find { |fact| fact[:id] == id }
  end

  # Numbers and flags are collected here so a builder only says what it saw
  class Sheet
    # "info" is a plain statement of position (what we hold, a KPI figure), not an issue: written up and checked, never a chip
    SEVERITIES = %w[high medium low info].freeze
    # How the card groups a flag (owner, Dec 19, 2026: good news was showing as an issue chip). The default follows the severity.
    KINDS = %w[issue good data info].freeze
    WHO = %w[fund investor company].freeze

    attr_reader :facts, :flags, :layout

    def initialize(as_of)
      @as_of = as_of
      @facts = []
      @flags = []
      @layout = JarvisReviewLayout.new
    end

    # @return [String] the new fact's id
    def fact(label, value, unit: "count", currency: nil)
      id = "f#{@facts.size + 1}"
      @facts << { id: id, label: label.to_s, value: value, unit: unit, currency: currency, as_of: @as_of.iso8601 }
      id
    end

    # @param kind [String, nil] issue, good, data or info; nil: info for an info flag, else issue
    # @param who [String] who has to act: fund (the fund team), investor or company
    # @param actions [Array<Array(String, String)>] [label, app path] buttons, at most 2 ("/capital_calls/4")
    # @param key [String, nil] stable name of the problem for "what changed since your last review"
    # @return [String] the new flag's id
    def flag(severity, section, text, fact_ids, kind: nil, who: "fund", actions: [], key: nil)
      raise ArgumentError, "severity" unless SEVERITIES.include?(severity)

      kind ||= severity == "info" ? "info" : "issue"
      raise ArgumentError, "kind" unless KINDS.include?(kind)
      raise ArgumentError, "who" unless WHO.include?(who)

      id = "g#{@flags.size + 1}"
      buttons = Array(actions).first(2).filter_map { |label, path| { "label" => label.to_s, "path" => path.to_s } if path.to_s.match?(%r{\A/(?!/)}) }
      @flags << { id: id, severity: severity, section: section, text: text, fact_ids: Array(fact_ids), kind: kind, who: who, actions: buttons, key: key }.compact
      id
    end

    # High first, then medium, low, info; the order inside a severity is the order they were found in
    def ordered_flags = @flags.sort_by.with_index { |flag, index| [SEVERITIES.index(flag[:severity]), index] }
  end

  module_function

  # @param kind [String]
  # @param id [Integer, String]
  # @param user [User] the signed-in user: the record is found through their Pundit scope, so one they cannot see reads as missing
  # @param on_step [#call, nil] gets a plain-words label before each read (progress card, cancel check)
  # @return [Pack, nil] nil when there is no such record for this user (or no builder yet)
  # @param extra [Hash] only what the kind needs: kpis: for kpi_comparison; session:, about:, audience: for a note (built from the
  #   sitting, not read by id). The runner passes nothing else, so every other builder keeps its plain (user:, id:, on_step:) signature.
  def build(kind:, id:, user:, on_step: nil, **extra)
    builder = builder_for(kind)
    return nil unless builder

    pack = builder.new(user: user, id: id, on_step: on_step, **extra).build
    pack && shaped(pack, user)
  end

  # The firm's review template (JarvisReviewSettings), applied the same way to every kind: a section it switched off is left out with
  # its flags (the writer never sees them, so nothing about them is written or spoken); a tile or table it switched off is left out
  # of the layout; its wording lines and version ride along for the writer and the card. A note is not a review kind: no template.
  def shaped(pack, user)
    return pack unless JarvisReviewSettings.kinds.include?(pack.kind)

    settings = JarvisReviewSettings.for(user.entity, pack.kind)
    return pack unless settings.template?

    pack.sections = pack.sections.reject { |title| settings.hidden?(:sections, title) }
    pack.flags = pack.flags.reject { |flag| settings.hidden?(:sections, flag[:section]) }
    pack.layout = shaped_layout(pack.layout, settings)
    pack.template = settings.summary.merge("wording" => settings.wording)
    pack
  end

  def shaped_layout(layout, settings)
    return layout unless layout

    layout.merge("tiles" => Array(layout["tiles"]).reject { |tile| settings.hidden?(:tiles, tile["label"]) },
                 "tables" => Array(layout["tables"]).reject { |table| settings.hidden?(:tables, table["title"]) })
  end

  # @return [String, nil] the record's name for the question and the progress card, or nil when the user cannot see it
  def subject(kind:, id:, user:)
    builder_for(kind)&.subject_for(user, id)
  end

  # An explicit lookup, not a name from the model: only the kinds in BUILT are ever constantized
  def builder_for(kind)
    case kind.to_s
    when "capital_call" then JarvisReviewPack::CapitalCall
    when "capital_distribution" then JarvisReviewPack::CapitalDistribution
    when "investor" then JarvisReviewPack::Investor
    when "fund_onboarding" then JarvisReviewPack::FundOnboarding
    when "fund" then JarvisReviewPack::Fund
    when "kpi_comparison" then JarvisReviewPack::KpiComparison
    when "note" then JarvisReviewPack::Note
    when "fund_portfolio" then JarvisReviewPack::FundPortfolio
    when "portfolio_company" then JarvisReviewPack::PortfolioCompany
    end
  end

  # How a fact reads on screen (the review card and page): money with its currency, dates in the locale, the rest as stored
  # date_format: :default on screen (the user's locale); the writer gets :long ("March 30, 2025"), which reads aloud and can't be misread
  # screen: true on the card, run page and PDF, where money reads "₹12.61 cr" like the layout (owner, Dec 19, 2026); the writer keeps the exact
  # "INR 126,141,200.00" form, which its brief and the verifier are built on
  def display(fact, date_format: :default, screen: false)
    value = fact[:value] || fact["value"]
    unit = fact[:unit] || fact["unit"]
    currency = fact[:currency] || fact["currency"]
    case unit
    when "currency" then screen ? JarvisReviewFormat.money(value, currency) : "#{currency} #{ActiveSupport::NumberHelper.number_to_delimited(format('%.2f', value.to_f))}"
    when "percent" then "#{ActiveSupport::NumberHelper.number_to_delimited(value)}%"
    when "days" then "#{value} #{value.to_i == 1 ? 'day' : 'days'}"
    when "date" then I18n.l(Date.iso8601(value.to_s), format: date_format)
    else ActiveSupport::NumberHelper.number_to_delimited(value)
    end
  rescue ArgumentError
    value.to_s
  end
end
