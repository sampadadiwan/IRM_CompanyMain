# frozen_string_literal: true

# What the views of fund_fees read the same way: the funds and folios the user may see, the period, which entries are the management fee and
# its tax, and their totals.
#
# account_entries is the largest table, so:
#   - every read names the fund and the dates, and all but one the entry names too, for at most MAX_FUNDS funds at once; amounts are added up in SQL
#   - which names a fund uses comes from one skip along the (fund, name, date) index, a row for each name and never for each entry
#   - running totals (cumulative) are never read, and the fund's own totals are kept apart from the folios' entries: the same amount is in both
# Only stored entries are read. Nothing is worked out again and nothing here touches the allocation engine.
class FundFeeData
  include FundMoneyReading
  include FundFeeNames

  # Every fund of a large firm is not read in one go
  MAX_FUNDS = 20
  # How far back the newest entry is looked for before the whole ledger of these names is
  RECENT_MONTHS = 15

  Folio = Struct.new(:id, :fund_id, :investor, :folio_id, :unit_class, :cents, :joined, :currency, :folio_cents)
  UnitClass = Struct.new(:fund_id, :name, :fee, :carry, :hurdle, :sponsor, :setup)

  attr_reader :user, :fund_id, :investor_name

  def initialize(user:, fund_id: nil, investor_name: nil, folio_id: nil)
    @user = user
    @fund_id = fund_id.presence
    @investor_name = investor_name.presence
    @folio = folio_id.presence
  end

  # The money and date words of FundMoneyReading, for the views
  public :funds, :check_funds, :visible, :amount, :amount_or_nil, :date, :today

  # ---- Folios and unit classes -----------------------------------------------------------------------------------------------------------

  # id => Folio, of every folio of the funds
  def all_folios
    @all_folios ||= visible(::CapitalCommitment).where(fund_id: funds.keys).unscope(:order).order(:investor_name, :id)
                                                .pluck(:id, :fund_id, :investor_name, :folio_id, :unit_type, :committed_amount_cents, :commitment_date, :folio_currency, :folio_committed_amount_cents)
                                                .to_h { |values| [values.first, Folio.new(*values)] }
  end

  # Only those of the investor or folio asked about
  def folios
    @folios ||= all_folios.select { |_, folio| (investor_name.nil? || folio.investor.to_s.downcase.include?(investor_name.downcase)) && (@folio.nil? || folio.folio_id.to_s.casecmp?(@folio)) }
  end

  # Fund ids by name: for one investor, only the funds they are in
  def asked_funds = (narrowed? ? folios.values.map(&:fund_id).uniq : funds.keys).sort_by { |id| funds[id].name }

  def narrowed? = investor_name.present? || @folio.present?

  # [fund id, class name] => UnitClass
  def unit_classes
    @unit_classes ||= visible(::FundUnitSetting).where(fund_id: funds.keys).unscope(:order).order(:fund_id, :name)
                                                .pluck(:fund_id, :name, :management_fee, :carry, :json_fields, :gp_units, :setup_fee).to_h do |fund_id, name, fee, carry, own_fields, sponsor, setup|
      # The hurdle is one of the class's own fields, kept as a fraction (CapitalCommitmentShared#compute_hurdle); no other key is read
      hurdle = own_fields.is_a?(Hash) ? own_fields["hurdle_rate"].presence : nil
      [[fund_id, name], UnitClass.new(fund_id, name, fee.to_d, carry.to_d, hurdle && (hurdle.to_d * 100), sponsor, setup.to_d)]
    end
  end

  def unit_class(folio) = unit_classes[[folio.fund_id, folio.unit_class]]

  # What was committed on a day: today's commitment without what was added after it
  def commitment_on(folio, day) = folio.cents.to_d - changes.fetch(folio.id, []).select { |on, _| on > day }.sum { |_, cents| cents.to_d }

  def changes
    @changes ||= visible(::CommitmentAdjustment).where(fund_id: funds.keys, adjustment_type: ::CommitmentAdjustmentShared::ADJUST_COMMITMENT_TYPES).where.not(as_of: nil).unscope(:order)
                                                .pluck(:capital_commitment_id, :as_of, :amount_cents).group_by(&:first).transform_values { |list| list.map { |_, on, cents| [on, cents] } }
  end

  # fund id => the text of the rule that charges the management fee; only its words are read, it is never run
  def fee_rules
    @fee_rules ||= visible(::FundFormula).where(fund_id: funds.keys, enabled: true).unscope(:order).order(:sequence).pluck(:fund_id, :name, :formula)
                                         .select { |_, name, _| fee?(name) }.group_by(&:first).filter_map { |fund, rules| rule_of(fund, rules)&.then { |rule| [fund, rule.last.to_s] } }.to_h
  end

  # The rule that writes the entries counted as the fee; before there are any, the one with a plain name
  def rule_of(fund, rules)
    return if choice.of(fund).unknown.any?

    rules.find { |_, name, _| choice.counted?(fund, name) } || rules.find { |_, name, _| choice.plain?(fund, name) } || (rules.first if rules.one?)
  end
  private :rule_of

  # ---- Names -----------------------------------------------------------------------------------------------------------------------------

  # fund id => [entry name], of the funds asked about. One skip along the (fund, name, date) index: a row for each name and never for each entry.
  # Deleted entries are not left out here, as testing for them would read every entry; a name with nothing else under it adds nothing to a sum
  def names
    @names ||= begin
      raise FundMoneyReading::Refused, "You can see #{asked_funds.size} funds, too many to read together: name one fund." if asked_funds.size > MAX_FUNDS

      ::AccountEntry.unscoped.where(fund_id: asked_funds, reporting_date: ..today).group(:fund_id, :name).maximum(:reporting_date).keys
                    .each_with_object({}) { |(fund, name), found| (found[fund] ||= []) << name.to_s }
    end
  end

  def all_names = names.values.flatten.uniq

  # Which names are the management fee and its tax
  def choice = @choice ||= FundFeeChoice.new(self)
  def unknown_fee?(fund) = choice.of(fund).unknown.any?

  # The names counted, over the funds asked about: each fund's entries are kept to its own names in fee_rows
  def charge_names = @charge_names ||= asked_funds.flat_map { |fund| choice.of(fund).then { |own| own.fees + own.taxes } }.uniq

  # What was charged for the management fee and its tax
  # @param entries [ActiveRecord::Relation, nil] of the names counted; those of the folios asked about when none are given
  # @return [Array<Array>] fund id, name, one value for each of `by`, cents
  def fee_rows(dates, *by, entries: nil)
    return [] if charge_names.empty?

    grouped(entries || folio_entries(charge_names, dates), *by).select { |row| choice.counted?(row[0], row[1]) }
  end

  # What is stored under some names on the last day of each in the dates, never added up over days
  # @param by_fund [Hash{Integer => Array<String>}]
  # @return [Array<Array>] fund id, name, the last day, cents on it, how many days it is stored on
  def last_figures(by_fund, dates, entries: method(:folio_entries))
    wanted = by_fund.compact_blank
    return [] if wanted.empty?

    recent = [dates.begin, dates.end.months_ago(RECENT_MONTHS)].compact.max..dates.end
    grouped(entries.call(wanted.values.flatten.uniq, recent).where(fund_id: wanted.keys), :reporting_date).group_by { |row| row.first(2) }
                                                                                                          .select { |(fund, name), _| wanted[fund].any? { |known| known.casecmp?(name) } }
                                                                                                          .map { |(fund, name), rows| rows.max_by { |row| row[2] }.then { |last| [fund, name, last[2].to_date, last[3], rows.size] } }
  end

  # Names with these words in them that are charges, for a fee other than the management fee
  def names_like(words) = all_names.select { |name| name.downcase.include?(words.downcase.strip) && !name.match?(NOT_A_CHARGE) && !name.match?(CARRY_BALANCE) }

  # The last day a management fee was charged to in a fund, or nil; and whether tax was ever charged on it
  def last_charged(fund) = (@last_charged ||= last_days(asked_funds.index_with { |id| choice.of(id).fees }))[fund]
  def taxed?(fund) = tax_inside?(fund) || (@last_taxed ||= last_days(asked_funds.index_with { |id| choice.of(id).taxes })).key?(fund)
  def tax_inside?(fund) = choice.of(fund).fees.any? { |name| fee_with_tax?(name) } && last_charged(fund).present?

  # fund id => the last day an entry of its names is dated, up to a day. The recent ones first: most funds have one, and the rest are few
  # @param by_fund [Hash{Integer => Array<String>}] so that one fund's name is never read in another
  # @param entries [Method] which entries, given the names and dates
  def last_days(by_fund, upto = today, entries: method(:of_folios))
    by_fund.compact_blank.group_by(&:last).each_with_object({}) do |(own, pairs), found|
      ids = pairs.map(&:first)
      recent = entries.call(own, upto.months_ago(RECENT_MONTHS)..upto).where(fund_id: ids).group(:fund_id).maximum(:reporting_date)
      left = ids - recent.keys
      found.merge!(recent, left.empty? ? {} : entries.call(own, ..upto).where(fund_id: left).group(:fund_id).maximum(:reporting_date))
    end
  end

  # ---- Totals ----------------------------------------------------------------------------------------------------------------------------

  # The folios' own entries of these names, not running totals
  def folio_entries(entry_names, dates)
    entries = of_folios(entry_names, dates)
    narrowed? ? entries.where(capital_commitment_id: folios.keys) : entries
  end

  # Of every folio, whoever is asked about
  def of_folios(entry_names, dates) = period_entries(entry_names, dates).where.not(capital_commitment_id: nil)

  # The fund's own entries, running totals too: a run marks the total it writes for the fund so
  def of_fund(entry_names, dates) = live_entries(entry_names, dates).where(capital_commitment_id: nil)

  # @return [Array<Array>] fund id, name, one value for each of `by`, cents
  def grouped(entries, *by)
    rows = entries.group(:fund_id, :name, *by, :rule_for).sum(:amount_cents).map { |key, cents| [*key, cents.to_d] }
    # A figure kept once for accounting and once more for reporting is one charge: the reporting copy counts only where there is no other
    accounting = rows.reject { |row| row[-2] == "reporting" }.to_set { |row| row.first(2) }
    rows.reject { |row| row[-2] == "reporting" && accounting.include?(row.first(2)) }.map { |row| row.values_at(0..-3, -1) }
  end

  # Not running totals, and without what a run over part of a period left on its last day: the whole period's own run made it again on its own last day.
  # Its entries of other days stay, and so do its shares of a bill, which have the bill's day: a run deletes what is there before it writes the
  # same, so those are the only ones
  def period_entries(entry_names, dates)
    runs.parts.reduce(live_entries(entry_names, dates).not_cumulative) do |kept, (fund, parts)|
      # (an old entry may not name its run, and generated is empty on some uploaded rows: those are people's and stay)
      kept.where("NOT (account_entries.fund_id = ? AND account_entries.reporting_date IN (?) AND COALESCE(account_entries.parent_type, '') <> 'AccountEntry' AND " \
                 "(COALESCE(account_entries.allocation_run_id, 0) IN (?) OR (account_entries.allocation_run_id IS NULL AND COALESCE(account_entries.generated, 0) = 1 " \
                 "AND account_entries.reporting_date IN (?))))", fund, parts.map(&:to).uniq, parts.map(&:id), runs.part_days[fund])
    end
  end

  def live_entries(entry_names, dates) = ::AccountEntry.unscope(:order).where(fund_id: asked_funds, name: entry_names, reporting_date: dates, deleted_at: nil)

  # ---- Runs ------------------------------------------------------------------------------------------------------------------------------

  def runs = @runs ||= FundFeeRuns.new(::AllocationRun.where(fund_id: funds.keys))

  # What is said about a fund's runs in these dates: one that did not finish, and shorter ones left out
  def run_note(fund, dates)
    stopped = runs.unfinished(fund, dates).map(&:to).uniq
    parts = runs.parts.fetch(fund, []).map(&:to).uniq.select { |day| dates.cover?(day) }
    [("The newest run to #{days_said(stopped)} has not finished, or stopped on an error: some entries may be missing or old" if stopped.any?),
     ("A run over part of a period, to #{days_said(parts)}, is left out: the whole period's run has it" if parts.any?)].compact
  end

  private

  def days_said(days) = days.sort.last(3).map { |day| date(day) }.join(", ")
end
