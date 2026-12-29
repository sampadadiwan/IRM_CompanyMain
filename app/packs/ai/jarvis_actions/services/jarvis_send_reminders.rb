# frozen_string_literal: true

# Sends the reminders already drafted in the Outbox, as its Approve button does: the same checks, limits, second approver and record
# (AgentOutboxProposal, AgentOutboxConfirm). The plan's passkey stands for the Outbox's own. All of the batch or none of it.
class JarvisSendReminders < JarvisAction
  KEY = "send_reminders"
  LABEL = "Send reminders from the Outbox"
  ABOUT = "sends a batch of reminders ALREADY drafted in the Outbox, as part of a bigger request. For reminders alone use propose_outbox_decision."
  FIELDS = [Field.new(name: "batch_ref", type: "line", label: "Batch", about: "the batch, like OB-7K2Q", required: true)].freeze
  SCREEN = "the Outbox"

  def self.risk = "emails investors"
  def self.emails_investors? = true

  def problem
    return "The Outbox is not available to you." unless AgentOutboxMessagePolicy.new(user, AgentOutboxMessage).index? && AiSelfGpUser.allowed?(user)
    return "No reminder is waiting in batch #{batch_ref}." if drafts.empty?
    return "#{drafts.size} reminders are too many for one step. Send them from #{SCREEN} in smaller groups." if drafts.size > AgentOutboxProposal::MAX_ITEMS
    return "Only #{sends_left} more reminders can be sent today. Send fewer from #{SCREEN}." if drafts.size > sends_left

    # Read again now: one that no longer applies (paid since) is withdrawn, as opening the batch does
    trial { proposal.then { |asked| asked.refusal || withdrawn_words(asked.withdrawn) } }
  end

  def preview
    { "icon" => "mail-forward", "tone" => "amber", "title" => "Send #{count_of(drafts.size, 'reminder')} from the Outbox", "desc" => "#{names(drafts.map { |draft| draft.investor.investor_name }.uniq)}. An email can't be taken back.",
      "notes" => ["Read the messages in the Outbox first, batch #{batch_ref}."], "sources" => [source("batch #{batch_ref}", LOOKED_UP)] }
  end

  def apply
    asked = proposal
    raise Failed, asked.refusal unless asked.ok?
    raise Failed, withdrawn_words(asked.withdrawn) if asked.withdrawn.any?

    result = AgentOutboxConfirm.call(approval: asked.approval, user:, confirmation: ApprovalConfirmation::Result.new(confirmed: true, how: "passkey"))
    raise Failed, result.refusal unless result.ok?
    # Saved together or not at all: one left out is not what was approved
    raise Failed, "#{result.sentence} No reminder was sent." if result.skipped.any?

    asked.approval
  end

  # What each message says, and to whom
  def figures = { "drafts" => AgentOutboxFingerprint.batch(drafts).to_a.sort }

  def subject = "Batch:#{batch_ref}"

  private

  def batch_ref = inputs["batch_ref"].upcase

  def withdrawn_words(list) = ("#{names(list.map { |draft| draft.investor.investor_name })} no longer #{list.one? ? 'needs' : 'need'} a reminder. Open batch #{batch_ref} in the Outbox to drop #{list.one? ? 'it' : 'them'}, then ask again." if list.any?)

  # Not the ones someone chose to hold
  def drafts = @drafts ||= Pundit.policy_scope!(user, AgentOutboxMessage).for_batch(batch_ref).live.where(status: "pending").includes(:investor, :fund).order(:id).to_a

  def sends_left = AgentOutboxLimits.sends_left(user.entity)

  def proposal = AgentOutboxProposal.call(user:, send_ids: drafts.map(&:id), source: "jarvis")
end
