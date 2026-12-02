# frozen_string_literal: true

# Shared concern for cross-file downgrade logic in multi-file KPI uploads.
# Downgrades per-file warnings that don't apply when multiple files collectively cover
# the full KPI set and requested period — so multi-file behaves the same as multi-tab.
#
# Included by KpiUploadValidate (validation step) and ImportKpiWorkbookJob (import step).
# @see openspec/changes/kpi-multi-file-import-fix/design.md
module KpiCrossFilePeriodDowngrade
  extend ActiveSupport::Concern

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

      Rails.logger.info "[KPI cross-file period] Downgrading requested_period_missing to warning for file '#{fv['file_name']}' — another file covers the period"

      errors.delete(period_error)
      fv['errors'] = errors

      period_error['severity'] = 'warning'
      period_error['message'] = period_error['message'].sub(/\.\z/, '') + ' (another uploaded file covers this period).'
      fv['warnings'] = Array(fv['warnings']) + [period_error]

      fv['ok'] = true if errors.none? { |e| e['severity'] == 'error' }
    end
  end

  # Changed: removes per-file `kpi_missing` warnings when the KPI is found in another file.
  # Why: each file covers its own statement type (IS/BS/CF); a KPI is only truly missing
  # if NO file in the upload set has it.
  # @param file_verdicts [Hash] per-file verdicts keyed by doc_id/client_index (mutated in place)
  # @param all_errors [Array, nil] optional import job email accumulator — matching entries removed
  def downgrade_cross_file_kpi_missing(file_verdicts, all_errors = nil)
    return if file_verdicts.size < 2

    # Collect all KPIs found across all files (normalized for comparison)
    all_found_kpis = Set.new
    file_verdicts.each_value do |fv|
      Array(fv.dig('summary', 'kpis_found')).each { |kpi| all_found_kpis << kpi.to_s.strip.downcase }
    end
    return if all_found_kpis.empty?

    removed_count = 0
    file_verdicts.each_value do |fv|
      warnings = Array(fv['warnings'])
      covered_elsewhere = warnings.select do |w|
        w['code'] == 'kpi_missing' && all_found_kpis.include?(w['kpi'].to_s.strip.downcase)
      end
      next if covered_elsewhere.empty?

      covered_elsewhere.each do |w|
        Rails.logger.info "[KPI cross-file kpi] Removing kpi_missing for '#{w['kpi']}' in file '#{fv['file_name']}' — found in another file"
        warnings.delete(w)
        removed_count += 1
      end
      fv['warnings'] = warnings
    end

    # Changed: also filter the import job's all_errors email list
    if all_errors && removed_count.positive?
      all_errors.reject! do |err|
        err[:kpi_name].present? &&
          err[:severity].to_s == 'warning' &&
          err[:msg].to_s.include?('not found in any sheet') &&
          all_found_kpis.include?(err[:kpi_name].to_s.strip.downcase)
      end
    end

    Rails.logger.info "[KPI cross-file kpi] Removed #{removed_count} kpi_missing warnings covered by other files" if removed_count.positive?
  end
end
