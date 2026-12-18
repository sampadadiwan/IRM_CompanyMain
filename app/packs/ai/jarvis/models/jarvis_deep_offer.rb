# frozen_string_literal: true

# An offer to "dig deeper", shown on the panel and spoken by Jarvis (owner decision 2026-12-18, design "Decided by the owner"): the
# question, what the dive would look at, and who may say yes. Nothing starts until the user clicks Dig deeper or says yes; a spoken yes
# arrives as the tool call approve_deep_dive(offer_id) and is checked against the OPEN offer here, so a stray yes with no offer does
# nothing. An offer lapses after 2 minutes. Read-only work, so a spoken yes is enough (no passkey).
class JarvisDeepOffer < ApplicationRecord
  STATUSES = %w[offered approved declined expired].freeze
  TTL = 2.minutes
  # The words Jarvis says and the card shows
  PROMPT = "Shall I dig deeper? It takes about a minute."
  NOTHING_TO_APPROVE = "There is nothing to approve right now."
  EXPIRED = "That offer has lapsed. Ask again and I will offer it again."

  belongs_to :entity
  belongs_to :user
  belongs_to :jarvis_session

  attr_readonly :entity_id, :user_id, :jarvis_session_id

  validates :status, inclusion: { in: STATUSES }
  validates :question, presence: true, length: { maximum: SupportAssistantLimits::MAX_QUESTION_LENGTH }

  scope :open_now, -> { where(status: "offered", expires_at: Time.current..) }

  # @return [JarvisDeepOffer] a new open offer; any older open offer of the same session is withdrawn (one open offer at a time)
  def self.open_for!(session:, turn_seq:, text:, route:, page_ref: nil)
    where(jarvis_session_id: session.id, status: "offered").update_all(status: "expired")
    create!(entity_id: session.entity_id, user_id: session.user_id, jarvis_session: session, turn_seq: turn_seq, question: text.to_s.squish,
            question_type: route.type, route_source: route.source, playbook: route.playbook, page_ref: page_ref, expires_at: TTL.from_now)
  end

  # @return [JarvisDeepOffer, nil] the session's one open offer
  def self.open_in(session) = open_now.where(jarvis_session_id: session.id).order(:id).last

  def open? = status == "offered" && expires_at > Time.current

  # Says yes: starts the run. Idempotent: a second yes on an approved offer returns the same run. Under the offer's lock so a click
  # and a spoken yes together make one run.
  #
  # @return [JarvisDeepRun, JarvisDeepRun::Refusal, Symbol] the run, why not, or :expired / :closed
  def approve!
    result = nil
    created = false
    with_lock do
      next result = JarvisDeepRun.find(jarvis_deep_run_id) if status == "approved" && jarvis_deep_run_id
      next result = :closed unless status == "offered"
      next result = expire! && :expired unless open?

      result = JarvisDeepRun.start!(user: user, session: jarvis_session, turn_seq: turn_seq, text: question, source: route_source,
                                    playbook: playbook, page_ref: page_ref, offer: self, enqueue: false)
      next unless result.is_a?(JarvisDeepRun)

      update!(status: "approved", jarvis_deep_run_id: result.id)
      created = true
    end
    # Queued only now that the run and the approval are committed
    JarvisDeepRun.enqueue!(result) if created
    result
  end

  def decline!
    with_lock { update!(status: "declined") if status == "offered" }
  end

  def expire!
    update!(status: "expired")
  end
end
