# Fund 319 account entries restore: PUT BACK THE ORIGINAL import_upload_id ON 1,134 ENTRIES
#
# !!! THIS WRITES TO PROD. It is for the team to review and run; the developer preparing it does not run it. !!!
#
# Why: the restore upload stamps every row it creates with its own
# import upload id (ImportAccountEntry sets import_upload_id = import_upload.id). 1,134 of those rows are allocation
# run shares of entries that came from earlier uploads 6117, 6229 and 6336, and carried that upload's id before
# run 3544 wiped them. This puts the original id back, so "entries from upload X" shows them again and deleting
# the restore upload's entries can never take these with it by mistake.
# The ids and the original upload of each come from the restored copy (prod as of 19 Nov 2026 16:00 IST);
# FIXES below lists every id.
#
# When: after the restore upload has finished with 0 failed rows, and the post-upload counts match.
#
# How to run: set RESTORE_UPLOAD_IDS below to the id(s) of the restore upload(s) (several when the sheet was split), paste PART 1 into a normal (not sandbox)
# prod console and read the output. Paste PART 2 only if every line of PART 1 says OK. PART 2 runs in one transaction
# and rolls back on any unexpected count.
#
# update_all: a plain SQL UPDATE of one column, no callbacks or audits, the same as how the column looked originally.

# ---------------------------------------------------------------- PART 1: read-only checks
RESTORE_UPLOAD_IDS = [].freeze # <-- the import upload(s) that loaded the restore sheet(s), e.g. [6520, 6521].freeze

ENTITY_ID = 6349
FUND_ID = 319
Q3 = Date.new(2026, 7, 1)..Date.new(2026, 9, 30)

# Original upload id => [allocation run, entry ids]. The ranges are exact: every id in them is one of these entries.
FIXES = {
  6117 => [3332, [*32_398_177..32_398_356]],
  6229 => [3377, [*33_042_087..33_042_464, *33_042_825..33_042_932, *33_042_951..33_043_004]],
  6336 => [3377, [*33_042_465..33_042_824, *33_042_933..33_042_950, *33_043_005..33_043_040]]
}.freeze
EXPECTED_COUNTS = { 6117 => 180, 6229 => 540, 6336 => 414 }.freeze
TOTAL = 1_134
RESTORE_ROWS = 72_936

check = lambda do |label, actual, expected|
  puts "#{actual == expected ? 'OK      ' : 'MISMATCH'} #{label}: got #{actual.inspect}, expected #{expected.inspect}"
end

raise "Set RESTORE_UPLOAD_IDS first" if RESTORE_UPLOAD_IDS.empty?

restore_uploads = ImportUpload.where(id: RESTORE_UPLOAD_IDS, entity_id: ENTITY_ID)
check.call("restore uploads found in entity #{ENTITY_ID}", restore_uploads.count, RESTORE_UPLOAD_IDS.uniq.size)
check.call("restore uploads that are not AccountEntry imports", restore_uploads.where.not(import_type: "AccountEntry").pluck(:id), [])
check.call("restore uploads failed rows", restore_uploads.sum(:failed_row_count), 0)

restored = AccountEntry.where(entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, deleted_at: nil, import_upload_id: RESTORE_UPLOAD_IDS)
check.call("entries carrying a restore upload id", restored.count, RESTORE_ROWS)

check.call("ids listed per original upload", FIXES.transform_values { |(_, ids)| ids.size }, EXPECTED_COUNTS)
check.call("ids listed in total, no id twice", FIXES.values.flat_map(&:last).uniq.size, TOTAL)
check.call("original uploads present", ImportUpload.where(entity_id: ENTITY_ID, id: FIXES.keys).count, 3)

FIXES.each do |original_upload_id, (run_id, ids)|
  rows = AccountEntry.where(id: ids)
  check.call("upload #{original_upload_id}: entries found", rows.count, ids.size)
  check.call("upload #{original_upload_id}: of them restored, generated, run #{run_id}, fund #{FUND_ID}, Q3, not deleted",
             rows.where(import_upload_id: RESTORE_UPLOAD_IDS, generated: true, allocation_run_id: run_id,
                        entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, deleted_at: nil).count,
             ids.size)
end
nil

# ---------------------------------------------------------------- PART 2: the update (PROD WRITE)
# ActiveRecord::Base.transaction do
#   FIXES.each do |original_upload_id, (run_id, ids)|
#     updated = AccountEntry.where(id: ids, import_upload_id: RESTORE_UPLOAD_IDS, allocation_run_id: run_id, fund_id: FUND_ID)
#                           .update_all(import_upload_id: original_upload_id)
#     raise "Upload #{original_upload_id}: updated #{updated}, expected #{ids.size}. Rolled back." unless updated == ids.size
#   end
#
#   after = AccountEntry.where(id: FIXES.values.flat_map(&:last)).group(:import_upload_id).count
#   raise "After the update: #{after.inspect}, expected #{EXPECTED_COUNTS.inspect}. Rolled back." unless after == EXPECTED_COUNTS
#
#   left = AccountEntry.where(entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, deleted_at: nil, import_upload_id: RESTORE_UPLOAD_IDS).count
#   raise "Restore uploads now have #{left} entries, expected #{RESTORE_ROWS - TOTAL}. Rolled back." unless left == RESTORE_ROWS - TOTAL
#
#   puts "Put back the original import upload on #{TOTAL} entries: #{after.inspect}. The restore uploads keep #{left}."
# end
