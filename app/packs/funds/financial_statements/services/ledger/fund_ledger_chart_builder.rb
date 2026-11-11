# ② Builds a fund's chart of accounts (its statement accounts) quickly, from a starter template or a sister fund
# (design card ②, D14). Never changes or deletes what the fund already has:
#   - an account whose name the fund already has is skipped (names compared normalised: case and spaces, E30, E34)
#   - a system account that is already set is kept (E32); one not set goes to the template / source account
#   - settles-against and tax type are set only on the accounts this call creates
# New accounts are placed under their section of the Balance Sheet / P&L (FinancialStatementSetup#place_account).
# One transaction: a failure creates nothing. Returns { created:, skipped:, system_accounts_set: }.
# Worked examples H20, H21, E30–E34, X15, X16 — openspec/changes/fund-ledger-derived/business-rules.md#4-chart-builder--phase-4
class FundLedgerChartBuilder
  TEMPLATES_DIR = Rails.root.join("config/fund_ledger/templates")

  # E33: only these keys (never a path from the request)
  def self.templates
    @templates ||= Dir[TEMPLATES_DIR.join("*.yml")].to_h do |path|
      [File.basename(path, ".yml"), YAML.safe_load_file(path).deep_symbolize_keys.freeze]
    end.freeze
  end

  def self.apply_template(fund:, key:)
    template = templates[key.to_s]
    # E33: an unknown template key is refused
    raise ArgumentError, "Unknown template #{key}" unless template

    new(fund).build(template[:accounts].map { |a| a.transform_keys(&:to_s) })
  end

  # H21 / X15 / X16: the caller has already checked the source is the same entity and the user can update it
  def self.copy_from(source:, target:)
    raise ArgumentError, "A fund can't copy its own chart" if source.id == target.id

    accounts = FinancialStatementAccount.where(fund_id: source.id).order(:account_type, :name).to_a
    by_id = accounts.index_by(&:id)
    # account id => kind ("bank"…) of the source fund's system accounts
    kinds = FundLedgerSystemAccount.where(fund_id: source.id).pluck(:financial_statement_account_id, :kind).to_h
    settings = FundLedgerAccountSetting.where(fund_id: source.id).index_by(&:financial_statement_account_id)
    specs = accounts.map do |account|
      setting = settings[account.id]
      { "name" => account.name, "type" => account.account_type, "behaviour" => account.behaviour, "flip_sign" => account.flip_sign,
        "system_account" => kinds[account.id], "settles_against" => by_id[setting&.settles_against_account_id]&.name, "tax_type" => setting&.tax_type }
    end
    new(target).build(specs)
  end

  def self.normalise(name)
    name.to_s.strip.squeeze(" ").downcase
  end

  def initialize(fund)
    @fund = fund
  end

  def build(specs)
    result = { created: 0, skipped: 0, system_accounts_set: 0 }
    ActiveRecord::Base.transaction do
      setup = FinancialStatementSetup.new(@fund)
      setup.ensure!
      existing = FinancialStatementAccount.where(fund_id: @fund.id).to_a.index_by { |a| self.class.normalise(a.name) }
      created = {}
      specs.each do |spec|
        key = self.class.normalise(spec["name"])
        if existing[key]
          # E30 / E34: the fund already has it — untouched
          result[:skipped] += 1
          next
        end

        account = FinancialStatementAccount.create!(fund: @fund, entity_id: @fund.entity_id, name: spec["name"], account_type: spec["type"],
                                                    behaviour: spec["behaviour"].presence, flip_sign: spec["flip_sign"] || false)
        setup.place_account(account)
        existing[key] = created[key] = account
        result[:created] += 1
      end
      result[:system_accounts_set] = assign_system_accounts(specs, existing)
      write_settings(specs, created, existing)
    end
    result
  end

  private

  # E32: system accounts already set are kept; one not set goes to the spec's account when its type fits
  def assign_system_accounts(specs, accounts)
    taken = FundLedgerSystemAccount.where(fund_id: @fund.id).pluck(:kind).to_set
    specs.count do |spec|
      kind = spec["system_account"]
      next false if kind.blank? || taken.include?(kind) || FundLedgerSystemAccount::KINDS.exclude?(kind)

      account = accounts[self.class.normalise(spec["name"])]
      next false unless account && account.account_type == FundLedgerSystemAccount.required_type(kind)

      FundLedgerSystemAccount.create!(fund: @fund, entity_id: @fund.entity_id, kind:, account:)
      taken << kind
      true
    end
  end

  # Only accounts created here get a settles-against account and a tax type
  def write_settings(specs, created, accounts)
    specs.each do |spec|
      account = created[self.class.normalise(spec["name"])]
      next unless account

      target = accounts[self.class.normalise(spec["settles_against"])] if spec["settles_against"].present?
      settles = target if FundLedgerAccountSetting::SETTLING_TYPES.include?(account.account_type) &&
                          FundLedgerAccountSetting::TARGET_TYPES.include?(target&.account_type)
      tax = spec["tax_type"] if FundLedgerAccountSetting::TAXED_TYPES.include?(account.account_type)
      next if settles.nil? && tax.blank?

      FundLedgerAccountSetting.create!(fund: @fund, entity_id: @fund.entity_id, account:, settles_against: settles, tax_type: tax)
    end
  end
end
