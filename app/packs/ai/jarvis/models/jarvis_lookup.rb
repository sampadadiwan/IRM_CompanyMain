# frozen_string_literal: true

# One read Jarvis ran for a user: which tool, a short summary of the filters, the outcome. Written by the server while
# it runs the tool, so a forged browser report can lie about words but never about what was read (design D6).
# Never holds rows, only the figures the answer carried (for the spoken-figure check).
class JarvisLookup < ApplicationRecord
  OUTCOMES = %w[ok refused error].freeze
  MAX_FIGURES = 100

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

  private

  def figures_are_few
    errors.add(:figures, "can hold at most #{MAX_FIGURES} numbers") if figures.is_a?(Array) && figures.size > MAX_FIGURES
  end
end
