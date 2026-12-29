# frozen_string_literal: true

# One deep investigation ("slow brain") for a user: the question, which model answered it, how it ended (add-jarvis-slow-brain ④).
# The record behind limits (today's count, one running), the progress card, Ready answers and the audit. Holds the checked parts of
# the answer (spoken text, key points, key figures) once phase 5 writes them; the full answer lives in the user's Support Assistant
# conversation (agent_chat_message_id).
#
# Statuses move one way only (TRANSITIONS); a finished run never runs again, which is also what makes a duplicate job delivery a no-op.
class JarvisDeepRun < ApplicationRecord
  STATUSES = %w[queued running done failed cancelled].freeze
  TRANSITIONS = {
    "queued" => %w[running failed cancelled],
    "running" => %w[done failed cancelled],
    "done" => [],
    "failed" => [],
    "cancelled" => []
  }.freeze
  # Fixed keys only, never error text (lld Error Mapping)
  FAILURES = %w[not_available timed_out model_error refused lost crashed no_model not_found].freeze
  # REVIEW: a Jarvis review (docs/modules/ai/jarvis/jarvis_reviews_design.md): a server-built evidence pack, one tool-less Gemini Flash call
  PROFILES = %w[full quick review].freeze
  # A finished run stays in Ready answers this long
  READY_FOR = 7.days
  READY_MAX = 20

  # Raised inside a run when the user cancelled it (the Cancel button, or "stop" by voice)
  class Cancelled < StandardError; end
  class InvalidTransition < StandardError; end

  # key: no_model / running / deep_limit / question_limit / not_available; message: the words the card shows and Jarvis says
  Refusal = Struct.new(:key, :message)

  belongs_to :entity
  belongs_to :user
  belongs_to :jarvis_session
  belongs_to :jarvis_deep_offer, optional: true

  attr_readonly :entity_id, :user_id, :jarvis_session_id, :request_id

  validates :status, inclusion: { in: STATUSES }
  validates :profile, inclusion: { in: PROFILES }
  validates :question_type, inclusion: { in: %w[A B C] }
  validates :question, presence: true, length: { maximum: SupportAssistantLimits::MAX_QUESTION_LENGTH }
  validates :failure, inclusion: { in: FAILURES }, allow_nil: true
  validates :model, :request_id, presence: true

  scope :active, -> { where(status: %w[queued running]) }

  # What counts against the day's deep-answer limit: every run created today, except one cancelled before any model call started
  # (it cost the firm nothing, owner decision 2026-12-18)
  scope :counted_today, lambda {
    where(created_at: Time.zone.today.all_day).where("jarvis_deep_runs.status <> 'cancelled' OR jarvis_deep_runs.model_started_at IS NOT NULL")
  }

  # @param user [User]
  # @param agent [SupportAgent, nil] the firm's Support Assistant when the caller already holds it (saves a query)
  # @return [Boolean] whether the user's front door and Support Assistant gate let a deep answer be offered at all
  def self.available_for?(user, agent = support_agent_for(user))
    return false unless %w[both jarvis].include?(user.entity&.entity_setting&.jarvis_front_door)
    # Jarvis X4 — never under "Login as", where the Support Assistant itself is now allowed
    return false unless AiSelfGpUser.allowed?(user)

    agent.present? && SupportAgentPolicy.new(user, agent).support_assistant?
  end

  # @return [SupportAgent, nil] the firm's enabled Customer Support agent (the Support Assistant)
  def self.support_agent_for(user)
    SupportAgent.find_by(entity_id: user.entity_id, agent_type: "CustomerSupportAgent", enabled: true)
  end

  # The checks of a start, in the order the design's flow lists them. Cheap: no run is created.
  #
  # @return [Refusal, nil]
  def self.refusal_for(user, profile: :full)
    agent = support_agent_for(user)
    return Refusal.new(:not_available, NOT_AVAILABLE) unless available_for?(user, agent)
    unless JarvisSlowBrainModel.for(user.entity, profile: profile)
      # A review has one model only, so "no model" for it means the firm has no Gemini key, whatever other keys it holds
      return Refusal.new(:no_model, profile.to_s == "review" ? NO_REVIEW_MODEL : NO_MODEL)
    end

    key = JarvisDeepLimits.check(user, agent)
    key && Refusal.new(key, JarvisDeepLimits.message(key, user.entity))
  end

  NOT_AVAILABLE = "Deep answers are not available for your firm."
  NO_MODEL = "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings."
  NO_REVIEW_MODEL = "Reviews need the firm's Gemini key."

  # Creates a queued run and enqueues it, or says why not. Checks, the new row and the question count happen under the user's row
  # lock, so two starts at once cannot both pass at 19 of 20 or both be "the first running". No model call is made here.
  #
  # @param enqueue [Boolean] false when the caller holds its own transaction and queues the job itself (enqueue!)
  # @return [JarvisDeepRun, Refusal]
  def self.start!(user:, session:, turn_seq:, text:, source:, type: "C", playbook: nil, page_ref: nil, profile: :full, offer: nil, enqueue: true)
    run = nil
    refusal = nil
    user.with_lock do
      refusal = refusal_for(user, profile: profile)
      next if refusal

      run = create!(entity_id: user.entity_id, user_id: user.id, jarvis_session: session, turn_seq: turn_seq, question: text.to_s.squish,
                    question_type: type, route_source: source, playbook: playbook, profile: profile.to_s, quick: false,
                    model: JarvisSlowBrainModel.for(user.entity, profile: profile), request_id: SecureRandom.uuid,
                    page_ref: page_ref, jarvis_deep_offer: offer)
      SupportAssistantLimits.count_question(user, support_agent_for(user))
    end
    return refusal if refusal

    enqueue!(run) if enqueue
    run
  end

  # Queues the run and its 30 second timer. Only after the row is committed: a caller that holds its own transaction (the offer's
  # approval) starts with enqueue: false and calls this once that transaction is over.
  def self.enqueue!(run)
    JarvisDeepRunJob.perform_later(run.id)
    JarvisDeepRunTimerJob.set(wait: JarvisDeepRunTimerJob::QUICK_MARK).perform_later(run.id)
  end

  # @param user [User]
  # @return [ActiveRecord::Relation] answers the user has not opened: finished after the 30 second mark, newest first, at most 20
  def self.ready_for(user)
    where(user_id: user.id, delivered_at: nil, quick: false, status: %w[done failed])
      .where(finished_at: READY_FOR.ago..).order(finished_at: :desc).limit(READY_MAX)
  end

  # @param user [User]
  # @return [Integer] how many answers wait for the user (the launcher badge): one indexed COUNT, no row loaded. Not capped at READY_MAX:
  #   the badge says how many are waiting, the list shows the newest 20.
  # Answers that are ready: a failed run is still listed (with why), but the badge and "N answers ready" count only the
  # finished ones. Counting failures read as "2 ready" over two "Not finished" rows (owner, 2026-12-20)
  def self.ready_count_for(user)
    where(user_id: user.id, delivered_at: nil, quick: false, status: "done").where(finished_at: READY_FOR.ago..).count
  end

  # Moves the run along one allowed edge. Under the row lock so two writers cannot both win a transition.
  #
  # @param to [String]
  # @param attributes [Hash] written with the status in the same update
  # @return [self]
  # @raise [InvalidTransition]
  def transition!(to, **attributes)
    with_lock do
      raise InvalidTransition, "#{status} -> #{to}" unless TRANSITIONS.fetch(status).include?(to.to_s)

      update!(status: to.to_s, **attributes)
    end
    self
  end

  # queued -> running; false when another job already claimed it (a duplicate delivery, E344)
  def claim!
    with_lock do
      next false unless status == "queued"

      update!(status: "running", started_at: Time.current)
      true
    end
  end

  # Marks the answer as delivered (opened by the user); idempotent
  def deliver!
    self.class.where(id: id, delivered_at: nil).update_all(delivered_at: Time.current)
  end

  # @return [Boolean] the Cancel button or "stop" asked for this run to end
  # A poll by design: the job reads it before each step and once at the end (the Cancel button can arrive at any moment), so the same
  # statement repeats; Prosopite is a development/test gem, asked only when loaded
  def cancel_requested?
    read = -> { self.class.exists?(id: id, cancel_requested: true) }
    defined?(Prosopite) ? Prosopite.pause(&read) : read.call
  end

  # @return [Boolean] a Jarvis review (a server-built pack and one Flash call), not a deep answer
  def review? = profile == "review"

  # @return [Boolean] a review run that writes a note or summary from the sitting (not a review of one record)
  def note? = review? && page_ref.to_h.stringify_keys["review"].to_h.stringify_keys["kind"] == "note"

  # @return [Hash, nil] the stored review (facts, flags, sections, questions, next steps, spoken) of a finished review run
  def review = (key_figures if review? && key_figures.is_a?(Hash))

  # @return [Boolean] true while the run can still be cancelled
  def cancellable? = %w[queued running].include?(status)

  # @return [Boolean] a model call has started, so the run cost the firm money (it still counts against the limit if cancelled)
  def model_started? = model_started_at.present?

  # Asks the run to stop: the job sees the flag between steps and aborts. A queued run that no job has claimed is cancelled at once.
  #
  # @return [Boolean] false when the run had already finished
  def request_cancel!
    return false unless cancellable?

    self.class.where(id: id).update_all(cancel_requested: true)
    reload
    finish_cancelled! if status == "queued"
    true
  end

  # Ends the run as cancelled (nothing saved). A run cancelled before a model call began is handed back to the question count.
  def finish_cancelled!
    transition!("cancelled", finished_at: Time.current)
    SupportAssistantLimits.uncount_question(user, JarvisDeepRun.support_agent_for(user)) unless model_started?
  rescue InvalidTransition
    nil
  end

  # @return [Integer] seconds the run has been going (0 before it starts)
  def elapsed_seconds
    return 0 unless started_at

    ((finished_at || Time.current) - started_at).to_i
  end
end
