module AllocationReview
  # One record of exactly the size of the difference between the run's figure and the user's. A payment entered
  # twice, dated in the wrong year or entered after the run explains a difference better than a group of folios that
  # happens to add up to the same amount.
  #
  # Looks at the records and the typed or uploaded entries that the figure, and every figure behind it, is built from.
  class GapRecords
    MAX_FOUND = 5
    # With more records of this amount than this, the match is taken for chance: a round amount is common
    MAX_PLAIN = 3
    # Two records of the same folio and amount this close together look like one entered twice. Two quarterly calls
    # of the same amount are further apart.
    TWICE_WITHIN = 31

    # @param rules [Array<FundFormula>] the figure's own rule and those behind it
    # @param folio_id [Integer, nil] a commitment id, when the figure is one folio's
    def initialize(user, facts, rules:, folio_id: nil)
      @user = user
      @facts = facts
      @run = facts.run
      @rules = rules
      @folio_id = folio_id
    end

    # @param gap [BigDecimal] the run's figure less the user's, in cents
    # @return [Array<Hash>] with odd: what is unusual about the record, when something is; those first and alone
    def call(gap)
      return [] if gap.abs < @facts.subunit

      found = (records(gap.abs) + entries(gap.abs)).uniq { |row| row[:view_link] }
      # What the run did not count cannot have made its figure the higher one: next quarter's call is no reason
      found = found.reject { |row| row[:not_counted] } if gap.positive?
      found.each { |row| row.delete(:not_counted) }
      odd = found.select { |row| row[:odd] }
      return odd.first(MAX_FOUND) if odd.any?

      found.size <= MAX_PLAIN ? found : []
    end

    private

    # ── Payments, calls and investments the rules read ───────────────────────

    def records(cents)
      @rules.flat_map { |rule| RecordKinds.read_by(rule.formula).select(&:owner).map { |kind| [kind, rule] } }
            .uniq { |kind, rule| [kind.model, own_period_only?(rule), kind.amounts_in(rule.formula)] }
            .flat_map { |kind, rule| records_of(kind, rule, cents) }
    end

    def records_of(kind, rule, cents)
      rows = scope(kind)
      return [] unless rows

      # A rule that starts at its own period never read the earlier records
      rows = rows.where(kind.date => @run.start_date..) if own_period_only?(rule)
      # The columns are the table's own (Kind#amounts_in). Not their sum: one record is looked for
      kind.amounts_in(rule.formula).flat_map do |column|
        # Either sign: a reversal stored as a negative amount explains the gap as well (entries use ABS the same way)
        same = rows.where(column => (cents - 1)..(cents + 1)).or(rows.where(column => -(cents + 1)..-(cents - 1)))
                   .reorder(kind.date, :id).limit(GapMatcher::MANY).to_a
        same.map { |record| described_record(kind, record, same, cents) }
      end
    end

    def scope(kind)
      rows = Pundit.policy_scope(@user, kind.klass).unscope(:order).where(fund_id: @facts.fund.id)
      return rows unless @folio_id
      return rows.where(kind.folio => @folio_id) if kind.folio
      # An investor's payment belongs to a folio through what was called from it
      return rows.where(capital_remittance_id: CapitalRemittance.where(fund_id: @facts.fund.id, capital_commitment_id: @folio_id).select(:id)) if kind.owner == :capital_remittance_id

      # The fund's own investments belong to no folio
      nil
    end

    def described_record(kind, record, same, cents)
      day = record.public_send(kind.date)
      { what: kind.what, for: owner_name(record), date: @facts.date(day), amount: @facts.money(cents), entered_on: @facts.date(record.created_at), view_link: "/#{kind.path}/#{record.id}",
        not_counted: not_counted(record, day),
        odd: odd(record, day, same.select { |other| other.public_send(kind.owner) == record.public_send(kind.owner) }.map { |other| [other.id, other.public_send(kind.date)] }) }.compact
    end

    def owner_name(record)
      record.try(:folio_id).presence || record.try(:capital_remittance)&.folio_id.presence || record.try(:portfolio_company_name).presence
    end

    # ── Typed and uploaded entries ───────────────────────────────────────────

    # The run's own period only: an older entry that is out of line is found by OddInputs
    def entries(cents)
      rows = Pundit.policy_scope(@user, AccountEntry).unscope(:order).optimizer_hints(MoveSource::BY_NAME)
                   .where(fund_id: @facts.fund.id, name: @rules.map(&:name).uniq, reporting_date: @run.start_date..@run.end_date, cumulative: false)
                   .where(fund_formula_id: nil, allocation_run_id: nil).where("ABS(ABS(amount_cents) - ?) <= 1", cents)
      rows = rows.where(capital_commitment_id: @folio_id) if @folio_id
      same = rows.select(:id, :name, :folio_id, :capital_commitment_id, :parent_name, :reporting_date, :amount_cents, :created_at).limit(GapMatcher::MANY).to_a
      same.map do |entry|
        alike = same.select { |other| [other.name, other.capital_commitment_id, other.parent_name] == [entry.name, entry.capital_commitment_id, entry.parent_name] }
        { what: "Entry: #{entry.name}", for: entry.folio_id.presence || "whole fund", date: @facts.date(entry.reporting_date), amount: @facts.money(entry.amount_cents),
          entered_on: @facts.date(entry.created_at), view_link: "/account_entries/#{entry.id}",
          not_counted: not_counted(entry, entry.reporting_date), odd: odd(entry, entry.reporting_date, alike.map { |other| [other.id, other.reporting_date] }) }.compact
      end
    end

    # ── What is unusual about it ─────────────────────────────────────────────

    # @param alike [Array<Array(Integer, Date)>] the id and day of the records of the same owner and amount
    def odd(record, day, alike)
      return nil unless day

      missed = not_counted(record, day)
      return missed if missed

      twin = alike.find { |id, other| id != record.id && other && (other - day).abs <= TWICE_WITHIN }
      "Another of the same amount is dated #{@facts.date(twin.last)}: one may have been entered twice" if twin
    end

    # Why the run does not have this record; nil when it does
    def not_counted(record, day)
      return "Dated after the period ended, so this run does not count it" if day && day > @run.end_date

      "Entered after this run was made, so the run does not count it" if record.created_at > @run.created_at
    end

    def own_period_only?(rule) = rule.formula.to_s.include?(MoveInputs::OPENING)
  end
end
