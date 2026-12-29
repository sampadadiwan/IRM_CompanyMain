# US site only, once, right after us-spv-investor-onboarding is deployed: moves SSNs / EINs typed into the KYC's PAN,
# in plain text, to its encrypted tax_id. The US screens stop showing PAN, so until this runs they show no tax ID.
#
# Dry run by default (counts, changes nothing):
#   bin/rails us_tax_ids:move
# Move:
#   EXECUTE=1 bin/rails us_tax_ids:move
#
# Prints KYC ids and counts, never a number. Safe to run again.
# Worked example H16 — openspec/changes/us-spv-investor-onboarding/design.md#d9-moving-the-existing-ssns
namespace :us_tax_ids do
  desc "Move US tax IDs from the KYC's PAN to its encrypted tax_id (dry run; EXECUTE=1 to write)"
  task move: :environment do
    UsTaxIdMove.new(execute: ENV["EXECUTE"] == "1").call
  rescue UsTaxIdMove::Refused => e
    abort e.message
  end
end
