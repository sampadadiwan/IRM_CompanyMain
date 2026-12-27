# frozen_string_literal: true

# What folios are worth, and their stored multiple and yearly return. Read by InvestorPositions.
#
#   a closed-ended fund   the folio's own ledger entries the ratios use (Portfolio FMV, Cash In Hand, Net Current Assets) on the fund's last
#                         valuation date (ledger_dates), each read by FolioValueReading. Estimated carry is given apart: it is not taken off, as in the ratios
#   an open-ended fund    the units held times the last approved price of their class
#
# No entries, or no approved price: no worth. It is never guessed from the issue price or from what was paid in.
class InvestorPositionWorth
  VALUE_NAMES = ["Portfolio FMV", "Cash In Hand", "Net Current Assets"].freeze
  FMV = VALUE_NAMES.first
  CARRY = "Estimated Carry"
  RETURN = "XIRR"
  MULTIPLE = "TVPI"

  Worth = Struct.new(:cents, :carry, :on, :price)
  Ratios = Struct.new(:multiple, :yearly_return, :on)

  def initialize(user:, folios:)
    @user = user
    @folios = folios
  end

  # @return [Worth, nil]
  def worth(folio) = open_ended?(folio.fund_id) ? by_units(folio) : by_ledger(folio)

  # fund id => the day its folios are valued on
  def dates = ledger_dates.merge(prices.group_by { |(fund_id, _), _| fund_id }.transform_values { |list| list.map { |_, (day, _)| day }.max })

  def open_ended?(fund_id) = open_ended.include?(fund_id)

  # Why a folio with entries has no worth: "Portfolio FMV is stored more than once ..."
  # @return [String, nil]
  def problem(folio)
    return if open_ended?(folio.fund_id)

    VALUE_NAMES.filter_map { |name| (found = ledger[[folio.id, name]]&.problem) && "#{name} #{found}" }.first
  end

  # What is said about the day of a worth, when it is not simply the day of the newest return
  # @return [Symbol, nil] :no_return, :other_day (values and return are of two days), :older (values were also stored after it)
  def day_kind(fund_id)
    return if open_ended?(fund_id) || ledger_dates[fund_id].nil?
    return :no_return unless return_days[fund_id]
    return :other_day unless valued_on_return_day.include?(fund_id)

    :older if newest_values[fund_id] > ledger_dates[fund_id]
  end

  def newest_value_day(fund_id) = newest_values[fund_id]
  def return_day(fund_id) = return_days[fund_id]

  # The newest stored real ratios of these folios. Some funds keep them for the investor and not for each folio: one reading then covers several
  # folios, and is given only when all of them are here
  # @return [Array<Array(Array<Folio>, Ratios)>]
  def readings(list)
    own, rest = list.partition { |folio| all_ratios[folio.id] }
    together = rest.group_by { |folio| kyc_of[folio.id] }.filter_map { |kyc, folios| [folios, kyc_ratios[kyc]] if kyc_ratios[kyc] && kyc_folios[kyc] == folios.to_set(&:id) }
    own.map { |folio| [[folio], all_ratios[folio.id]] } + together
  end

  # Whether ratios are kept for this folio only together with other folios of its investor
  def kept_for_investor?(folio) = all_ratios[folio.id].nil? && kyc_ratios.key?(kyc_of[folio.id])

  private

  def ids = @ids ||= @folios.map(&:id)
  def fund_ids = @fund_ids ||= @folios.map(&:fund_id).uniq
  def today = Time.zone.today

  def open_ended
    @open_ended ||= McpAreas.open?(@user, "evergreen") ? ::EvergreenFundSetting.where(fund_id: fund_ids).pluck(:fund_id).to_set : Set.new
  end

  # ---- The ledger ------------------------------------------------------------------------------------------------------------------------

  # A firm without account entries has no ledger to read. Never a plain read: the table is the largest one, so always by fund, name and day
  def entries
    Pundit.policy_scope!(@user, ::AccountEntry).unscope(:order).where(account_entries: { fund_id: fund_ids - open_ended.to_a, cumulative: false })
  end

  def ledger? = McpAreas.open?(@user, "account_entries") && (fund_ids - open_ended.to_a).any?

  # fund id => the day its folios are valued on. The day of the newest stored return when values are stored for it, so that worth, multiple and gain are
  # of one date: a firm may also run its accounts to an odd day, for a distribution. Otherwise the newest day with values
  def ledger_dates = @ledger_dates ||= newest_values.to_h { |fund_id, newest| [fund_id, valued_on_return_day.include?(fund_id) ? return_days[fund_id] : newest] }

  # By fund alone: these are the funds of folios the user can see, and the policy's joins would keep the index from answering. Only dates are read
  # here; the amounts below come through the policy
  def value_days
    ::AccountEntry.unscope(:order).where(fund_id: fund_ids - open_ended.to_a, cumulative: false, name: FMV).where.not(capital_commitment_id: nil)
  end

  def newest_values
    @newest_values ||= ledger? ? value_days.where(reporting_date: ..today).group(:fund_id).maximum(:reporting_date).transform_values(&:to_date) : {}
  end

  # fund id => the newest day with a real stored return, of a folio or of an investor
  def return_days
    @return_days ||= ratio_rows.where(fund_ratios: { fund_id: newest_values.keys, owner_type: ::FundRatio::FOLIO_OWNER_TYPES, end_date: ..today }).group("fund_ratios.fund_id").maximum("fund_ratios.end_date")
                               .transform_values(&:to_date)
  end

  def valued_on_return_day
    @valued_on_return_day ||= if return_days.empty?
                                Set.new
                              else
                                value_days.where(reporting_date: return_days.values.uniq).distinct.pluck(:fund_id, :reporting_date).filter_map { |fund_id, day| fund_id if return_days[fund_id] == day.to_date }.to_set
                              end
  end

  # [folio id, entry name] => FolioValueReading::Reading, on the fund's day only
  def ledger
    @ledger ||= if ledger_dates.empty?
                  {}
                else
                  entries.where(account_entries: { capital_commitment_id: ids, name: [*VALUE_NAMES, CARRY], reporting_date: ledger_dates.values.uniq })
                         .pluck("account_entries.capital_commitment_id", "account_entries.name", "account_entries.fund_id", "account_entries.reporting_date", *FolioValueReading::COLUMNS)
                         .select { |_, _, fund_id, day, *| ledger_dates[fund_id] == day.to_date }.group_by { |row| row.first(2) }.transform_values { |rows| FolioValueReading.of(rows.map { |row| row.drop(4) }) }
                end
  end

  def by_ledger(folio)
    parts = VALUE_NAMES.filter_map { |name| ledger[[folio.id, name]] }
    # One part that is not known leaves the whole unknown
    Worth.new(parts.sum(&:cents), ledger[[folio.id, CARRY]]&.cents, ledger_dates[folio.fund_id], nil) if parts.any? && parts.none?(&:problem)
  end

  # ---- Units -----------------------------------------------------------------------------------------------------------------------------

  # [fund id, class] => [day, price in cents], the last approved one
  def prices
    @prices ||= if open_ended.empty?
                  {}
                else
                  Pundit.policy_scope!(@user, ::FundNav).unscope(:order).where(fund_navs: { fund_id: open_ended.to_a, status: "approved", nav_date: ..today }).order("fund_navs.nav_date")
                        .pluck("fund_navs.fund_id", "fund_navs.unit_type", "fund_navs.nav_date", "fund_navs.nav_per_unit_cents")
                        .select(&:last).to_h { |fund_id, unit_class, day, cents| [[fund_id, unit_class], [day.to_date, cents.to_d]] }
                end
  end

  def by_units(folio)
    day, price = prices[[folio.fund_id, folio.unit_class]]
    Worth.new(folio.units.to_d * price, nil, day, price) if price
  end

  # ---- Ratios ----------------------------------------------------------------------------------------------------------------------------

  # Only the real figures: scenario Default and no what-if behind the row. The `latest` mark is never read: publishing a what-if takes it off the
  # real rows, and the folio would seem to have no return (Banyan Fund I, Dec 27, 2026). The newest date comes from the real rows instead
  def ratio_rows
    Pundit.policy_scope!(@user, ::FundRatio).unscope(:order).where(fund_ratios: { name: [RETURN, MULTIPLE], scenario: "Default", computation_context_type: nil })
  end

  def all_ratios = @all_ratios ||= newest_ratios(ratio_rows.where(fund_ratios: { capital_commitment_id: ids, owner_type: "CapitalCommitment" }), "fund_ratios.capital_commitment_id")

  # Of the folios with no ratios of their own: [fund id, KYC id] => Ratios
  def kyc_ratios
    @kyc_ratios ||= begin
      kycs = kyc_of.except(*all_ratios.keys).values.uniq
      kycs.empty? ? {} : newest_ratios(ratio_rows.where(fund_ratios: { fund_id: kycs.map(&:first).uniq, owner_type: "InvestorKyc", owner_id: kycs.map(&:last).uniq }), "fund_ratios.fund_id", "fund_ratios.owner_id")
    end
  end

  # folio id => [fund id, KYC id]
  def kyc_of = @kyc_of ||= ::CapitalCommitment.unscope(:order).where(id: ids).where.not(investor_kyc_id: nil).pluck(:id, :fund_id, :investor_kyc_id).to_h { |id, *kyc| [id, kyc] }

  # [fund id, KYC id] => every folio its ratios cover (InvestorKycCalcs), also one that is not asked about
  def kyc_folios
    @kyc_folios ||= ::CapitalCommitment.unscope(:order).where(fund_id: kyc_ratios.keys.map(&:first).uniq, investor_kyc_id: kyc_ratios.keys.map(&:last).uniq)
                                       .pluck(:id, :fund_id, :investor_kyc_id).group_by { |_, *kyc| kyc }.transform_values { |rows| rows.to_set(&:first) }
  end

  # Multiple and return are always of one date
  # @param owner [Array<String>] the columns that say whose they are
  # @return [Hash] owner => Ratios; the key is an array only for several columns
  def newest_ratios(rows, *owner)
    newest = rows.group(*owner).maximum("fund_ratios.end_date")
    return {} if newest.empty?

    # Two runs of one date can leave two rows: the later one is on the screen
    found = rows.where(fund_ratios: { end_date: newest.values.uniq }).order("fund_ratios.id").pluck(*owner, "fund_ratios.end_date", "fund_ratios.name", "fund_ratios.value")
    found.group_by { |row| owner.one? ? row.first : row.first(owner.size) }.to_h do |key, own|
      values = own.select { |row| row[-3] == newest[key] }.to_h { |row| row.last(2) }
      [key, Ratios.new(values[MULTIPLE], values[RETURN], newest[key])]
    end
  end
end
