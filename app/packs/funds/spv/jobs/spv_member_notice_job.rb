# Tells an investor's contacts that they are in an SPV and what to do next. Safe to repeat: a contact who has the notice
# for this SPV is never told again, whether the job is retried or the investor has a second commitment.
# Worked examples H16, E26 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class SpvMemberNoticeJob < ApplicationJob
  queue_as :low

  def perform(capital_commitment_id)
    # Gone when the SPV was undone before this ran
    commitment = CapitalCommitment.find_by(id: capital_commitment_id)
    return unless commitment&.fund&.spv?

    # The investor's row is the lock: two commitments' jobs may run together. Emails are queued only after the commit
    DeferJobsToCommit.during do
      commitment.investor.with_lock { tell(commitment) }
    end
  end

  private

  def tell(commitment)
    told = already_told(commitment)
    commitment.investor.notification_users.uniq.each do |user|
      next if told.include?(user.id)

      SpvMemberNotifier.with(record: commitment, entity_id: commitment.entity_id).deliver(user)
    end
  end

  # Ids of the contacts told about any commitment of this investor in this SPV
  def already_told(commitment)
    mine = CapitalCommitment.where(fund_id: commitment.fund_id, investor_id: commitment.investor_id).pluck(:id)
    events = Noticed::Event.where(type: "SpvMemberNotifier", record_type: "CapitalCommitment", record_id: mine)
    Noticed::Notification.where(event_id: events.select(:id), recipient_type: "User").distinct.pluck(:recipient_id).to_set
  end
end
