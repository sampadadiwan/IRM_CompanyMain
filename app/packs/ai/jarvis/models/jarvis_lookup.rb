# frozen_string_literal: true

# One read Jarvis ran for a user: which tool, a short summary of the filters, the outcome. Written by the server while
# it runs the tool, so a forged browser report can lie about words but never about what was read (design D6).
# Never holds rows, only the figures the answer carried (for the spoken-figure check).
class JarvisLookup < ApplicationRecord
  OUTCOMES = %w[ok refused error].freeze
  # Enough for the totals and every amount of a 50-row table (it was 100: a correct figure from row 60 read as a mismatch)
  MAX_FIGURES = 600
  # CFO review B4 — what Jarvis DID on screen (a table, chart, tiles, deck, evidence card, opening a record, ringing a thing) is recorded
  # in this table too, so a made-up "I've plotted it" can be audited against a row. These are not reads: they never take a slot from the
  # session's limits and are left out of the evidence card, the "Lookups" counts and the refused-or-failed flag.
  SCREEN_ACTIONS = %w[show_table show_chart show_kpis build_deck explain_last_answer navigate_to highlight].freeze
  scope :reads, -> { where.not(tool_name: SCREEN_ACTIONS) }

  belongs_to :jarvis_session
  belongs_to :entity
  belongs_to :user

  attr_readonly :entity_id, :user_id, :jarvis_session_id

  validates :call_ref, presence: true, length: { maximum: 64 }, uniqueness: { scope: :jarvis_session_id }
  validates :tool_name, presence: true, length: { maximum: 80 }
  validates :args_summary, length: { maximum: 255 }
  validates :outcome, inclusion: { in: OUTCOMES }
  validates :reason, length: { maximum: 60 }
  validates :turn_seq, presence: true
  validate :figures_are_few

  def screen_action? = SCREEN_ACTIONS.include?(tool_name)

  private

  def figures_are_few
    errors.add(:figures, "can hold at most #{MAX_FIGURES} numbers") if figures.is_a?(Array) && figures.size > MAX_FIGURES
  end
end
