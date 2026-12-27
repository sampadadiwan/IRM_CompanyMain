# ⑦ ⑧ The fund's statement accounts that loan journals post to. Four are the loans' own: an account of that name and type is
# used when the fund has one, otherwise it is made and placed on the statements the first time it is needed. Their ids are
# kept in the loan settings, so they can be renamed. The rest are the ledger's system accounts, set up by the fund.
# FundLedgerSystemAccount gets no new kinds: every fund's ledger set-up would ask for them, also those without loans.
# Worked examples H66, H67 — openspec/changes/debt-fund-management/business-rules.md#6-period-close-and-the-books--phase-5
class LoanLedgerAccounts
  # key => [name, account type, column of loan_settings]
  OWN = {
    receivable: ["Interest receivable", "asset", :interest_receivable_account_id],
    income: ["Interest income", "income", :interest_income_account_id],
    tax: ["TDS receivable", "asset", :tax_receivable_account_id],
    on_account: ["Loan money on account", "liability", :on_account_account_id]
  }.freeze
  # key => kind of FundLedgerSystemAccount
  SYSTEM = { bank: "bank", realised: "realised_gain", unrealised: "unrealised_gain" }.freeze

  def initialize(fund)
    @fund = fund
  end

  # Accounts these lines need that only the fund can choose, by name
  def missing(keys)
    keys.filter_map { |key| SYSTEM[key] }.reject { |kind| system[kind] }.map { |kind| FundLedgerSystemAccount.label(kind) }
  end

  # For a page: what the account is called, before it exists
  def name(key)
    return names[system[SYSTEM[key]]] || FundLedgerSystemAccount.label(SYSTEM[key]) if SYSTEM.key?(key)

    names[setting[OWN.fetch(key).last]] || OWN.fetch(key).first
  end

  # @return [Integer] the account's id; makes one of the loans' own when the fund has none
  def id_for(key)
    return system.fetch(SYSTEM[key]) if SYSTEM.key?(key)

    name, type, column = OWN.fetch(key)
    return setting[column] if names.key?(setting[column])

    account = find(name, type) || create(name, type)
    setting.update!(column => account.id)
    @names = nil
    account.id
  end

  private

  def setting = @setting ||= LoanSetting.for(@fund)

  def system = @system ||= FundLedgerSystemAccount.where(fund_id: @fund.id).pluck(:kind, :financial_statement_account_id).to_h

  def names = @names ||= FinancialStatementAccount.where(fund_id: @fund.id).pluck(:id, :name).to_h

  def find(name, type)
    FinancialStatementAccount.where(fund_id: @fund.id, account_type: type).find_by("LOWER(TRIM(name)) = ?", name.downcase)
  end

  def create(name, type)
    setup = FinancialStatementSetup.new(@fund)
    setup.ensure!
    # The name is unique in the fund; an account of another type may already have it
    name = "#{name} (loans)" if FinancialStatementAccount.exists?(fund_id: @fund.id, name:)
    find(name, type) || FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name:, account_type: type).tap { |account| setup.place_account(account) }
  end
end
