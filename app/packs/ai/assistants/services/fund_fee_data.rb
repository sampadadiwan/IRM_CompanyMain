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
                                         .select { |_, name, _| fee?(name) }.group_by(&:first).transform_values { |rules| rules.first.last.to_s }
  end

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
  def charge_names = @charge_names ||= all_names.select { |name| fee?(name) || tax?(name) }

  # Names with these words in them that are charges, for a fee other than the management fee
  def names_like(words) = all_names.select { |name| name.downcase.include?(words.downcase.strip) && !name.match?(NOT_A_CHARGE) && !name.match?(CARRY_BALANCE) }

  # The last day a management fee was charged to in a fund, or nil; and whether tax was ever charged on it
  def last_charged(fund) = (@last_charged ||= last_days(charge_names.select { |name| fee?(name) }))[fund]
  def taxed?(fund) = (@last_taxed ||= last_days(charge_names.select { |name| tax?(name) || fee_with_tax?(name) })).key?(fund)

  def tax_inside?(fund) = (@last_with_tax ||= last_days(charge_names.select { |name| fee_with_tax?(name) })).key?(fund)

  # fund id => the last day an entry of these names is dated, up to a day. The recent ones first: most funds have one, and the rest are few
  # @param entries [Method] which entries, given the names and dates
  def last_days(entry_names, upto = today, entries: method(:of_folios))
    return {} if entry_names.empty?

    recent = entries.call(entry_names, upto.months_ago(RECENT_MONTHS)..upto).group(:fund_id).maximum(:reporting_date)
    left = asked_funds - recent.keys
    left.empty? ? recent : recent.merge(entries.call(entry_names, ..upto).where(fund_id: left).group(:fund_id).maximum(:reporting_date))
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

  # @param by [Symbol] :capital_commitment_id or :reporting_date
  # @return [Array<Array(Integer, String, Object, BigDecimal)>] fund id, name, key, cents
  def sums(entry_names, dates, by)
    return [] if entry_names.empty?

    grouped(folio_entries(entry_names, dates), by)
  end

  def grouped(entries, *by)
    rows = entries.group(:fund_id, :name, *by, :rule_for).sum(:amount_cents).map { |key, cents| [*key, cents.to_d] }
    # A figure kept once for accounting and once more for reporting is one charge: the reporting copy counts only where there is no other
    accounting = rows.reject { |row| row[-2] == "reporting" }.to_set { |row| row.first(2) }
    rows.reject { |row| row[-2] == "reporting" && accounting.include?(row.first(2)) }.map { |row| row.values_at(0..-3, -1) }
  end

  # Not running totals, and without what a run over part of a period left: it is in the whole period's own run too
  def period_entries(entry_names, dates)
    runs.parts.reduce(live_entries(entry_names, dates).not_cumulative) do |kept, (fund, parts)|
      # (an old entry may not name its run, and generated is empty on some uploaded rows: those are people's and stay)
      kept.where("NOT (account_entries.fund_id = ? AND (COALESCE(account_entries.allocation_run_id, 0) IN (?) OR (account_entries.allocation_run_id IS NULL " \
                 "AND COALESCE(account_entries.generated, 0) = 1 AND account_entries.reporting_date IN (?))))", fund, parts.map(&:id), runs.part_days[fund])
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
