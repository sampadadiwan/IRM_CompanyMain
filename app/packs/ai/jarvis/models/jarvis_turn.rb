# frozen_string_literal: true

# One question-and-answer turn as the browser reports it (what Jarvis heard and said, and the timings). The text is
# client-reported and may be forged (design R6, D6): it affects review text only, never which lookups are linked.
class JarvisTurn < ApplicationRecord
  FIGURE_CHECKS = %w[ok mismatch none].freeze

  belongs_to :jarvis_session
  belongs_to :entity
  belongs_to :user

  attr_readonly :entity_id, :user_id, :jarvis_session_id

  validates :turn_seq, presence: true, uniqueness: { scope: :jarvis_session_id }
  validates :heard_text, length: { maximum: 2_000 }
  validates :spoken_text, length: { maximum: 4_000 }
  validates :first_word_ms, :total_ms, numericality: { only_integer: true, in: 0..120_000 }, allow_nil: true
  validates :figure_check, inclusion: { in: FIGURE_CHECKS }

  # D6 — the turn's lookups are the ones the SERVER ran for this session and turn number, never a list the browser sent
  # (E10)
  def lookups
    JarvisLookup.where(jarvis_session_id: jarvis_session_id, turn_seq: turn_seq)
  end
end
