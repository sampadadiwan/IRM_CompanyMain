# frozen_string_literal: true

# The folios behind investor_positions, and the money in and out of each. Read by InvestorPositions and InvestorChanges.
#
# Every figure is a stored one or a sum of stored ones, kept in cents of the fund's own currency. Three things are kept apart because one number for
# them has misled people:
#   called / called_not_approved    an unapproved call is nobody's debt yet, though CapHive's own Called and Uncalled count it
#   back / not_paid                 a distribution counts as money back only once its payment is marked paid
#   paid / earlier_owner            a transfer copies the seller's payments onto the buyer's folio: the buyer never paid them
#
# The reads are grouped by folio, so their number is the same for ten investors and for a thousand.
class InvestorPositionFolios
  include FundMoneyReading

  Folio = Struct.new(:id, :fund_id, :investor_id, :investor, :category, :folio_id, :unit_class, :folio_currency, :committed, :original, :folio_committed, :percent, :units,
                     :committed_on)
  MoneyIn = Struct.new(:called, :not_approved, :paid, :unverified, :overdue, :not_due, :paid_since, :folio_called, :folio_not_approved, :calls)
  # One distribution payment that is not marked paid
  Unpaid = Struct.new(:folio, :net, :gross, :date, :approved)
  Call = Struct.new(:id, :fund_id, :name, :approved, :called_on, :due)
  FOLIO_COLUMNS = %w[capital_commitments.id capital_commitments.fund_id capital_commitments.investor_id investors.investor_name investors.category capital_commitments.folio_id
                     capital_commitments.unit_type capital_commitments.folio_currency capital_commitments.committed_amount_cents capital_commitments.orig_committed_amount_cents
                     capital_commitments.folio_committed_amount_cents capital_commitments.percentage capital_commitments.total_fund_units_quantity
                     capital_commitments.commitment_date].freeze
  OUTSTANDING = "(#{::CapitalRemittance::OUTSTANDING_CENTS_SQL})".freeze
  OWN_CATEGORY = "GP"
  # The calls missed are named for this many folios at most
  MAX_MISSED = 50

  # @param user [User] fund staff; every row comes through their own access rules
  # @param fund_id [Integer, nil] one fund; nil for every fund they may see
  def initialize(user:, fund_id: nil)
    @user = user
    @fund_id = fund_id
  end

  # The funds asked about. A snapshot is a copy kept for reports: its folios would count twice
  def funds
    @funds ||= begin
      seen = visible(::Fund).where(snapshot: false)
      seen = seen.where(id: @fund_id) if @fund_id
      seen.unscope(:order).order(:name).pluck(:id, :name, :currency).to_h { |id, name, currency| [id, FundInfo.new(id, name, currency)] }
    end
  end

  public :check_funds

  def all
    @all ||= visible(::CapitalCommitment).unscope(:order).where(fund_id: funds.keys).joins(:investor).order(:id).pluck(*FOLIO_COLUMNS.map { |name| Arel.sql(name) })
                                         .map { |values| Folio.new(*values) }
  end

  # What a user who sees only some of the firm's funds must be told with every share and total
  def covers
    return @covers if defined?(@covers)

    @covers = funds_covered
  end

  def funds_covered
    return "#{funds.values.first.name} only, as asked" if @fund_id

    firms = [@user.entity_id, *(@user.entity.child_ids if @user.entity.is_group_company?)]
    return if ::Fund.where(entity_id: firms, snapshot: false).count <= funds.size

    "Only the funds you can see (#{funds.values.map(&:name).join('; ')}), not the whole firm"
  end
  private :funds_covered

  # The manager's own money: its investor's category, or one of the fund's GP unit classes
  def own?(folio) = folio.category == OWN_CATEGORY || gp_classes.include?([folio.fund_id, folio.unit_class])

  # A folio kept in another currency than its fund's
  def foreign?(folio) = folio.folio_currency.present? && folio.folio_currency != funds[folio.fund_id].currency

  # ---- Money in --------------------------------------------------------------------------------------------------------------------------

  # @param since [Hash{Integer=>Date}] fund id => a day; what was paid after it is also counted apart
  # @return [Hash{Integer=>MoneyIn}] folio id => its sums
  def money_in(ids, since: {})
    approved = "capital_calls.approved"
    late = "capital_calls.due_date < #{quoted(today)}"
    call = "capital_remittances.call_amount_cents"
    folio_call = "capital_remittances.folio_call_amount_cents"
    collected = "capital_remittances.collected_amount_cents"
    verified = "capital_remittances.verified"
    owes = "#{OUTSTANDING} > #{::CapitalRemittance::LATE_ALLOWANCE_CENTS}"
    sums = [
      sum_when(approved, call), sum_when("NOT #{approved}", call), sum_when(verified, collected), sum_when("NOT #{verified}", collected),
      sum_when("#{approved} AND #{late} AND #{owes}", OUTSTANDING), sum_when("#{approved} AND NOT (#{late}) AND #{owes}", OUTSTANDING),
      # By the call's own remittance date, as the stored multiple counts paid in
      sum_when("#{verified} AND capital_remittances.remittance_date > #{day_of_fund('capital_remittances', since)}", collected),
      sum_when(approved, folio_call), sum_when("NOT #{approved}", folio_call), Arel.sql("COUNT(DISTINCT capital_remittances.capital_call_id)")
    ]
    remittances(ids).group("capital_remittances.capital_commitment_id").pluck(Arel.sql("capital_remittances.capital_commitment_id"), *sums)
                    .to_h { |id, *values| [id, MoneyIn.new(*values.map(&:to_d))] }
  end

  # What is owed, or would be once a call is approved, call by call
  # @return [Hash{Integer=>Array}] folio id => [[call name, approved, due date, still owed, called], ...]
  def open_calls(ids)
    remittances(ids).where("NOT capital_calls.approved OR #{OUTSTANDING} > ?", ::CapitalRemittance::LATE_ALLOWANCE_CENTS).order("capital_calls.due_date", "capital_calls.id")
                    .pluck(Arel.sql("capital_remittances.capital_commitment_id"), "capital_calls.name", "capital_calls.approved", "capital_calls.due_date", Arel.sql(OUTSTANDING),
                           "capital_remittances.call_amount_cents").group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
  end

  # What a seller had paid, copied onto the buyer's folio by a transfer
  # @return [Hash{Integer=>BigDecimal}] folio id => cents
  def earlier_owner(ids)
    moved = ::TransferredUnits.for_remittances(::CapitalRemittance.unscope(:order).where(capital_commitment_id: ids, verified: true))
    return {} if moved.copies.empty?

    ::CapitalRemittance.unscope(:order).where(id: moved.copies.keys).pluck(:id, :capital_commitment_id, :collected_amount_cents)
                       .each_with_object(Hash.new(0)) { |(id, folio, cents), sums| sums[folio] += cents.to_d - moved.paid_since(id).to_d }
  end

  # Holdings sold out of these folios
  # @return [Hash{Integer=>Array}] folio id => [[percent, day], ...]
  def sold(ids)
    ::FundUnitTransfer.unscope(:order).where(from_commitment_id: ids, status: "completed").order(:transfer_date, :id).pluck(:from_commitment_id, :transfer_ratio, :transfer_date)
                      .group_by(&:first).transform_values { |rows| rows.map { |row| row.drop(1) } }
  end

  # ---- Money out -------------------------------------------------------------------------------------------------------------------------

  # @return [Hash{Integer=>Array}] folio id => [paid out, of which after the day given]
  def money_back(ids, since: {})
    net = "capital_distribution_payments.net_payable_cents"
    after = "capital_distribution_payments.payment_date > #{day_of_fund('capital_distribution_payments', since)}"
    visible(::CapitalDistributionPayment).unscope(:order).where(capital_commitment_id: ids, completed: true).group(:capital_commitment_id)
                                         .pluck(:capital_commitment_id, Arel.sql("SUM(#{net})"), sum_when(after, net)).to_h { |id, *cents| [id, cents.map(&:to_d)] }
  end

  # @return [Hash{Integer=>Array<Unpaid>}] folio id => the payments not marked paid
  def not_paid(ids)
    visible(::CapitalDistributionPayment).unscope(:order).where(capital_commitment_id: ids, completed: [false, nil]).joins(:capital_distribution)
                                         .pluck(:capital_commitment_id, :net_payable_cents, :gross_payable_cents, :payment_date, "capital_distributions.approved")
                                         .map { |values| Unpaid.new(*values) }.group_by(&:folio)
  end

  # ---- Calls -----------------------------------------------------------------------------------------------------------------------------

  # The calls meant for everybody in the fund: a dealing date's settlement is for the investors named in it
  def calls
    @calls ||= visible(::CapitalCall).unscope(:order).where(fund_id: funds.keys).order(:call_date, :id).pluck(:id, :fund_id, :name, :approved, :call_date, :due_date)
                                     .map { |values| Call.new(*values) }.reject { |call| settlement_call_ids.include?(call.id) }
  end

  # @param counts [Hash{Integer=>MoneyIn}] what money_in gave
  # @return [Hash{Integer=>Array<String>}] folio id => the names of the calls it has no part in
  def missed_calls(folios, counts)
    by_fund = calls.group_by(&:fund_id)
    short = folios.select { |folio| (counts[folio.id]&.calls || 0) < by_fund.fetch(folio.fund_id, []).size }
    return {} if short.empty? || short.size > MAX_MISSED

    has = ::CapitalRemittance.unscope(:order).where(capital_commitment_id: short.map(&:id)).pluck(:capital_commitment_id, :capital_call_id).to_set
    short.to_h { |folio| [folio.id, by_fund[folio.fund_id].reject { |call| has.include?([folio.id, call.id]) }.map(&:name)] }.reject { |_, names| names.empty? }
  end

  private

  def remittances(ids) = visible(::CapitalRemittance).unscope(:order).where(capital_commitment_id: ids).joins(:capital_call)
  def gp_classes = @gp_classes ||= ::FundUnitSetting.where(fund_id: funds.keys, gp_units: true).pluck(:fund_id, :name).to_set
  def quoted(value) = ::CapitalRemittance.connection.quote(value)
  def sum_when(condition, amount) = Arel.sql("SUM(CASE WHEN #{condition} THEN #{amount} ELSE 0 END)")

  # Each fund's own day; no day: nothing is later than NULL
  def day_of_fund(table, days)
    return "NULL" if days.empty?

    "(CASE #{table}.fund_id #{days.map { |fund_id, day| "WHEN #{fund_id.to_i} THEN #{quoted(day)}" }.join(' ')} END)"
  end
end
