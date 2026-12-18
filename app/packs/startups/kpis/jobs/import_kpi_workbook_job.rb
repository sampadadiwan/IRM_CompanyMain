# frozen_string_literal: true

# Background job that imports KPI data from workbook files attached to a KpiReport.
# Changed: loops over kpi_report.kpi_files (multi-file upload) instead of reading a single document.
# KPI mappings are loaded once before the loop. Post-import processing (cumulation, percentage change,
# journey progress) runs once after all files. Per-file errors are accumulated, not fatal.
# H5 import all; H6 last-file-wins; X3 partial import on crash
# @see openspec/changes/kpi-multi-file-upload/lld.md#background-jobs
class ImportKpiWorkbookJob < ApplicationJob
  include KpiCrossFilePeriodDowngrade

  queue_as :low

  def perform(kpi_report_id, user_id, update_existing_kpis: true)
    Chewy.strategy(:sidekiq) do
      run_import(kpi_report_id, user_id, update_existing_kpis)
    end
  rescue StandardError => e
    # A portco submission must never stay "submitted / import pending" forever: reopen it so the portco
    # can resubmit and the fund can see what happened, then let the error surface as usual.
    report = KpiReport.find_by(id: kpi_report_id)
    report.reopen_after_failed_import! if report&.import_status == 'pending'
    raise e
  end

  private

  def run_import(kpi_report_id, user_id, update_existing_kpis)
    kpi_report = KpiReport.find(kpi_report_id)
    user = User.find(user_id)

    # The portfolio company for which the kpi report is created
    portfolio_company = kpi_report.portfolio_company
    # Changed: load mappings once before the file loop — not per-file (avoids N+1)
    kpi_mappings = portfolio_company.investor_kpi_mappings.not_compute

    # Multi-file upload: loop over all KPI workbook files in position order.
    # report_cache is shared across readers so find_or_create_kpi_report reuses
    # reports created by earlier files (prevents uniqueness collisions).
    kpi_files = kpi_report.kpi_files
    all_errors = []
    file_verdicts = {}
    report_cache = {}

    Rails.logger.info { "[KPI import] Report##{kpi_report.id}: importing #{kpi_files.size} file(s) with shared report_cache" }

    kpi_files.each do |document|
      import_file(kpi_report, document, kpi_mappings, user, portfolio_company,
                  update_existing_kpis, all_errors, file_verdicts, report_cache)
    end

    Rails.logger.info { "[KPI import] Report##{kpi_report.id}: all files processed, report_cache has #{report_cache.size} entries: #{report_cache.map { |k, v| "#{k} → ##{v.id}" }.join(', ')}" }

    # Cross-file checks: same logic as validation — downgrade per-file issues
    # that don't apply when files collectively cover the full KPI set and period
    downgrade_cross_file_period_errors(file_verdicts)
    # Changed: remove kpi_missing warnings for KPIs found in other files; also filter all_errors for email
    downgrade_cross_file_kpi_missing(file_verdicts, all_errors)

    any_blocking_errors = file_verdicts.values.any? { |v| v['ok'] == false && Array(v['errors']).any? { |e| e['severity'] == 'error' } }

    # Changed: persist merged verdict keyed by document id for multi-file display
    merged_verdict = build_merged_verdict(kpi_files, file_verdicts)
    kpi_report.update_columns(validation_result: merged_verdict, validated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- no callbacks needed

    # Changed: send error/warning notifications if any file had issues
    if all_errors.any?
      msg = any_blocking_errors ? "Errors in extracting KPIs from the workbook for #{kpi_report.as_of}." : "KPIs imported for #{kpi_report.as_of} with warnings."
      send_notification("#{msg} Details sent via email.", user.id, any_blocking_errors ? :error : :warning)
      safe_report_data = all_errors.map do |err|
        err.transform_values do |v|
          case v
          when ActiveRecord::Base
            v.respond_to?(:name) ? v.name : v.id.to_s
          else
            v.to_s
          end
        end.merge('status' => err[:severity].to_s.presence || 'error')
      end

      EntityMailer.with(
        entity_id: user.entity_id,
        user_id: user.id,
        report_data: safe_report_data.to_json,
        subject: msg
      ).send_report.deliver_now
    end

    # Kick off the percentage change job synchronously. extract_kpis above already ran cumulation
    # (KpiCumulateJob.perform_now inside KpiWorkbookReader), so running this inline right after
    # guarantees percentages cover the cumulated Quarter/YTD/Year KPIs too.
    KpiPercentageChangeJob.perform_now(portfolio_company.id, user.id)

    # Portco submission lifecycle (§2.2 E): the controller flips the report to `submitted` with
    # import_status `pending`; the fund hears about it only here, once the data is actually staged.
    if kpi_report.reload.import_status == 'pending'
      if any_blocking_errors
        kpi_report.reopen_after_failed_import!
      else
        kpi_report.update_columns(import_status: 'imported') # rubocop:disable Rails/SkipsModelValidations
        kpi_report.notify_fund_of_submission! if kpi_report.status_submitted?
      end
    end

    # The KPI report journey (kpi-report-journey). The report the workbook was uploaded on is a request,
    # so it gets a journey if it hasn't one — never the reports this import created for other periods.
    kpi_report.start_journey!(user) unless any_blocking_errors
    KpiReport.journey_progress_for_portco(kpi_report.entity_id, kpi_report.portfolio_company_id, actor: user)
  end

  # Imports a single KPI workbook file. The report_cache is shared across files so
  # find_or_create_kpi_report reuses reports created by earlier files in the same import run.
  # @param document [Document] the KPI workbook document to import
  # @param all_errors [Array] accumulator for error messages across all files
  # @param file_verdicts [Hash] accumulator for per-file verdicts keyed by document id
  # @param report_cache [Hash] shared report lookup cache across reader instances
  def import_file(kpi_report, document, kpi_mappings, user, portfolio_company, update_existing_kpis, all_errors, file_verdicts, report_cache)
    reader = KpiWorkbookReader.new(kpi_report, document, kpi_mappings, user, portfolio_company, update_existing_kpis:, report_cache:)
    reader.extract_kpis

    # Changed: store per-file verdict keyed by document id
    file_verdict = reader.result.merge('source' => 'import', 'document_id' => document.id,
                                       'file_name' => document.file&.original_filename.presence || document.name)
    file_verdicts[document.id.to_s] = file_verdict

    all_errors.concat(reader.error_msg) if reader.error_msg.present?
  end

  # Builds a merged verdict structure for multi-file display. Single-file reports produce the same
  # structure for consistency — the view partials handle both shapes.
  # @return [Hash] merged verdict with per-file results and aggregate summary
  # Builds a merged verdict from per-file verdicts for multi-file display.
  # Includes a top-level 'summary' aggregated from per-file summaries so that
  # existing readers (submitted_notification mailer, fund show page) that read
  # validation_result.dig('summary', 'cells_ok') continue working.
  # @param kpi_files [ActiveRecord::Relation] the report's KPI documents
  # @param file_verdicts [Hash] per-file verdict hashes keyed by document id
  # @return [Hash] merged verdict with files, aggregate, and summary keys
  def build_merged_verdict(kpi_files, file_verdicts)
    total_errors = 0
    total_warnings = 0
    all_ok = true
    # Changed: aggregate per-file summary fields for mailer/show page backward compat
    total_cells_ok = 0
    total_cells_changed = 0
    total_cells_staged = 0
    all_kpis_found = []

    file_verdicts.each_value do |verdict|
      all_ok = false if verdict['ok'] == false
      total_errors += Array(verdict['errors']).count { |e| e['severity'] == 'error' }
      total_warnings += Array(verdict['warnings']).size
      # Changed: sum cells_ok/cells_changed/cells_staged and union kpis_found across all files
      total_cells_ok += verdict.dig('summary', 'cells_ok').to_i
      total_cells_changed += verdict.dig('summary', 'cells_changed').to_i
      total_cells_staged += verdict.dig('summary', 'cells_staged').to_i
      all_kpis_found |= Array(verdict.dig('summary', 'kpis_found'))
    end

    {
      'files' => file_verdicts,
      'aggregate' => {
        'ok' => all_ok,
        'file_count' => kpi_files.size,
        'errors_count' => total_errors,
        'warnings_count' => total_warnings
      },
      # Changed: top-level summary for submitted_notification mailer and fund show page;
      # cells_staged drives the "X values staged" label on the show page (vs "X values read")
      'summary' => {
        'cells_ok' => total_cells_ok,
        'cells_changed' => total_cells_changed,
        'cells_staged' => total_cells_staged,
        'kpis_found' => all_kpis_found
      },
      'source' => 'import',
      'generated_at' => Time.current.iso8601
    }
  end
end
