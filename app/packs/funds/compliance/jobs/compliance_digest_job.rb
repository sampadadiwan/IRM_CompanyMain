# ⑨ Sends the daily digest to each owner, with only the funds that owner can see (X10) — nothing on a quiet day (E45).
# One-off notes are cleared once sent.
class ComplianceDigestJob < ApplicationJob
  queue_as :low

  def perform(entity_id, as_of)
    entity = Entity.find(entity_id)
    # X69: no digest for a firm without Compliance
    unless ComplianceAccess.entity_enabled?(entity)
      Rails.logger.info("[ComplianceDigestJob] entity #{entity_id}: Compliance is off — skipped")
      return
    end

    date = Date.parse(as_of.to_s)
    setup = ComplianceEntitySetup.for(entity)
    return if setup.last_digest_on && setup.last_digest_on >= date

    digest = ComplianceDigest.new(entity, date)
    ComplianceNotices.owners(entity).each do |user|
      mine = digest.for_user(user)
      ComplianceNotices.digest(entity, user, mine.summary, mine.lines, date) unless mine.empty?
    end
    setup.update!(last_digest_on: date, digest_notes: [])
  end
end
