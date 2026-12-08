# Template Check backfill (openspec/changes/add-sablon-template-check, D14; post-deploy steps
# tc-backfill-dry, tc-backfill). Dry run by default; EXECUTE=1 stores results. ENTITY_ID limits it to one firm.
#   bundle exec rake template_checks:backfill                 # report only
#   EXECUTE=1 bundle exec rake template_checks:backfill       # store
namespace :template_checks do
  desc "Check every stored Word template and (with EXECUTE=1) store the results"
  task backfill: :environment do
    TemplateCheckBackfill.call(entity_id: ENV["ENTITY_ID"].presence&.to_i, execute: ENV["EXECUTE"] == "1")
  end
end
