# Scenarios tagged @us_site run as the US server for the KYC tax ID (UsTaxIdentity): the tests boot as the India site,
# where a KYC has no tax_id, so the PAN gets that second name for the scenario and loses it again afterwards.
# The in-process app server uses the same class and ENV. @kyc_aba switches ENV only, so it keeps the PAN.
# Each KYC class is switched: once a class has loaded its columns it holds its own copy of the aliases, and a change to
# InvestorKyc no longer reaches it. On a real US server the alias is there before any class loads.
Before("@us_site") do
  @site_was = ENV.fetch("CURRENT_SITE", nil)
  ENV["CURRENT_SITE"] = "US"
  @aliases_were = [InvestorKyc, IndividualKyc, NonIndividualKyc].index_with(&:attribute_aliases)
  @aliases_were.each_key { |kyc_class| kyc_class.alias_attribute :tax_id, :PAN }
end

After("@us_site") do
  @aliases_were.each { |kyc_class, aliases| kyc_class.attribute_aliases = aliases }
  ENV["CURRENT_SITE"] = @site_was
end
