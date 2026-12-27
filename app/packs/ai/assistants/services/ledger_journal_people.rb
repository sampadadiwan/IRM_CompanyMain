# frozen_string_literal: true

# Who prepared a list of ledger journals, and who may approve those that wait: read once for the whole list.
#
# The preparers are the ones the approval rule itself reads (WithApprovalMakers#preparer_ids): the preparer log, and whoever made the record. The
# change history alone was empty for journals made by the demo and by an import, and "prepared by" was too (Dec 27, 2026).
class LedgerJournalPeople
  # @param journals [Array<FundLedgerJournal>] of one fund
  def initialize(journals)
    @journals = journals
  end

  # @return [String, nil] "Meera Krishnan, Kabir Shah", in the order they prepared it
  def prepared_by(journal) = ids[journal.id].to_a.filter_map { |id| names[id] }.join(", ").presence

  # The people who could approve it now: the Approver role and edit access to the fund, and not one of its preparers
  # @return [Array<String>, nil] nil when it is not waiting, or belongs to a loan's period close, which approves its own
  def may_approve(journal)
    return if journal.approved? || LoanMadeRows.close_journal?(journal)

    approvers.reject { |user| ids[journal.id].to_a.include?(user.id) }.map(&:full_name).sort
  end

  private

  # journal id => user ids. Who made the record comes first, then the log, as the rule has it
  def ids
    @ids ||= begin
      list = @journals.map(&:id)
      made = Audited.audit_class.unscoped.where(auditable_type: "FundLedgerJournal", auditable_id: list, action: "create").select("auditable_id AS journal_id, user_id, 0 AS logged, version AS place")
      logged = ::ApprovalMaker.unscoped.where(approvable_type: "FundLedgerJournal", approvable_id: list).select("approvable_id AS journal_id, user_id, 1 AS logged, id AS place")
      # Both in one read
      found = ::ApprovalMaker.unscoped.from("(#{made.to_sql} UNION ALL #{logged.to_sql}) people").order("people.logged, people.place").pluck("people.journal_id", "people.user_id")
      found.select(&:last).group_by(&:first).transform_values { |rows| rows.map(&:last).uniq }
    end
  end

  # People who have left still prepared it
  def names = @names ||= ::User.with_deleted.where(id: ids.values.flatten.uniq).to_h { |person| [person.id, person.full_name] }

  # The firm's approvers who may edit the fund, in the same few queries whatever their number
  def approvers = @approvers ||= MakerCheckerNotices.approvers_with_access(@journals.first).to_a
end
