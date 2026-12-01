# frozen_string_literal: true

# Dry-run validation of a KPI workbook for a KpiReport — the single source of truth the portco
# sees BEFORE saving and the controller uses as the submit gate
# (docs/modules/portfolio/kpis/kpi_portco_upload_validation_review.md §3.1 A/C).
#
# Resolves the workbook from either:
#   - `file_data`    : the Shrine cached-file JSON Uppy hands the form after upload (nothing is
#                      persisted yet — we open the cached object directly), or
#   - `file`         : a raw uploaded file (multipart) — used by tests and as a fallback, or
#   - `document_id`  : a specific persisted Document to validate (multi-file: validate one file), or
#   - the report's existing "KPIs" Document (single-file backward compat).
#
# Multi-file modes (added for kpi-multi-file-upload):
#   - `validate_all: true` : loops over kpi_report.kpi_files, validates each, returns merged verdict
#   - `document_id: <id>`  : validates a specific document, merges into existing verdict
#   - Neither              : single-file backward compat (unchanged behavior)
#
# Merged verdict shape: { 'files' => { doc_id => per_file_verdict }, 'aggregate' => { 'ok' => bool, ... } }
#
# @see openspec/changes/kpi-multi-file-upload/lld.md#method-contracts
#
# Usage:
#   result = KpiUploadValidate.call(kpi_report:, user:, file_data: params[:file_data])
#   result.success? → result[:verdict] (Hash: ok/errors/warnings/summary/cells)
#
#   # Multi-file: validate all attached files
#   result = KpiUploadValidate.call(kpi_report:, user:, validate_all: true)
#   result[:verdict] → { 'files' => { '123' => verdict, '456' => verdict }, 'aggregate' => { 'ok' => true, ... } }
class KpiUploadValidate < Trailblazer::Operation
  step :resolve_source
  left :handle_no_file, Output(:failure) => End(:failure)
  step :run_reader
  step :persist_verdict

  # Works out where the workbook bytes come from and yields a local path + filename.
  # Sets ctx[:file_path], ctx[:file_name], ctx[:document] and a cleanup proc.
  # Changed: added document_id: param to load a specific document for multi-file validation.
  # @param document_id [Integer, nil] specific Document id to validate (multi-file per-file mode)
  # @param validate_all [Boolean] when true, skips single-file resolution (run_reader handles the loop)
  # @param file_data_array [Array<String>, nil] array of Shrine cache JSON strings for New page batch validation
  def resolve_source(ctx, kpi_report:, file_data: nil, file: nil, document_id: nil, validate_all: false, file_data_array: nil, **)
    # Changed: validate_all mode skips single-file resolution — run_all_readers handles its own documents
    if validate_all
      ctx[:source] = 'validate_all'
      return true
    end

    # New page batch validation: multiple cached files sent from hidden fields
    if file_data_array.present?
      ctx[:source] = 'validate_all_client'
      ctx[:file_data_array] = Array(file_data_array)
      return true
    end

    if file_data.present?
      data = file_data.is_a?(String) ? JSON.parse(file_data) : file_data.to_h
      # Only the Uppy cache is a legitimate source here — never let the client name another storage
      # (e.g. "store" + someone else's key) and have us open and echo that file's cells back.
      unless data["storage"].to_s == "cache" && data["id"].present?
        ctx[:errors] = "The uploaded file reference is not valid."
        return false
      end
      # Shrine::UploadedFile for the cached object (storage "cache", id = object key)
      uploaded = FileUploader.uploaded_file(data.slice("id", "storage", "metadata"))
      ext = File.extname(data.dig("metadata", "filename").to_s)
      tempfile = Tempfile.new(["kpi_validate", ext], binmode: true)
      uploaded.open { |io| IO.copy_stream(io, tempfile) }
      tempfile.flush
      ctx[:file_path] = tempfile.path
      ctx[:file_name] = data.dig("metadata", "filename").presence || "KPIs#{ext}"
      ctx[:tempfile] = tempfile
      ctx[:source] = 'cached'
    elsif file.present?
      # ActionDispatch::Http::UploadedFile (multipart) — write to a temp path Roo can open by extension
      ext = File.extname(file.original_filename.to_s)
      tempfile = Tempfile.new(["kpi_validate", ext], binmode: true)
      IO.copy_stream(file.tempfile.tap(&:rewind), tempfile)
      tempfile.flush
      ctx[:file_path] = tempfile.path
      ctx[:file_name] = file.original_filename
      ctx[:tempfile] = tempfile
      ctx[:source] = 'upload'
    elsif document_id.present?
      # Changed: load a specific document for multi-file per-file validation
      ctx[:document] = kpi_report.documents.where(name: "KPIs").find(document_id)
      ctx[:file_path] = nil
      ctx[:file_name] = ctx[:document].file&.original_filename.presence || ctx[:document].name
      ctx[:source] = 'document'
    else
      ctx[:document] = kpi_report.documents.where(name: "KPIs").first
      ctx[:file_path] = nil
      # The uploaded filename (Shrine metadata), not the document label "KPIs" — shown in the panel and
      # used by the reader for Roo's extension fallback
      ctx[:file_name] = ctx[:document]&.file&.original_filename.presence || ctx[:document]&.name
      ctx[:source] = 'document'
      # No document either → the reader reports :no_file; still a "success" of this op so the
      # caller gets a verdict to display rather than an exception.
    end
    true
  rescue JSON::ParserError, Shrine::FileNotFound, Shrine::Error => e
    ctx[:errors] = "Could not read the uploaded file: #{e.message}"
    false
  end

  def handle_no_file(ctx, **)
    ctx[:verdict] = {
      'ok' => false,
      'errors' => [{ 'severity' => 'error', 'code' => 'no_file', 'message' => ctx[:errors] || 'No KPI workbook has been uploaded yet.' }],
      'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
    }
    false
  end

  # Runs the reader in dry-run mode against the portco's non-computed mappings.
  # Changed: delegates to run_all_readers when validate_all mode is active.
  # H5 submit gate; X1 one file error blocks; X2 corrupt file
  def run_reader(ctx, kpi_report:, user:, validate_all: false, file_data_array: nil, **)
    # Changed: multi-file validate_all delegates to run_all_readers
    return run_all_readers(ctx, kpi_report:, user:) if validate_all
    # New page batch: validate from cached file data array
    return run_all_readers_from_cache(ctx, kpi_report:, user:) if ctx[:source] == 'validate_all_client'

    portfolio_company = kpi_report.portfolio_company
    if portfolio_company.blank?
      ctx[:verdict] = {
        'ok' => false,
        'errors' => [{ 'severity' => 'error', 'code' => 'no_portfolio_company', 'message' => 'This KPI report is not linked to a portfolio company.' }],
        'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
      }
      return true
    end

    kpi_mappings = portfolio_company.investor_kpi_mappings.not_compute
    reader = KpiWorkbookReader.new(kpi_report, ctx[:document], kpi_mappings, user, portfolio_company,
                                   dry_run: true, file_path: ctx[:file_path], file_name: ctx[:file_name])
    ctx[:verdict] = reader.validate
    # Where the bytes came from — the edit page only trusts a stored verdict that describes the
    # document actually attached to the report (a checked-but-never-saved upload must not drive the UI).
    ctx[:verdict]['source'] = ctx[:source]
    ctx[:verdict]['document_id'] = ctx[:document]&.id
    ctx[:reader] = reader
    true
  ensure
    ctx[:tempfile]&.close!
  end

  # Store the verdict for display (panel on reload, fund dashboard). store_verdict! writes with update_columns
  # (no callbacks, no after_commit import trigger, no updated_at churn) and keeps an import's verdict for the
  # same document. The caller still gets this check's verdict in ctx[:verdict].
  def persist_verdict(_ctx, kpi_report:, verdict:, **)
    return true unless kpi_report.persisted?

    kpi_report.store_verdict!(verdict)
    true
  end

  private

  # Validates multiple cached files from the New page (kpi_file_data[] hidden fields).
  # Same merged verdict structure as run_all_readers but reads from Shrine cache instead of persisted Documents.
  # @return [Boolean] true (always succeeds; per-file errors are captured in the verdict)
  def run_all_readers_from_cache(ctx, kpi_report:, user:)
    portfolio_company = kpi_report.portfolio_company
    if portfolio_company.blank?
      ctx[:verdict] = {
        'ok' => false,
        'errors' => [{ 'severity' => 'error', 'code' => 'no_portfolio_company', 'message' => 'This KPI report is not linked to a portfolio company.' }],
        'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
      }
      return true
    end

    file_data_array = ctx[:file_data_array]
    if file_data_array.blank?
      ctx[:verdict] = {
        'ok' => false,
        'errors' => [{ 'severity' => 'error', 'code' => 'no_file', 'message' => 'No KPI workbook has been uploaded yet.' }],
        'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
      }
      return true
    end

    kpi_mappings = portfolio_company.investor_kpi_mappings.not_compute
    file_verdicts = {}
    total_errors = 0
    total_warnings = 0
    all_ok = true
    tempfiles = []

    file_data_array.each_with_index do |cache_json, index|
      next if cache_json.blank?

      begin
        data = cache_json.is_a?(String) ? JSON.parse(cache_json) : cache_json.to_h
        next unless data["storage"].to_s == "cache" && data["id"].present?

        uploaded = FileUploader.uploaded_file(data.slice("id", "storage", "metadata"))
        ext = File.extname(data.dig("metadata", "filename").to_s)
        tempfile = Tempfile.new(["kpi_validate_batch", ext], binmode: true)
        uploaded.open { |io| IO.copy_stream(io, tempfile) }
        tempfile.flush
        tempfiles << tempfile

        file_name = data.dig("metadata", "filename").presence || "File #{index + 1}"
        file_key = "client_#{index}"

        reader = KpiWorkbookReader.new(kpi_report, nil, kpi_mappings, user, portfolio_company,
                                       dry_run: true, file_path: tempfile.path, file_name: file_name)
        file_verdict = reader.validate
        file_verdict['source'] = 'cached'
        file_verdict['document_id'] = nil
        file_verdict['file_name'] = file_name
        # Changed: include cache URL so the per-file XLSX preview tab can load the file on the New page.
        # Shrine FileSystem cache returns a relative path like /uploads/cache/<id>.
        begin
          file_verdict['download_url'] = uploaded.url
        rescue StandardError => e
          Rails.logger.warn("KpiUploadValidate: could not get cache URL for file #{index}: #{e.message}")
          file_verdict['download_url'] = nil
        end
        file_verdicts[file_key] = file_verdict

        all_ok = false unless file_verdict['ok']
        total_errors += Array(file_verdict['errors']).count { |e| e['severity'] == 'error' }
        total_warnings += Array(file_verdict['warnings']).size
      rescue JSON::ParserError, Shrine::FileNotFound, Shrine::Error => e
        file_verdicts["client_#{index}"] = {
          'ok' => false, 'file_name' => "File #{index + 1}",
          'errors' => [{ 'severity' => 'error', 'code' => 'file_read_error', 'message' => "Could not read file: #{e.message}" }],
          'warnings' => [], 'summary' => {}, 'cells' => []
        }
        all_ok = false
        total_errors += 1
      end
    end

    # Cross-file period check: if any file has the requested period, downgrade
    # the error to a warning in files that don't (they provide additional data).
    downgrade_cross_file_period_errors(file_verdicts)

    # Recalculate aggregates after the downgrade
    all_ok = file_verdicts.values.all? { |fv| fv['ok'] != false || Array(fv['errors']).none? { |e| e['severity'] == 'error' } }
    total_errors = file_verdicts.sum { |_, fv| Array(fv['errors']).count { |e| e['severity'] == 'error' } }
    total_warnings = file_verdicts.sum { |_, fv| Array(fv['warnings']).size }

    ctx[:verdict] = {
      'files' => file_verdicts,
      'aggregate' => {
        'ok' => all_ok,
        'file_count' => file_verdicts.size,
        'errors_count' => total_errors,
        'warnings_count' => total_warnings
      },
      'merged_summary' => build_merged_summary(file_verdicts, kpi_mappings),
      'ok' => all_ok,
      'generated_at' => Time.current.iso8601
    }
    true
  ensure
    tempfiles&.each(&:close!)
  end

  # Loops over all KPI workbook files attached to the report, validates each, and builds a merged
  # verdict with per-file results and an aggregate summary. KPI mappings are loaded once before the
  # loop (not per-file) to avoid N+1 queries.
  # @see openspec/changes/kpi-multi-file-upload/lld.md#method-contracts
  # @return [Boolean] true (always succeeds; per-file errors are captured in the verdict)
  def run_all_readers(ctx, kpi_report:, user:)
    portfolio_company = kpi_report.portfolio_company
    if portfolio_company.blank?
      ctx[:verdict] = {
        'ok' => false,
        'errors' => [{ 'severity' => 'error', 'code' => 'no_portfolio_company', 'message' => 'This KPI report is not linked to a portfolio company.' }],
        'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
      }
      return true
    end

    kpi_files = kpi_report.kpi_files
    if kpi_files.empty?
      ctx[:verdict] = {
        'ok' => false,
        'errors' => [{ 'severity' => 'error', 'code' => 'no_file', 'message' => 'No KPI workbook has been uploaded yet.' }],
        'warnings' => [], 'summary' => {}, 'cells' => [], 'generated_at' => Time.current.iso8601
      }
      return true
    end

    # Changed: load mappings once before the file loop — not per-file (avoids N+1)
    kpi_mappings = portfolio_company.investor_kpi_mappings.not_compute
    file_verdicts = {}
    total_errors = 0
    total_warnings = 0
    all_ok = true

    # Changed: validate each file independently, accumulate per-file verdicts
    kpi_files.each do |document|
      reader = KpiWorkbookReader.new(kpi_report, document, kpi_mappings, user, portfolio_company,
                                     dry_run: true, file_path: nil, file_name: document.file&.original_filename.presence || document.name)
      file_verdict = reader.validate
      file_verdict['source'] = 'document'
      file_verdict['document_id'] = document.id
      file_verdict['file_name'] = document.file&.original_filename.presence || document.name
      # Changed: include download URL so the per-file XLSX preview tab can load the file directly
      file_verdict['download_url'] = document.file&.url
      file_verdicts[document.id.to_s] = file_verdict

      all_ok = false unless file_verdict['ok']
      total_errors += Array(file_verdict['errors']).count { |e| e['severity'] == 'error' }
      total_warnings += Array(file_verdict['warnings']).size
    end

    # Cross-file period check: if any file has the requested period, downgrade
    # the error to a warning in files that don't (they provide additional data).
    downgrade_cross_file_period_errors(file_verdicts)

    # Recalculate aggregates after the downgrade
    all_ok = file_verdicts.values.all? { |fv| fv['ok'] != false || Array(fv['errors']).none? { |e| e['severity'] == 'error' } }
    total_errors = file_verdicts.sum { |_, fv| Array(fv['errors']).count { |e| e['severity'] == 'error' } }
    total_warnings = file_verdicts.sum { |_, fv| Array(fv['warnings']).size }

    # Changed: build merged verdict with per-file results, aggregate, and merged_summary for tab-per-file UI
    ctx[:verdict] = {
      'files' => file_verdicts,
      'aggregate' => {
        'ok' => all_ok,
        'file_count' => kpi_files.size,
        'errors_count' => total_errors,
        'warnings_count' => total_warnings
      },
      'merged_summary' => build_merged_summary(file_verdicts, kpi_mappings),
      'ok' => all_ok,
      'generated_at' => Time.current.iso8601
    }
    true
  end

  # When multiple files are uploaded and at least one contains the requested period, downgrades
  # `requested_period_missing` from error to warning in files that don't have it. A single multi-tab
  # file finds the period across all tabs; multi-file should behave the same — the portco IS providing
  # the requested data, just spread across files.
  # @param file_verdicts [Hash] per-file verdicts keyed by doc_id/client_index (mutated in place)
  def downgrade_cross_file_period_errors(file_verdicts)
    return if file_verdicts.size < 2

    has_period_error = file_verdicts.any? { |_, fv| Array(fv['errors']).any? { |e| e['code'] == 'requested_period_missing' } }
    return unless has_period_error

    # A file "has" the period only if it matched KPIs (so check_requested_period actually ran)
    # and did NOT raise requested_period_missing. A file with no_kpis_matched skips the period
    # check entirely and must not count as covering the period.
    any_file_has_period = file_verdicts.any? do |_, fv|
      no_kpi_match = Array(fv['errors']).any? { |e| e['code'] == 'no_kpis_matched' }
      no_period_error = Array(fv['errors']).none? { |e| e['code'] == 'requested_period_missing' }
      !no_kpi_match && no_period_error
    end
    return unless any_file_has_period

    file_verdicts.each_value do |fv|
      errors = Array(fv['errors'])
      period_error = errors.find { |e| e['code'] == 'requested_period_missing' }
      next unless period_error

      errors.delete(period_error)
      fv['errors'] = errors

      period_error['severity'] = 'warning'
      period_error['message'] = period_error['message'].sub(/\.\z/, '') + ' (another uploaded file covers this period).'
      fv['warnings'] = Array(fv['warnings']) + [period_error]

      fv['ok'] = true if errors.none? { |e| e['severity'] == 'error' }
    end
  end

  # Builds a merged summary across all per-file verdicts for the aggregate section below file tabs.
  # @param file_verdicts [Hash] per-file verdicts keyed by doc_id
  # @param kpi_mappings [ActiveRecord::Relation] the expected KPI mappings
  # @return [Hash] merged KPI/period coverage for display below the file tabs
  def build_merged_summary(file_verdicts, kpi_mappings)
    all_found = []
    all_missing = []
    all_periods = []
    all_other_periods = []
    first_requested = nil
    first_kpis_expected = nil

    file_verdicts.each_value do |fv|
      all_found |= Array(fv.dig('summary', 'kpis_found'))
      all_missing |= Array(fv.dig('summary', 'kpis_missing'))
      all_periods |= Array(fv.dig('summary', 'periods_found'))
      all_other_periods |= Array(fv.dig('summary', 'other_periods'))
      first_requested ||= fv.dig('summary', 'requested_period')
      first_kpis_expected ||= fv.dig('summary', 'kpis_expected')
    end

    # KPIs found in ANY file are not missing
    all_missing -= all_found

    {
      'kpis_found' => all_found,
      'kpis_missing' => all_missing,
      'kpis_expected' => first_kpis_expected || kpi_mappings.size,
      'periods_found' => all_periods,
      'other_periods' => all_other_periods,
      'requested_period' => first_requested,
      'file_count' => file_verdicts.size,
      'total_warnings' => file_verdicts.sum { |_, v| Array(v['warnings']).size },
      'total_errors' => file_verdicts.sum { |_, v| Array(v['errors']).count { |e| e['severity'] == 'error' } }
    }
  end
end
