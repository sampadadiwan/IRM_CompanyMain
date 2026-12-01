# Fund 319 account entries restore: PROD PRE-CHECK (read-only)
#
# Paste into a prod console opened with --sandbox. Every line only reads (count / exists / pluck).
# Run it right before the delete + upload, then compare the output with "expected".
# Expected values come from the restored copy (prod as of 19 Nov 2026 16:00 IST).

ENTITY_ID = 6349
FUND_ID = 319
Q3 = Date.new(2026, 7, 1)..Date.new(2026, 9, 30)

check = lambda do |label, actual, expected|
  status = actual == expected ? "OK      " : "MISMATCH"
  puts "#{status} #{label}: got #{actual.inspect}, expected #{expected.inspect}"
end

scope = AccountEntry.where(entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, deleted_at: nil)

# 1. None of the IDs we will upload exist anywhere on prod.
#    The 72,936 IDs fall in 4 contiguous ranges with no gaps (checked on the copy).
ID_RANGES = [32_398_177..32_410_662, 33_042_087..33_054_842, 33_635_261..33_671_152, 35_359_015..35_370_816].freeze
ID_RANGES.each { |r| check.call("existing AEs with id in #{r}", AccountEntry.where(id: r).count, 0) }

# 2. Fund 319 Q3 is still exactly as run 3544 left it
check.call("run 3544 entries in Q3", scope.where(allocation_run_id: 3544).count, 13_926)
check.call("manual entries (no formula) in Q3", scope.where(fund_formula_id: nil).count, 403)
check.call("Q3 entries by allocation run", scope.group(:allocation_run_id).count.sort_by { |k, _| k.to_i }.to_h, { nil => 403, 3544 => 13_926 })

# 3. Nobody has run allocation on the fund since, and nothing is running now
check.call("fund 319 runs after 3544", AllocationRun.where(fund_id: FUND_ID).where("id > 3544").pluck(:id), [])
check.call("fund 319 unfinished runs", AllocationRun.unfinished.where(fund_id: FUND_ID).pluck(:id), [])

# 4. Every formula the rows use still exists in fund 319 (304 distinct)
FORMULA_IDS = [3329, 3330, 3331, 3332, 3333, *3501..3670, 4065, 4649, 4650, 4651, *4761..4768, *4940..4947, *5057..5085,
               *6172..6189, *6793..6807, 6817, 6818, 6819, *6906..6943, 6992, 6993, 7012, 7074, 7075, 7076].freeze
check.call("distinct formula ids in the file", FORMULA_IDS.uniq.size, 304)
check.call("those formulas present in fund 319", FundFormula.where(entity_id: ENTITY_ID, fund_id: FUND_ID, id: FORMULA_IDS).count, 304)

# 5. The original allocation runs still exist in fund 319
RUN_IDS = [3332, 3377, 3405, 3406, 3407, 3540].freeze
check.call("original allocation runs present", AllocationRun.where(entity_id: ENTITY_ID, fund_id: FUND_ID, id: RUN_IDS).count, 6)

# 6. Every folio in the file still has a commitment in fund 319 (18 folios; 3,378 rows are fund-level, no folio)
FOLIOS = ["VILLP-05-C", "VILLP-06-D", "VILLP-07-D", "VILLP-10-A", "VILLP-10-B", "VILLP-11-D", "VILLP-9-D", "VILLP01-A",
          "VILLP01-B", "VILLP01-D", "VILLP02-B", "VILLP02A", "VILLP03-A", "VILLP03-BGP-01", "VILLP03-BGP-02",
          "VILLP03-BGP-04", "VILLP03-BGP-3", "VILLP03-BLP"].freeze
check.call("folios with a commitment in fund 319", CapitalCommitment.where(entity_id: ENTITY_ID, fund_id: FUND_ID, folio_id: FOLIOS).distinct.count(:folio_id), 18)

# 7. Parents the import validates (already confirmed 1 Dec 2026; repeat right before the upload)
AE_PARENT_IDS = [32_271_998, 32_271_999, 32_272_000, 32_272_001, 32_272_002, 32_272_003, 32_272_004, 32_272_005, 32_272_006,
                 32_272_007, 32_272_008, 32_272_009, 32_272_010, 32_272_011, 32_272_012, 32_272_013, 32_272_014, 32_272_015,
                 32_272_016, 32_272_017, 32_272_020, 32_272_032, 32_272_033, 32_272_034, 32_272_035, 32_272_036, 32_272_037,
                 33_042_054, 33_042_055, 33_042_056, 33_042_057, 33_042_058, 33_042_059, 33_042_060, 33_042_061, 33_042_062,
                 33_042_063, 33_042_064, 33_042_065, 33_042_066, 33_042_067, 33_042_068, 33_042_069, 33_042_070, 33_042_071,
                 33_042_072, 33_042_083, 33_042_085].freeze
INVESTOR_PARENT_IDS = [7283, 7286, 7295, 7296, 7297, 7298, 7299, 7300, 7301, 7302, 7303, 7304, 7305].freeze
PI_PARENT_IDS = [*4948..4976, 5000, 5002, 5003, 5007, 5009, 5021, 5038, 5039, 5041, 5051, 5060, 5062, 5063, 5064,
                 *5066..5077, 5079, 5081, 5083, 5084, 5085, 5086, 5087, 5088, 5090, 5091, 5092, 5093, 5094, 5096, 5097, 5099,
                 5101, 5104, 5107, 5879, 5880, 5881, 5882, 8868, 8871, 9465, 9610, 9660, 9769, 9770, 9771, 9774, 9835, 9836,
                 9837].freeze
check.call("parent account entries", scope.where(id: AE_PARENT_IDS).count, 48)
check.call("parent investors", Investor.where(entity_id: ENTITY_ID, id: INVESTOR_PARENT_IDS).count, 13)
check.call("parent portfolio investments", PortfolioInvestment.where(entity_id: ENTITY_ID, fund_id: FUND_ID, id: PI_PARENT_IDS).count, 90)

# 8. The custom fields in the file already exist on the AccountEntry form, so the import creates no new fields
CUSTOM_FIELDS = %w[expense_head fund_level_udr_code domestic_udr_code offshore_udr_code other_cost other_cost_indium_tds
                   exit_related_costs approved_default_udr_ratio income_code exchange_rate amount_in_other_currency].freeze
form_type = FormType.find_by(entity_id: ENTITY_ID, name: "AccountEntry")
check.call("AccountEntry form type id", form_type&.id, 206)
check.call("custom fields missing from the form", CUSTOM_FIELDS - form_type.form_custom_fields.pluck(:name), []) if form_type

# 9. The imports 1,134 of the rows originally came from (needed for the import_upload_id fix after the upload)
check.call("original import uploads present", ImportUpload.where(entity_id: ENTITY_ID, id: [6117, 6229, 6336]).count, 3)

# 10. Nothing legitimate changed fund 319 between the backup and run 3544, so restoring the backup undoes only 3544.
#     The restored copy is prod as of 19 Nov 2026 16:00 IST; its last fund 319 entry change is 09:01 UTC (run 3540).
#     A MISMATCH here is not a typo to wave through: stop and decide with the fund team before deleting anything.
BACKUP_AT = Time.utc(2026, 11, 19, 10, 30)
runs_after_backup = AllocationRun.where(fund_id: FUND_ID).where("created_at > ?", BACKUP_AT).order(:id)
runs_after_backup.pluck(:id, :start_date, :end_date, :run_allocations, :status, :user_id, :created_at)
                 .each { |r| puts "         run after backup: #{r.inspect}" }
check.call("fund 319 allocation runs created after the backup", runs_after_backup.pluck(:id), [3544])

run3544 = AllocationRun.find_by(id: 3544, fund_id: FUND_ID)
check.call("run 3544 period covers Q3", run3544.present? && run3544.start_date <= Q3.first && run3544.end_date >= Q3.last, true)

# with_deleted: soft-deleted rows count too. Explicit IS NULL, because where.not(allocation_run_id: 3544) would skip
# manual entries (NULL run) in SQL.
check.call("fund 319 entries created after the backup by anything other than run 3544",
           AccountEntry.with_deleted.where(fund_id: FUND_ID).where("created_at > ?", BACKUP_AT)
                       .where("allocation_run_id IS NULL OR allocation_run_id <> 3544").count, 0)
# Edited or soft-deleted after the backup (a soft delete also moves updated_at). 3544's hard deletes leave no rows.
check.call("fund 319 entries from before the backup changed after it",
           AccountEntry.with_deleted.where(fund_id: FUND_ID).where("created_at <= ? AND updated_at > ?", BACKUP_AT, BACKUP_AT).count, 0)
check.call("fund 319 formulas changed after the backup",
           FundFormula.with_deleted.where(fund_id: FUND_ID).where("updated_at > ?", BACKUP_AT).pluck(:id, :name, :updated_at), [])

nil
