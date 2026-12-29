require_relative "support/rm_cleanup"

# Step 2 of docs/rm_removal_plan.md. Run once per site (India and the US are independent), after the first release is live
# and before the second one.
#
#   bundle exec rake rm:cleanup             # dry run: lists what would change
#   EXECUTE=1 bundle exec rake rm:cleanup   # closes the RMs' contact links, then removes their RM role. Refused while an
#                                           # RM's interest for a named client is unsettled
namespace :rm do
  desc "List (and with EXECUTE=1 clean up) the existing relationship managers"
  task cleanup: :environment do
    RmCleanup.new(execute: ENV["EXECUTE"] == "1").run
  rescue RmCleanup::Blocked => e
    # A message and a failed exit, not a stack trace
    abort e.message
  end
end
