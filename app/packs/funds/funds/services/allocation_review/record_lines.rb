module AllocationReview
  # The fee lines a remittance or a distribution payment was made from, as the record itself kept them: name, day,
  # amount and what each does to the total. The entry behind a line is found, so the trail ends at an entry.
  class RecordLines
    MAX_LINES = 4
    # A line smaller than this share of the whole is left out
    MATTERS = BigDecimal("0.05")
    # Taken off what is payable (CapitalDistributionFees), so a negative one adds to it
    DEDUCTIONS = %w[Expense Tax Reinvestment].freeze
    # Where each record keeps its lines, each a list of [name, day, cents, type]
    KEPT_UNDER = { "CapitalDistributionPayment" => %w[ae_audit], "CapitalRemittance" => %w[capital_fees_audit other_fees_audit investment_amount_audit] }.freeze

    # The fund's entries of one day, with folio and amount tested in the index itself (see MoveSource::BY_NAME)
    BY_DAY = "INDEX(account_entries idx_ae_report_fund_cumulative_date)".freeze

    # @param entries [ActiveRecord::Relation] the fund's entries, through the user's own access
    def initialize(facts, entries, kind, id)
      @facts = facts
      @entries = entries
      @kind = kind
      @id = id
    end

    # @param whole [BigDecimal] what the records add up to, to leave out the lines that do not matter
    # @return [Array<Hash>, nil] the lines that matter, the largest first
    def call(whole:)
      keys = KEPT_UNDER[@kind.model]
      return nil unless keys

      json, @commitment_id = @kind.klass.where(id: @id).pick(:json_fields, :capital_commitment_id)
      lines = json.to_h.slice(*keys).values.flat_map { |kept| Array(kept).flatten(1) }.select { |line| line.is_a?(Array) && line.size >= 3 }
      lines.select { |line| line[2].to_d.abs >= [whole.abs * MATTERS, @facts.subunit].max }.sort_by { |line| -line[2].to_d.abs }.first(MAX_LINES).map { |line| described(*line) }.presence
    end

    private

    def described(name, day, cents, type = nil)
      { line: name, type:, date: @facts.date(day), amount: @facts.money(cents), warning: warning(type, cents.to_d), entry: entry(day, cents.to_d) }.compact
    end

    def warning(type, cents)
      "This is a deduction, and it is negative: instead of being taken off, it is added to what is payable" if DEDUCTIONS.include?(type) && cents.negative?
    end

    # The same folio, day and amount, to the smallest unit
    def entry(day, cents)
      found = @entries.optimizer_hints(BY_DAY).where(capital_commitment_id: @commitment_id, reporting_date: day.to_date, cumulative: false).find_by("ABS(amount_cents - ?) < 1", cents)
      found && { name: found.name, view_link: "/account_entries/#{found.id}", entered_on: @facts.date(found.created_at),
                 entered_by: if found.allocation_run_id then "an allocation run"
                             else found.import_upload_id ? "an upload" : "a person, or an earlier run"
                             end }
    end
  end
end
