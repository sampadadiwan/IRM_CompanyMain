# The merge data each kind of record's templates are filled with, for the Template Check's record check
# (TemplateContextRegistry, openspec/changes/add-sablon-template-check card ⑦). Registered in to_prepare so
# a development reload registers on the reloaded module.
Rails.application.config.to_prepare do
  TemplateContextRegistry.reset!
  TemplateContextRegistry.register("CapitalCommitment") { |commitment| CapitalCommitmentDocGenerator.context_for(commitment) }
  TemplateContextRegistry.register("Fund") do |fund|
    FundDocGenerator.context_for(fund, TemplateContextRegistry::FROM, Time.zone.today)
  end
  TemplateContextRegistry.register("InvestorKyc") do |kyc|
    # KycDocJob passes its dates as strings, and prepare_context parses them
    KycDocGenerator.context_for(kyc, TemplateContextRegistry::FROM.to_s, Time.zone.today.to_s)
  end
end
