# Runs ImportInvestorOnboarding over the uploaded sheet (see ImportUploadJob)
class ImportInvestorOnboardingService < ImportServiceBase
  step :read_file
  step Subprocess(ImportInvestorOnboarding)
  step :save_results_file
end
