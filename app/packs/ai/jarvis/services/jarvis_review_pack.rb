# frozen_string_literal: true

# The evidence a Jarvis review is written from (docs/modules/ai/jarvis/jarvis_reviews_design.md §2, §6). Pure Ruby, no model: for one
# record, read by id and as the signed-in user (McpToolBridge, so Pundit scopes and area gates are the ones every lookup has), the pack
# is a list of FACTS and a list of FLAGS.
#
#   fact   { id: "f3", label: "Investors who have not paid", value: 12, unit: "count", currency: nil, as_of: "2026-12-19" }
#          value is a raw number (or a string for text and ISO dates), never "₹56 Cr"; unit is count, days, percent, currency, date or text
#   flag   { id: "g2", severity: "high", section: "Payments", text: "…", fact_ids: ["f3", "f4"] }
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
  Pack = Struct.new(:kind, :id, :subject, :as_of, :sections, :facts, :flags, :audience, :about, :data_as_of, :used, keyword_init: true) do
    def fact(id) = facts.find { |fact| fact[:id] == id }
  end

  # Numbers and flags are collected here so a builder only says what it saw
  class Sheet
    # "info" is a plain statement of position (what we hold, a KPI figure), not an issue: written up and checked, never a chip
    SEVERITIES = %w[high medium low info].freeze

    attr_reader :facts, :flags

    def initialize(as_of)
      @as_of = as_of
      @facts = []
      @flags = []
    end

    # @return [String] the new fact's id
    def fact(label, value, unit: "count", currency: nil)
      id = "f#{@facts.size + 1}"
      @facts << { id: id, label: label.to_s, value: value, unit: unit, currency: currency, as_of: @as_of.iso8601 }
      id
    end

    # @return [String] the new flag's id
    def flag(severity, section, text, fact_ids)
      raise ArgumentError, "severity" unless SEVERITIES.include?(severity)

      id = "g#{@flags.size + 1}"
      @flags << { id: id, severity: severity, section: section, text: text, fact_ids: Array(fact_ids) }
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

    builder.new(user: user, id: id, on_step: on_step, **extra).build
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
  def display(fact, date_format: :default)
    value = fact[:value] || fact["value"]
    unit = fact[:unit] || fact["unit"]
    currency = fact[:currency] || fact["currency"]
    case unit
    when "currency" then "#{currency} #{ActiveSupport::NumberHelper.number_to_delimited(format('%.2f', value.to_f))}"
    when "percent" then "#{ActiveSupport::NumberHelper.number_to_delimited(value)}%"
    when "days" then "#{value} #{value.to_i == 1 ? 'day' : 'days'}"
    when "date" then I18n.l(Date.iso8601(value.to_s), format: date_format)
    else ActiveSupport::NumberHelper.number_to_delimited(value)
    end
  rescue ArgumentError
    value.to_s
  end
end
