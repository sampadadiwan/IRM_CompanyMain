# ① Create one account for a system account and set it (H22): an account of the kind's type, named as asked or by the
# market's label ("Bank" / "Cash"), placed under its Balance Sheet heading as when an account is added by hand.
# Used by the system account row's "Create account" and by Setup's "Create all" (one call per gap).
#   FundLedgerSystemAccountCreate.call(fund:, kind: "tds_payable") → Result(ok?, account, errors, reused)
# All or nothing per account: a name already taken (or any invalid input) creates nothing and returns the errors.
# reuse: true (Create all) — an account of the right type already named exactly the label (any case) is set as the
# system account instead of a second one being created; e.g. the fund already has "Drawdown receivable" (asset) →
# it becomes the Drawdown receivable system account, reused = true. An account of that name but another type is not
# reused, so the create fails with the name-taken error and the user picks one by hand.
class FundLedgerSystemAccountCreate
  Result = Struct.new(:ok?, :account, :errors, :reused)

  def self.call(fund:, kind:, name: nil, reuse: false)
    new(fund, kind, name, reuse).call
  end

  def initialize(fund, kind, name, reuse)
    @fund = fund
    @kind = kind.to_s
    @name = name.to_s.strip.presence || FundLedgerSystemAccount.label(@kind)
    @reuse = reuse
  end

  def call
    system_account = FundLedgerSystemAccount.find_or_initialize_by(fund_id: @fund.id, kind: @kind) { |r| r.entity_id = @fund.entity_id }
    # Create all: the fund's own account already carrying the standard name and the right type
    if @reuse && (existing = same_name_account)
      return Result.new(true, existing, [], true) if system_account.update(account: existing)

      return Result.new(false, existing, system_account.errors.full_messages, true)
    end
    account = FinancialStatementAccount.new(fund: @fund, entity_id: @fund.entity_id, name: @name,
                                            account_type: FundLedgerSystemAccount.required_type(@kind))
    saved = false
    ActiveRecord::Base.transaction do
      # The fund's statements exist before an account is placed on them
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      saved = account.save
      # Under its section of the Balance Sheet, as when an account is added by hand
      setup.place_account(account) if saved
      saved &&= system_account.update(account:)
      raise ActiveRecord::Rollback unless saved
    end
    Result.new(saved, account, saved ? [] : account.errors.full_messages + system_account.errors.full_messages, false)
  end

  private

  # The fund's account of the kind's type named exactly @name, ignoring case and outer spaces
  def same_name_account
    FinancialStatementAccount.where(fund_id: @fund.id, account_type: FundLedgerSystemAccount.required_type(@kind))
                             .find_by("LOWER(TRIM(name)) = ?", @name.downcase)
  end
end
