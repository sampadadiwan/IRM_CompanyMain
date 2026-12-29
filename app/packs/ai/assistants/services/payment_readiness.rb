# frozen_string_literal: true

# What to look at before money leaves on one distribution (check_before_paying): for each investor's payment, whether the KYC is verified, the bank
# account is verified, bank details are there at all, whether they still owe on a call the fund has approved, and how long the payment has been open.
#
# Before the distribution has payments, the folios it would go to are checked instead, and each row says so. A bank account is only ever "on file" or
# "missing": its number is not read. It stops nothing and decides nothing.
class PaymentReadiness
  include FundMoneyReading

  CHECKS = %w[all kyc bank owes open].freeze
  NO_PAYMENT = "no payment yet"
  HIDDEN = "not visible to you"
  Item = Struct.new(:id, :commitment_id, :investor, :folio, :cents, :completed, :paid_on)

  def initialize(user:, capital_distribution_id:, check: nil)
    @user = user
    @distribution_id = capital_distribution_id
    @check = check.presence || "all"
  end

  # @return [Array<Hash>, Hash] a row for each payment with something to look at, or { error: } / { answer: } when there is nothing
  def call
    return { error: "That distribution was not found." } unless distribution

    rows = items.map { |item| row_of(item) }
    found = rows.select { |row| asked?(row) }
    return { answer: "Nothing found", checked: rows.size, distribution: distribution.title } if found.empty?

    # Not paid yet first: something can still be done about those. Then the ones with most against them
    cut(found.sort_by { |row| [row[:payment_state] == "paid" ? 1 : 0, -row[:points], row[:investor].to_s] })
  end

  private

  def distribution
    return @distribution if defined?(@distribution)

    @distribution = visible(::CapitalDistribution).select(:id, :title, :fund_id, :distribution_date).find_by(id: @distribution_id)
  end

  def funds = @funds ||= ::Fund.where(id: distribution.fund_id).pluck(:id, :name, :currency).to_h { |id, name, currency| [id, FundMoneyReading::FundInfo.new(id, name, currency)] }

  def items
    @items ||= payments.presence || planned
  end

  def payments
    visible(::CapitalDistributionPayment).where(capital_distribution_id: distribution.id).unscope(:order)
                                         .pluck(:id, :capital_commitment_id, :investor_name, :folio_id, :net_payable_cents, :completed, :payment_date).map { |values| Item.new(*values) }
  end

  # Those with a commitment in the fund: who the payments would be made for
  def planned
    visible(::CapitalCommitment).where(fund_id: distribution.fund_id).where("capital_commitments.committed_amount_cents > 0").unscope(:order)
                                .pluck(:id, :investor_name, :folio_id).map { |id, investor, folio| Item.new(nil, id, investor, folio, nil, nil, nil) }
  end

  def row_of(item)
    verified, bank_verified, bank_there = kycs[item.commitment_id]
    owed = owed_by_commitment[item.commitment_id].to_d
    open_since = item.paid_on || distribution.distribution_date
    days_open = (today - open_since).to_i if item.id && !item.completed && open_since && open_since < today
    points = []
    points << "KYC not verified" if kyc_open? && !verified
    points << "bank account not verified" if kyc_open? && !bank_verified
    points << "bank details missing" if kyc_open? && !bank_there
    points << "still owes on a call" if owed.positive?
    points << "payment open #{days_open} days" if days_open
    { investor: item.investor, folio_id: item.folio, distribution: distribution.title, payment_state: state_of(item), net_payable: item.cents && amount(item.cents, distribution.fund_id),
      kyc_verified: kyc_open? ? yes_no(verified) : HIDDEN, bank_verified: kyc_open? ? yes_no(bank_verified) : HIDDEN, bank_details: bank_words(bank_there),
      still_owes_on_calls: amount_or_nil(owed, distribution.fund_id), days_open:, points: points.size, to_look_at: points.join("; ").presence,
      view_link: item.id ? "/capital_distribution_payments/#{item.id}" : "/capital_commitments/#{item.commitment_id}" }
  end

  def state_of(item)
    return NO_PAYMENT unless item.id

    item.completed ? "paid" : "open"
  end

  def yes_no(value) = value ? "yes" : "no"

  def bank_words(there)
    return HIDDEN unless kyc_open?

    there ? "on file" : "missing"
  end

  def asked?(row)
    case @check
    when "kyc" then row[:kyc_verified] == "no"
    when "bank" then row[:bank_verified] == "no" || row[:bank_details] == "missing"
    when "owes" then row[:still_owes_on_calls]
    when "open" then row[:days_open]
    else row[:points].positive?
    end
  end

  # KYCs have their own switch: without it nothing is said of them, not even that one is missing
  def kyc_open?
    return @kyc_open if defined?(@kyc_open)

    @kyc_open = McpAreas.open?(@user, "kycs")
  end

  # commitment id => [verified, bank verified, bank details there]. The account number is compared in SQL and never loaded
  def kycs
    @kycs ||= if kyc_open?
                ::CapitalCommitment.where(id: items.map(&:commitment_id)).unscope(:order).joins(:investor_kyc).merge(visible(::InvestorKyc).unscope(:order))
                                   .pluck(:id, "investor_kycs.verified", "investor_kycs.bank_verified", Arel.sql("CASE WHEN COALESCE(investor_kycs.bank_account_number, '') = '' THEN 0 ELSE 1 END"))
                                   .to_h { |id, verified, bank, there| [id, [verified, bank, there.to_i == 1]] }
              else
                {}
              end
  end

  # commitment id => cents owed on this fund's approved calls, due yet or not
  def owed_by_commitment
    @owed_by_commitment ||= begin
      approved = visible(::CapitalCall).where(fund_id: distribution.fund_id, approved: true).unscope(:order).select(:id)
      owing(visible(::CapitalRemittance).where(capital_call_id: approved)).unscope(:order).group(:capital_commitment_id).sum(Arel.sql(::CapitalRemittance::OUTSTANDING_CENTS_SQL))
    end
  end
end
