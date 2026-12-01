# Fund 319 account entries restore: DELETE run 3544's entries
#
# !!! THIS WRITES TO PROD. It is for the team to review and run; the developer preparing it does not run it. !!!
#
# When: only after the import change is deployed, immediately before uploading
# the restore sheet(s). Run script/fund319_restore/1_precheck.rb first (in --sandbox); every check must be OK.
#
# Why delete_all (hard delete, no callbacks): it removes these rows exactly the way the allocation engine itself
# does at the start of every run (RunFormulas#delete_existing_primary_entries), so nothing else is touched.
#
# How to run: paste PART 1 into a normal (not sandbox) prod console and read the output. Paste PART 2 only if
# every line of PART 1 says OK. PART 2 runs in one transaction and rolls back on any unexpected count.

# ---------------------------------------------------------------- PART 1: read-only checks
ENTITY_ID = 6349
FUND_ID = 319
RUN_ID = 3544 # prod. For a local rehearsal set it to the local run that stands in for 3544.
Q3 = Date.new(2026, 7, 1)..Date.new(2026, 9, 30)
EXPECTED = 13_926

check = lambda do |label, actual, expected|
  puts "#{actual == expected ? 'OK      ' : 'MISMATCH'} #{label}: got #{actual.inspect}, expected #{expected.inspect}"
end

run_entries = AccountEntry.where(entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, allocation_run_id: RUN_ID)
q3 = AccountEntry.where(entity_id: ENTITY_ID, fund_id: FUND_ID, reporting_date: Q3, deleted_at: nil)

check.call("run #{RUN_ID} entries in Q3", run_entries.count, EXPECTED)
check.call("run #{RUN_ID} entries outside Q3 or fund 319", AccountEntry.where(allocation_run_id: RUN_ID).count - run_entries.count, 0)
check.call("run #{RUN_ID} entries soft-deleted", run_entries.where.not(deleted_at: nil).count, 0)
check.call("Q3 entries by allocation run", q3.group(:allocation_run_id).count.sort_by { |k, _| k.to_i }.to_h, { nil => 403, RUN_ID => EXPECTED })
# Nothing outside run 3544 may have a run-3544 entry as its parent, or it would point at a deleted row
check.call("other entries whose parent is a run-#{RUN_ID} entry",
           AccountEntry.where(parent_type: "AccountEntry", parent_id: run_entries.select(:id)).where("allocation_run_id IS NULL OR allocation_run_id <> ?", RUN_ID).count, 0)
check.call("fund 319 unfinished allocation runs", AllocationRun.unfinished.where(fund_id: FUND_ID).pluck(:id), [])
nil

# ---------------------------------------------------------------- PART 2: the delete (PROD WRITE)
# ActiveRecord::Base.transaction do
#   before = run_entries.count
#   raise "Expected #{EXPECTED} run-#{RUN_ID} entries, found #{before}. Nothing deleted." unless before == EXPECTED
#
#   deleted = run_entries.delete_all
#   raise "Deleted #{deleted}, expected #{EXPECTED}. Rolled back." unless deleted == EXPECTED
#
#   left = q3.group(:allocation_run_id).count
#   raise "Q3 after delete is #{left.inspect}, expected {nil => 403}. Rolled back." unless left == { nil => 403 }
#
#   puts "Deleted #{deleted} run-#{RUN_ID} entries. Q3 now holds only the 403 manual entries."
# end
