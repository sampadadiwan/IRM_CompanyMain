# ④ ① The one place that decides who is told what about the fund ledger (design "Notifications"). Internal only:
# recipients are always users of the record's own firm, never investors or advisors. Every notice is an email + a
# bell row (FundLedgerNotifier), sent only after the change commits (callers call these after their transaction).
#   journal_submitted — approvers with edit access to the fund, tagged FundAccounting, who did not prepare it (H11)
#   journals_imported — the same approvers, once per Excel import (H26)
#   journal_approved / journal_rejected — the journal's preparers who still have access (H12, E26)
#   switched_on / switched_off — FundAccounting-tagged users who can see the fund (H5)
# Recipient helpers are reused from maker–checker (MakerCheckerNotices), so access is decided the same way.
# Worked examples H5, H11, H12, E26 — openspec/changes/fund-ledger-derived/business-rules.md
module FundLedgerNotices
  TAG = FinancialStatementUnlockGuard::RECIPIENT_TAG

  module_function

  # H11: Ravi (approver, FundAccounting) is told; Kiran (approver without the tag) and the preparers are not
  def journal_submitted(journal, actor)
    preparers = journal.preparer_ids
    recipients = MakerCheckerNotices.approvers_with_access(journal)
                                    .select { |user| tagged?(user) }
                                    .reject { |user| preparers.include?(user.id) }
    amount = FundLedgerFormat.money(journal.size_cents, journal.fund.currency)
    deliver(recipients, journal, "journal_submitted",
            "#{journal} (#{journal.fund.name}, #{amount}) is waiting for your approval", actor:)
  end

  # H26: an Excel import submits many journals at once — the same approvers as H11 hear once, with the count and a link
  # to the upload's journals, not once per journal
  def journals_imported(journals, actor, import_upload)
    return 0 if journals.empty?

    first = journals.first
    preparers = journals.flat_map(&:preparer_ids).uniq
    recipients = MakerCheckerNotices.approvers_with_access(first)
                                    .select { |user| tagged?(user) && user.entity_id == first.entity_id }
                                    .reject { |user| preparers.include?(user.id) }
    message = "#{journals.size} #{(journals.size == 1 ? FundLedgerTerms.t(:journal) : FundLedgerTerms.t(:journals)).downcase} imported by #{actor&.full_name} for #{first.fund.name} " \
              "#{journals.size == 1 ? 'is' : 'are'} waiting for your approval"
    recipients.each do |user|
      FundLedgerNotifier.with(record: user, entity_id: first.entity_id, kind: "journals_imported", message:, fund_id: first.fund_id,
                              import_upload_id: import_upload.id, actor_id: actor&.id).deliver(user)
    end
    recipients.size
  end

  # H12 / E26: the decision goes back to whoever prepared it
  def journal_decided(journal, actor, approved:)
    recipients = MakerCheckerNotices.preparers_with_access(journal).reject { |user| user.id == actor&.id }
    message = if approved
                "#{journal} (#{journal.fund.name}) was approved by #{actor&.full_name}"
              else
                "#{journal} (#{journal.fund.name}) was rejected by #{actor&.full_name}: #{journal.rejection_reason}"
              end
    deliver(recipients, journal, approved ? "journal_approved" : "journal_rejected", message, actor:)
  end

  # H5: the fund's accounting team hears about every switch on / off
  def switched(setting, actor, on:)
    fund = setting.fund
    recipients = FinancialStatementUnlockGuard.recipients(fund).select { |user| tagged?(user) }.reject { |user| user.id == actor&.id }
    message = if on
                "The fund ledger for #{fund.name} was switched on by #{actor&.full_name}, from " \
                  "#{I18n.l(setting.go_live_date, format: :email, locale: :en)}"
              else
                "The fund ledger for #{fund.name} was switched off by #{actor&.full_name}"
              end
    recipients.each do |user|
      FundLedgerNotifier.with(record: user, entity_id: fund.entity_id, kind: on ? "switched_on" : "switched_off",
                              message:, fund_id: fund.id, actor_id: actor&.id).deliver(user)
    end
    recipients.size
  end

  # Review #8: the exact tag, not a substring ("NotFundAccounting" is not FundAccounting)
  def tagged?(user)
    user.tag_list.to_s.split(/\s*,\s*/).include?(TAG)
  end

  def deliver(users, journal, kind, message, actor: nil)
    users.each do |user|
      # Only the journal's own firm (recipients are built that way; checked again here)
      next unless user.entity_id == journal.entity_id

      FundLedgerNotifier.with(record: user, entity_id: journal.entity_id, kind:, message:, fund_id: journal.fund_id,
                              journal_id: journal.id, actor_id: actor&.id).deliver(user)
    end
    users.size
  end
end
