# frozen_string_literal: true

# Notes what happened at one firm since the last look (add-jarvis-wow D60, card ①). Called every 15 minutes by
# JarvisBriefingSweepJob; also safe to call by hand and to call twice.
#
# Why a sweep and not model callbacks: an import of 5,000 payments would otherwise run 5,000 extra checks inside the import, two
# kinds are time-based and need a schedule anyway, and no business model gains a dependency on Jarvis.
#
# One firm = at most 8 queries: the firm's switches, one per kind, one for the keys already noted, the insert and the cursor.
#
# CURSOR (jarvis_house_rules.briefing_swept_at), for the payment and document kinds:
#   - normally the start of this run, minus an overlap (rows committed a moment after we looked are caught next time and are
#     dropped by the unique dedupe key, never doubled);
#   - when the run hit the 200 cap or a scan limit, the time it reached, so the next run continues from there (E409);
#   - never earlier than 7 days back, never moved backwards.
# It is written with update_column: the cursor is bookkeeping, not a change to the firm's rules, so it must not add a history
# entry nor bump updated_at (JarvisHouseRule.for_session compares that to a session's start).
class JarvisBriefingSweep
  FIRST_LOOK = 15.minutes
  OVERLAP = 1.minute

  # @param entity [Entity]
  # @param now [Time]
  # @return [Hash] { inserted: Integer, capped: Boolean }
  def self.call(entity, now: Time.current)
    new(entity, now).call
  end

  def initialize(entity, now)
    @entity = entity
    @now = now
  end

  def call
    @rule = JarvisHouseRule.find_by(entity_id: @entity.id)
    kinds = Array(@rule&.briefing_kinds) & JarvisBriefingKinds::ALL
    # E407 - a firm CapHive has not given Jarvis, or one that switched everything off, is never looked at
    return { inserted: 0, capped: false } if kinds.empty? || !@entity.permissions.enable_jarvis?

    from = [@rule.briefing_swept_at || (@now - FIRST_LOOK), @now - JarvisBriefingKinds::WINDOW].max
    found = kinds.map { |kind| JarvisBriefingKinds.rows(kind, entity: @entity, from:, now: @now, rule: @rule) }
    fresh = without_known(found.flat_map(&:rows)).sort_by { |row| row[:occurred_at] }
    capped = fresh.size > JarvisBriefingKinds::MAX_PER_RUN
    kept = fresh.first(JarvisBriefingKinds::MAX_PER_RUN)
    log_cap(fresh.size) if capped

    save(kept, next_cursor(from, kept, capped, found.filter_map(&:scanned_to)))
    { inserted: kept.size, capped: capped }
  end

  private

  # Rows whose dedupe key is already noted are dropped BEFORE the cap, so a long run of known rows can never fill the cap and
  # starve the new ones behind them
  def without_known(rows)
    return rows if rows.empty?

    known = JarvisBriefingEvent.where(entity_id: @entity.id, dedupe_key: rows.pluck(:dedupe_key)).pluck(:dedupe_key).to_set
    rows.reject { |row| known.include?(row[:dedupe_key]) }
  end

  # @return [Time] where the next run starts reading
  def next_cursor(from, kept, capped, scanned_to)
    stops = scanned_to.dup
    stops << kept.last[:occurred_at] if capped
    stop = stops.min
    # A stop that did not move past the old cursor (every kept row was old) still makes progress: those rows are now known
    stop ? [stop, from].max : @now - OVERLAP
  end

  def save(rows, cursor)
    JarvisBriefingEvent.transaction do
      # No unique_by: MySQL's insert_all refuses it and already skips duplicate keys; sqlite does the same by default. Keys known
      # beforehand are dropped in #without_known; this covers an overlapping run that wrote one in between.
      JarvisBriefingEvent.insert_all(rows.map { |row| row.merge(entity_id: @entity.id) }) if rows.any?
      @rule.update_column(:briefing_swept_at, cursor)
    end
  end

  def log_cap(count)
    Rails.logger.warn("JarvisBriefingSweep: entity #{@entity.id} has #{count} new events; noting #{JarvisBriefingKinds::MAX_PER_RUN}, " \
                      "the next run continues from the cursor")
  end
end
