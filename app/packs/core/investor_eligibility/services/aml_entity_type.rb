# Which kind of party an AML check names (us-spv-investor-onboarding, design card ④). Every check has always been sent
# as "individual"; only a company that is a member of a US SPV is sent as a company, and only once the provider's value
# for one is set in credentials (IDFY_AML_COMPANY_ENTITY_TYPE). Until then SpvEligibility asks the fund to confirm it.
class AmlEntityType
  PERSON = "individual".freeze

  class << self
    # @param report [AmlReport]
    def for(report)
      # A named owner is a person (custom_name)
      return PERSON if report.custom_name.present? || !report.investor_kyc.non_individual?

      company_type = Rails.application.credentials[:IDFY_AML_COMPANY_ENTITY_TYPE].presence
      # Settings first: no query for anyone until the value is set
      company_type && us_spv_member?(report.investor_kyc) ? company_type : PERSON
    end

    # The type the report's last request named, nil when nothing was sent
    def requested(report)
      body = report.request_data&.values&.last
      body = JSON.parse(body) if body.is_a?(String)
      body&.dig("data", "filters", "entity_type")
    rescue JSON::ParserError
      nil
    end

    private

    # E9 — Indian screening is unchanged
    def us_spv_member?(investor_kyc)
      SpvEligibility.enabled_for?(investor_kyc.entity) && investor_kyc.funds.exists?(vehicle_type: "spv", market: "us")
    end
  end
end
