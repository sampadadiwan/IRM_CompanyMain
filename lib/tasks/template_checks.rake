# Template Check backfill (openspec/changes/add-sablon-template-check, D14; post-deploy steps
# tc-backfill-dry, tc-backfill). Dry run by default; EXECUTE=1 stores results. ENTITY_ID limits it to one firm.
#   bundle exec rake template_checks:backfill                 # report only
#   EXECUTE=1 bundle exec rake template_checks:backfill       # store
namespace :template_checks do
  desc "Check every stored Word template and (with EXECUTE=1) store the results"
  task backfill: :environment do
    TemplateCheckBackfill.call(entity_id: ENV["ENTITY_ID"].presence&.to_i, execute: ENV["EXECUTE"] == "1")
  end

  # Sample templates with problems, for trying Template Check by hand (dev and staging only). Upload refuses a
  # template with problems, so to try Check now, generation and the Support Assistant fix the samples are stored
  # past the check, as templates saved before the release are. Dry run by default; EXECUTE=1 stores them.
  #   FUND_ID=383 bundle exec rake template_checks:load_samples
  #   FUND_ID=383 EXECUTE=1 bundle exec rake template_checks:load_samples
  desc "Store public/sample_uploads/template_check/*.docx as templates of a fund (not in production)"
  task load_samples: :environment do
    abort "Not in production" if Rails.env.production?

    # The fund and the user who will appear as the uploader (USER_ID, or the firm's earliest employee)
    fund = Fund.find(ENV.fetch("FUND_ID"))
    user = ENV["USER_ID"].present? ? User.find(ENV["USER_ID"]) : fund.entity.employees.order(:id).first
    files = Rails.root.glob("public/sample_uploads/template_check/*.docx").sort

    files.each do |path|
      name = "Sample - #{File.basename(path, '.docx').sub(/\A\d+ /, '')}"
      # Skip a sample already stored on this fund, so the task can be run again
      if fund.documents.exists?(name:)
        puts "exists  #{name}"
        next
      end
      puts "#{ENV['EXECUTE'] == '1' ? 'stored ' : 'would store'} #{name}"
      next unless ENV["EXECUTE"] == "1"

      # Stored past the upload check, as a pre-release template; its card shows "Not checked yet"
      File.open(path, "rb") do |file|
        Document.create!(entity: fund.entity, name:, user:, owner: fund, owner_tag: "Commitment Template", template: true,
                         folder: fund.document_folder, file:, skip_template_check: true)
      end
    end
  end
end
