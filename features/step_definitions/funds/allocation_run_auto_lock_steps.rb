# Steps for features/funds/ledger/allocation_run_auto_lock.feature (DailyMorningJob's auto-lock).

# A finished run on @fund, back-dated by `age` (created_at is what the auto-lock reads)
def auto_lock_run(age, locked:)
  @auto_lock_runs ||= {}
  run = WithValidationRules.skip do
    AllocationRun.create!(entity_id: @fund.entity_id, fund: @fund, user: @user, start_date: Date.new(2026, 1, 1),
                          end_date: Date.new(2026, 3, 31), status: "Success", run_allocations: true)
  end
  run.update_columns(created_at: age.ago, locked:)
  @auto_lock_runs[age] = run
end

def auto_lock_age(amount, unit)
  amount.to_i.public_send(unit)
end

Given('an unlocked allocation run created {string} hours ago') do |hours|
  auto_lock_run(auto_lock_age(hours, :hours), locked: false)
end

Given('a locked allocation run created {string} days ago') do |days|
  auto_lock_run(auto_lock_age(days, :days), locked: true)
end

When('the nightly DailyMorningJob runs') do
  DailyMorningJob.perform_now
end

Then('the allocation run created {string} hours ago should be locked') do |hours|
  expect(@auto_lock_runs.fetch(auto_lock_age(hours, :hours)).reload.locked).to be(true)
end

Then('the allocation run created {string} hours ago should be unlocked') do |hours|
  expect(@auto_lock_runs.fetch(auto_lock_age(hours, :hours)).reload.locked).to be(false)
end

Then('the allocation run created {string} days ago should be locked') do |days|
  expect(@auto_lock_runs.fetch(auto_lock_age(days, :days)).reload.locked).to be(true)
end
