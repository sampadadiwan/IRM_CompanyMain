namespace :investor_onboarding do
  desc "Regenerate public/sample_uploads/investor_onboardings.xlsx from InvestorOnboarding::COLUMNS"
  task sample: :environment do
    puts "Wrote #{InvestorOnboardingSampleSheet.write}"
  end
end
