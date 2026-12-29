# frozen_string_literal: true

# Who approved a capital call or a distribution, and when, with every time approval was given or taken back (who_approved).
#
# From the record's own change history, kept to the rows the user's firm owns (AuditPolicy::Scope#resolve_owned): an investor who can open a fund's call
# never reads the fund's history. The day is when it was approved in CapHive, which for a call entered afterwards is not the day the call was made.
class FundApprovalHistory
  include CallReview::Formatting

  # The changes to approval are few; the rest of a record's history is not read
  MAX_CHANGES = 20

  # @param record [CapitalCall, CapitalDistribution] already found in the user's scope
  def initialize(user, record)
    @user = user
    @record = record
  end

  # @return [Hash]
  def call
    { record: @record.try(:title) || @record.name, fund: @record.fund.name, approved: @record.approved ? true : false,
      approved_by: (person(@record.approved_by_user_id) if @record.approved), approved_on: (date(given.first&.created_at) if @record.approved),
      steps: changes.map { |audit| step(audit) }, note:, view_link: "/#{@record.model_name.route_key}/#{@record.id}" }.compact
  end

  private

  # Newest first
  def changes
    @changes ||= begin
      own = AuditPolicy::Scope.new(@user, ::Audited::Audit.where(auditable_type: @record.class.name, auditable_id: @record.id)).resolve_owned
      own.where("audited_changes LIKE ?", '%approved%').unscope(:order).order(id: :desc).limit(MAX_CHANGES).select { |audit| turned(audit) }
    end
  end

  # What the change did to approval: true given, false taken back, nil neither (a new record that is simply not approved yet)
  def turned(audit)
    value = audit.audited_changes["approved"]
    return value.last ? "approved" : "approval taken back" if value.is_a?(Array)

    "approved" if value
  end

  def given = changes.select { |audit| turned(audit) == "approved" }

  def step(audit)
    named = Array(audit.audited_changes["approved_by_user_id"]).last
    # Who pressed the button; a job or an import has no user of its own, and names the approver in the change
    { what: turned(audit), by: person(audit.user_id || named) || "the system", on: date(audit.created_at) }
  end

  def person(id)
    @people ||= ::User.where(id: [@record.approved_by_user_id, *changes.map(&:user_id), *changes.map { |audit| Array(audit.audited_changes["approved_by_user_id"]).last }].compact.uniq)
                      .pluck(:id, :first_name, :last_name).to_h { |user_id, first, last| [user_id, "#{first} #{last}".strip] }
    @people[id]
  end

  def note
    return "Not approved yet" unless @record.approved
    return "It is approved, but the history does not say when" if given.empty?

    "The day is when it was approved in CapHive"
  end
end
