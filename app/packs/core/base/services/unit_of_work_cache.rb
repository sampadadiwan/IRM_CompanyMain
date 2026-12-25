# A memo for lookups that repeat per record within ONE request or ONE job, and nowhere else.
#
# Bulk paths save hundreds of records in one go (CapitalCallJob creates a remittance per commitment,
# imports save a row at a time). Each save re-read the same reference data:
#  - ValidationRuleEvaluator#resolve_active_rules: the entity's rules for the model - 3 queries a save
#  - WithCustomField#setup_form_type: the entity's form type for the model - 1 query a save (every time
#    when the entity has none, since `form_type ||=` stays nil)
# ApplicationJob and ApplicationController switch this on around each job / action; the readers wrap
# their query in UnitOfWorkCache.memo. Outside a job or request (console, test steps) memo just runs the
# block, exactly as before.
#
# Freshness:
#  - In this process: the models these answers come from clear their namespace on every save / destroy
#    (after_save, not after_commit, so a rule or form type created earlier in the same transaction is
#    seen at once) and on rollback (so a rolled-back row is never served).
#  - In other processes (an admin disabling a rule while a 2,000-remittance job runs): every answer
#    expires TTL seconds after it was read, so such an edit takes effect within TTL, not at the end of
#    the job. Bulk saves still read each answer about once per TTL instead of once per record.
#  - Writes that skip callbacks (update_all / delete_all) on those tables are also picked up within TTL;
#    none of the rule / form type screens write that way.
#
#   UnitOfWorkCache.around { perform }                                   # ApplicationJob / ApplicationController
#   UnitOfWorkCache.memo(:validation_rules, entity_id, "CapitalRemittance") { ... }
#   UnitOfWorkCache.clear(:validation_rules)                             # ValidationRule after_save
module UnitOfWorkCache
  KEY = :unit_of_work_cache
  # Seconds an answer is reused for - bounds how stale an edit made by another process can be
  TTL = 10

  # Run the block with the cache on (re-entrant: a job performed inline inside a request shares it)
  def self.around
    outer = ActiveSupport::IsolatedExecutionState[KEY]
    ActiveSupport::IsolatedExecutionState[KEY] = outer || {}
    yield
  ensure
    ActiveSupport::IsolatedExecutionState[KEY] = outer
  end

  # The cached value for [namespace, *key], computing it once; without an active cache, the block's value
  # ttl: seconds to reuse it for, for a read that is too slow to repeat every TTL seconds
  def self.memo(namespace, *key, ttl: TTL)
    cache = ActiveSupport::IsolatedExecutionState[KEY]
    return yield unless cache

    # Stored as [value, expiry] so nil answers (no form type) are cached too, and expire like the rest
    full_key = [namespace, *key]
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    value, expires_at = cache[full_key]
    return value if expires_at && now < expires_at

    value = yield
    cache[full_key] = [value, now + ttl]
    value
  end

  # Forget every answer in a namespace (the source data changed)
  def self.clear(namespace)
    ActiveSupport::IsolatedExecutionState[KEY]&.delete_if { |key, _| key.first == namespace }
  end
end
