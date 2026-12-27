# ⑥ Turns one stored result into register changes:
#   breach → open an item (one per check per fund pack, R4/E31) or keep the open one current;
#            an Explained item reopens when a name that was not accepted fails, or an accepted one gets worse
#            (ComplianceFailures — H1, E1, E5; E33, E34 before names were stored)
#   pass   → close the open item: "Cleared by data", "Pack corrected" (first result superseded, H57) or
#            "Record deleted" (the failing records/groups no longer exist, E125, E126)
#            a check tested when a record is made is closed by .settle_record_time instead (E13–E15)
#   warning / needs review / could not check → no change (E82: transition warnings open nothing)
# Worked examples H25, E31, E33, E34, E37, E40, E82, E83, H57, E126 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
class ComplianceRegisterUpdater
  DEFAULT_TIME_TO_FIX = 30

  # open_items: optional { check_key => open item } for the result's attachment, loaded once per fund
  # run and kept current here — saves one lookup query per result (R176). Without it, it is looked up.
  # reopened: optional array that collects a digest note for each item this result reopened (H12)
  def self.call(result, check:, run_date:, open_items: nil, reopened: nil)
    new(result, check, run_date, open_items, reopened).call
  end

  # A breach found when a record was made is about that record on that day: another record passing does not fix it.
  # Its item closes only when none of the records that failed is left (E15), or their results came from a pack
  # that was corrected since. records: the check's records of this fund that still exist
  def self.settle_record_time(item, records:, run_date:)
    results = ComplianceResult.where(fund_compliance_pack_id: item.fund_compliance_pack_id, check_key: item.check_key, outcome: "breach",
                                     subject_type: records.model.name)
    standing = results.where(superseded_reason: nil, subject_id: records.unscope(:order).select(:id)).order(:id).last
    if standing.nil?
      item.close!(results.exists?(superseded_reason: nil) ? "record_deleted" : "pack_corrected", on: run_date)
    elsif item.last_result_id != standing.id
      # The newest breach was about a deleted record: the item now stands on the one before it
      item.update!(last_result: standing)
    end
  end

  def initialize(result, check, run_date, open_items = nil, reopened = nil)
    @result = result
    @check = check
    @date = run_date
    @open_items = open_items
    @reopened = reopened
  end

  def call
    key = @result.check_key
    item = if @open_items
             @open_items[key]
           else
             ComplianceRegisterItem.open_items.find_by(fund_compliance_pack_id: @result.fund_compliance_pack_id, check_key: key)
           end
    case @result.outcome
    when "breach"
      kept = breach(item)
      @open_items[key] = kept if @open_items
      kept
    when "pass"
      # E13: investment 2 passing says nothing about investment 1
      return if item.nil? || @check["tested"] == "on_record"

      close(item)
      @open_items&.delete(key)
    end
  end

  private

  def breach(item)
    return open_item if item.nil?

    item.update!(last_result: @result)
    reopen_if_changed(item) if item.explained?
    item
  end

  # H1, E1, E5, E14: anything the approver did not accept brings the item back, with a fresh time to fix.
  # A comparison that fails is logged and leaves this item as it was; the run goes on with the other checks
  def reopen_if_changed(item)
    changes = ComplianceFailures.new(@result, @check).changes_since(item.approved_result || approved_before_names(item))
    return if changes.nil?
    return unless item.reopen!(changes.reason, on: @date, days: @check["time_to_fix_days"]&.to_i)

    @reopened&.push(item.digest_note("Reopened: #{item.check_name} — #{changes.sentence}. Fix by #{I18n.l(item.fix_by)}"))
  rescue TypeError, ArgumentError, NoMethodError => e
    Rails.logger.error("[Compliance] register item #{item.id}: could not compare with the accepted result (#{e.class})")
  end

  # Accepted before CapHive kept the result: only the figure is known (E10)
  def approved_before_names(item)
    ComplianceResult.new(figure: item.approved_figure, working: {})
  end

  def open_item
    ttf = @check["time_to_fix_days"].nil? ? DEFAULT_TIME_TO_FIX : @check["time_to_fix_days"].to_i
    fp = @result.fund_compliance_pack
    ComplianceRegisterItem.create!(
      entity_id: @result.entity_id, fund_id: fp.fund_id, fund_compliance_pack: fp, check_key: @result.check_key,
      status: "open", opened_on: @date, fix_by: @date + ttf.days, first_result: @result, last_result: @result, open_key: "1"
    )
  rescue ActiveRecord::RecordNotUnique
    # A concurrent run opened it first — use that one
    ComplianceRegisterItem.open_items.find_by!(fund_compliance_pack_id: @result.fund_compliance_pack_id, check_key: @result.check_key)
  end

  def close(item)
    reason = if item.first_result&.superseded?
               "pack_corrected"
             elsif failing_rows_deleted?(item)
               "record_deleted"
             else
               "cleared"
             end
    item.close!(reason, on: @date, result: @result)
  end

  # E125/E126: the item cleared only because its failing records were soft-deleted
  def failing_rows_deleted?(item)
    w = item.last_result&.working_hash || {}
    fp = item.fund_compliance_pack
    if w["failing_records"].present?
      ids = w["failing_records"].pluck("id")
      model = ComplianceDataCatalog.model(@check["source"].presence || "portfolio_investments")
      return model.where(id: ids).none?
    end
    # Borrowers and draws are not investors with commitments: the figure itself came back within the limit
    if w["failing_groups"].present? && !LoanComplianceRows.read_by?(@check, @result.compliance_pack_version)
      ids = w["failing_groups"].pluck("id")
      return CapitalCommitment.where(fund_id: fp.fund_id, investor_id: ids).none?
    end
    false
  end
end
