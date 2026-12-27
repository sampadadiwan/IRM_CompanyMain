# frozen_string_literal: true

# What folios are worth, and their stored multiple and yearly return. Read by InvestorPositions.
#
#   a closed-ended fund   the folio's own ledger entries the ratios use (Portfolio FMV, Cash In Hand, Net Current Assets) on the fund's last
#                         valuation date. Estimated carry is given apart: it is not taken off, as in the ratios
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

  # The folio's newest stored real ratios (all_ratios)
  # @return [Ratios, nil]
  def ratios(folio) = all_ratios[folio.id]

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

  def ledger_dates
    @ledger_dates ||= if ledger?
                        # By fund alone: these are the funds of folios the user can see, and the policy's joins would keep the index from
                        # answering. Only a date is read here; the amounts below come through the policy
                        ::AccountEntry.unscope(:order).where(fund_id: fund_ids - open_ended.to_a, cumulative: false, name: FMV, reporting_date: ..today)
                                      .where.not(capital_commitment_id: nil).group(:fund_id).maximum(:reporting_date).transform_values(&:to_date)
                      else
                        {}
                      end
  end

  # [folio id, entry name] => cents, on the fund's day only. Two entries of one name on one day: the later one, as the ratios take it
  def ledger
    @ledger ||= if ledger_dates.empty?
                  {}
                else
                  entries.where(account_entries: { capital_commitment_id: ids, name: [*VALUE_NAMES, CARRY], reporting_date: ledger_dates.values.uniq }).order("account_entries.id")
                         .pluck("account_entries.capital_commitment_id", "account_entries.fund_id", "account_entries.reporting_date", "account_entries.name", "account_entries.amount_cents")
                         .select { |_, fund_id, day, *| ledger_dates[fund_id] == day.to_date }.to_h { |id, _, _, name, cents| [[id, name], cents.to_d] }
                end
  end

  def by_ledger(folio)
    parts = VALUE_NAMES.filter_map { |name| ledger[[folio.id, name]] }
    Worth.new(parts.sum, ledger[[folio.id, CARRY]], ledger_dates[folio.fund_id], nil) if parts.any?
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
  def real_ratios
    Pundit.policy_scope!(@user, ::FundRatio).unscope(:order)
          .where(fund_ratios: { capital_commitment_id: ids, owner_type: "CapitalCommitment", name: [RETURN, MULTIPLE], scenario: "Default", computation_context_type: nil })
  end

  # Multiple and return of a folio are always of one date
  def all_ratios
    @all_ratios ||= begin
      newest = real_ratios.group("fund_ratios.capital_commitment_id").maximum("fund_ratios.end_date")
      # Two runs of one date can leave two rows: the later one is on the screen
      rows = real_ratios.where(fund_ratios: { end_date: newest.values.uniq }).order("fund_ratios.id")
                        .pluck("fund_ratios.capital_commitment_id", "fund_ratios.end_date", "fund_ratios.name", "fund_ratios.value")
      rows.select { |id, day, *| newest[id] == day }.group_by(&:first).to_h do |id, own|
        values = own.to_h { |_, _, name, value| [name, value] }
        [id, Ratios.new(values[MULTIPLE], values[RETURN], newest[id])]
      end
    end
  end
end
