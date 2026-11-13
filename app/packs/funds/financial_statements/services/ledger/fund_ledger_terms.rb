# Fund ledger vocabulary by market: India (APP_LOCALE "en") or US ("en-US"), from config/locales/fund_ledger.*.yml.
# Forced to the deployment's APP_LOCALE, not the user's — the same rule as LocaleHelper#sys_t for KYC terms: IN and US
# are separate deployments and a market's accounting words go with the deployment.
#   FundLedgerTerms.t(:day_book)                 → "Day book"     (IN) · "Journal report" (US)
#   FundLedgerTerms.account_label("tds_payable") → "TDS payable"  (IN) · "Withholding tax payable" (US)
# Usable from models, services, mailers and views (views use FundLedgerHelper#fl_t). Worked examples U1, U2 —
# features/funds/fund_ledger/usability.feature.
module FundLedgerTerms
  module_function

  # The deployment's locale, read on every call (tests switch it per scenario)
  def locale = ENV.fetch("APP_LOCALE", "en").to_sym

  # A term under fund_ledger.terms
  def t(key, **)
    I18n.t("fund_ledger.terms.#{key}", **, locale:)
  end

  # A system account's label / help; the KINDS constant is the fallback for a kind with no translation
  def account_label(kind)
    I18n.t("fund_ledger.system_accounts.#{kind}.label", locale:, default: FundLedgerSystemAccount::KINDS.dig(kind.to_s, 1) || kind.to_s.humanize)
  end

  def account_help(kind)
    I18n.t("fund_ledger.system_accounts.#{kind}.help", locale:, default: FundLedgerSystemAccount::KINDS.dig(kind.to_s, 2).to_s)
  end

  # A journal form quick-fill button's label
  def preset(key)
    I18n.t("fund_ledger.presets.#{key}", locale:)
  end
end
