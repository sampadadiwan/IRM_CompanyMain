# Holds back every Active Job enqueued inside a block until the database transaction(s) open at that
# point commit - and drops them if they roll back - without switching Rails'
# enqueue_after_transaction_commit on for the whole app (that changes enqueue timing everywhere and
# deserves its own change).
#
#   DeferJobsToCommit.during do
#     ActiveRecord::Base.transaction { ... }   # jobs queued in here go to Sidekiq only after COMMIT
#   end
#
# Why: a long transaction (InvestorOnboard's is ~4 s) lets Sidekiq pick up a job queued inside it before
# the rows it names are committed. Plain jobs fail with RecordNotFound and retry, but Noticed::EventJob
# is *discarded* on ActiveJob::DeserializationError, so a workflow notification was lost for good.
#
# It works through Rails' own mechanism: ActiveJob::EnqueueAfterTransactionCommit#raw_enqueue defers the
# enqueue to ActiveRecord.after_all_transactions_commit whenever the job class answers true to
# enqueue_after_transaction_commit - here, while the flag is set on this thread/fiber. Outside a
# transaction the job is enqueued at once, as before. Covers gem jobs too (Noticed::EventJob inherits
# from ActiveJob::Base). A job class that sets enqueue_after_transaction_commit itself keeps its own value.
module DeferJobsToCommit
  KEY = :defer_jobs_to_commit

  def self.during
    previous = ActiveSupport::IsolatedExecutionState[KEY]
    ActiveSupport::IsolatedExecutionState[KEY] = true
    yield
  ensure
    ActiveSupport::IsolatedExecutionState[KEY] = previous
  end

  def self.active?
    ActiveSupport::IsolatedExecutionState[KEY] == true
  end

  module EnqueueAfterCommit
    def enqueue_after_transaction_commit
      super || DeferJobsToCommit.active?
    end
  end
end

ActiveSupport.on_load(:active_job) do
  ActiveJob::Base.singleton_class.prepend(DeferJobsToCommit::EnqueueAfterCommit)
end
