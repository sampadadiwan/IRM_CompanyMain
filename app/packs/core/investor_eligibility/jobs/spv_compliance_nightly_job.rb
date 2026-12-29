# Tells the firm's Compliance staff, once each, that a US SPV member's evidence or W-8 is about to run out, or that an
# SPV is near or over an investor limit (us-spv-investor-onboarding, design card ⑦). Safe to run twice: each notice is
# claimed in the database before it is sent (E5, H13).
class SpvComplianceNightlyJob < ApplicationJob
  queue_as :low

  WARN_BEFORE = 30.days

  def perform
    # The screens these notices are about exist on the US site only (SpvEligibility.applies_to?)
    return unless InvestorKyc.us_tax_id? && InvestorEligibilityDeclaration.table_exists?

    Fund.where(vehicle_type: "spv", market: "us", snapshot: false).includes(:spv_setting, :entity).find_each do |fund|
      check(fund)
    rescue StandardError => e
      # The other SPVs are still checked
      ErrorReport.notify(e, source: "SpvComplianceNightlyJob", entity_id: fund.entity_id)
    end
  end

  private

  def check(fund)
    readers = fund.entity.employees.active.with_tag("Compliance").to_a
    # Nobody to tell: claim nothing, so the notice is still due once somebody is tagged
    return if readers.empty?

    path = Rails.application.routes.url_helpers.fund_path(fund, tab: "spv-members-tab")
    expiring_messages(fund).each { |message| announce(fund, readers, message, path) }
    limit_messages(fund).each { |message| announce(fund, readers, message, path) }
  end

  def expiring_messages(fund)
    kyc_ids = fund.capital_commitments.where.not(investor_kyc_id: nil).select(:investor_kyc_id)
    window = Date.current..(Date.current + WARN_BEFORE)
    expiring_declarations(fund, kyc_ids, window) + expiring_tax_forms(fund, kyc_ids, window)
  end

  def expiring_tax_forms(fund, kyc_ids, window)
    InvestorTaxForm.where(investor_kyc_id: kyc_ids, expires_on: window, expiry_alerted_at: nil).includes(:investor_kyc).filter_map do |form|
      # A newer form has taken its place
      next if InvestorTaxForm.where(investor_kyc_id: form.investor_kyc_id).exists?(["id > ?", form.id]) || !claim(form)

      "#{fund.name}: the #{form.kind_label} of #{form.investor_kyc.full_name} expires on #{I18n.l(form.expires_on, format: :email, locale: :en)}"
    end
  end

  # The newest accepted declaration of each member that counts in this SPV, by this SPV's own months (E31)
  def expiring_declarations(fund, kyc_ids, window)
    rule = SpvDeclarationRule.new(fund)
    newest = InvestorEligibilityDeclaration.accepted.where(investor_kyc_id: kyc_ids).order(:id).includes(:investor_kyc)
                                           .select { |declaration| rule.covers?(declaration) }.index_by(&:investor_kyc_id).values
    newest.filter_map do |declaration|
      expires_on = rule.expires_on(declaration)
      next unless window.cover?(expires_on) && claim_declaration(declaration, fund, own_date: expires_on == declaration.valid_until)

      "#{fund.name}: the eligibility evidence of #{declaration.investor_kyc.full_name} expires on #{I18n.l(expires_on, format: :email, locale: :en)}"
    end
  end

  # The declaration's own date is told once, for the first SPV asked. An SPV with other months has another date to tell
  def claim_declaration(declaration, fund, own_date:)
    own_date ? claim(declaration) : SpvLimitAlert.claim(fund, "declaration", declaration.id.to_s)
  end

  # One run wins the row, however many run at once
  def claim(record)
    record.class.where(id: record.id, expiry_alerted_at: nil).update_all(expiry_alerted_at: Time.current) == 1
  end

  def limit_messages(fund)
    limits = SpvLimits.for(fund)
    limits.warnings.filter_map do |kind, level|
      next unless SpvLimitAlert.claim(fund, kind, level)

      state = level == "over" ? "over" : "near"
      if kind == "erisa"
        "#{fund.name} is #{state} the retirement-plan limit: #{limits.erisa_percent}% of 25%"
      else
        "#{fund.name} is #{state} its investor limit: #{limits.investor_count} of #{limits.count_limit}"
      end
    end
  end

  def announce(fund, readers, message, path)
    readers.each { |user| SpvEligibilityNotifier.with(record: user, entity_id: fund.entity_id, message:, path:).deliver(user) }
  end
end
