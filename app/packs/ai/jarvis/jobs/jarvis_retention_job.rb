# frozen_string_literal: true

# Daily clean-up of Jarvis review records, each firm by its own retention (design D9, E12, E20): turns and lookups older
# than the firm's jarvis_retention_days (default 90) are deleted, then sessions left with neither. By date: everything
# before the start of the day that many days ago.
#
# The firms to visit are those that have a session; their retention days are read in one query. Deletes run in id batches
# (jarvis_lookups and jarvis_turns grow with use) and are safe to repeat.
#
# @see openspec/changes/add-jarvis-voice-spike/design.md (card ⑦), lld.md (Queries and Indexes › Retention)
class JarvisRetentionJob < ApplicationJob
  queue_as :low

  BATCH = 1_000

  def perform
    purge_briefing_events
    days = retention_days_by_firm
    days.each do |entity_id, retention|
      cutoff = retention.days.ago.beginning_of_day
      purge(JarvisLookup.where(entity_id:, created_at: ...cutoff))
      purge(JarvisTurn.where(entity_id:, created_at: ...cutoff))
      # add-jarvis-wow E422 — IC decks follow the firm's retention too (before the sessions they point at)
      purge(JarvisDeck.where(entity_id:, created_at: ...cutoff))
      # add-jarvis-slow-brain E379 — deep runs (question, spoken script, key points, figures) and their offers follow the firm's retention too;
      # the cited figures on support_assistant_reads live and die with that table's own 90 days
      purge(JarvisDeepOffer.where(entity_id:, created_at: ...cutoff))
      purge(JarvisDeepRun.where(entity_id:, created_at: ...cutoff))
      purge(empty_old_sessions(entity_id, cutoff))
    end
  end

  private

  # add-jarvis-wow E410 — briefing events live 7 days whatever the firm's retention (they are pointers, not review records), so
  # one delete across firms, in batches, on the (entity_id, occurred_at) index
  def purge_briefing_events
    purge(JarvisBriefingEvent.where(occurred_at: ...JarvisBriefingEvent::RETENTION.ago))
  end

  # @return [Hash{Integer => Integer}] entity id => retention days, the default where the firm has no setting
  def retention_days_by_firm
    entity_ids = JarvisSession.distinct.pluck(:entity_id)
    set = EntitySetting.where(entity_id: entity_ids).pluck(:entity_id, :jarvis_retention_days).to_h
    entity_ids.index_with { |id| set[id] || JarvisLimits::DEFAULTS[:retention_days] }
  end

  # Sessions of the firm older than the cutoff that have no turn or lookup left (an open session is never that old)
  def empty_old_sessions(entity_id, cutoff)
    JarvisSession.where(entity_id:, created_at: ...cutoff)
                 .where.not(id: JarvisTurn.select(:jarvis_session_id))
                 .where.not(id: JarvisLookup.select(:jarvis_session_id))
                 .where.not(id: JarvisDeck.select(:jarvis_session_id))
                 .where.not(id: JarvisDeepRun.select(:jarvis_session_id))
                 .where.not(id: JarvisDeepOffer.select(:jarvis_session_id))
  end

  def purge(relation)
    relation.in_batches(of: BATCH).delete_all
  end
end
