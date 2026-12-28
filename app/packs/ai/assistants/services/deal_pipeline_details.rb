# frozen_string_literal: true

# What stands behind each investor's row in a deal's pipeline: steps done and late, the next open task, and the names of the documents on file
# (list_deal_pipeline). Everything is read once for all the investors asked about, so the number of queries does not grow with them.
#
# A step is late only when it is still open, its day has passed and the investor is still in: the step a declined investor stopped at is not late work.
class DealPipelineDetails
  # Documents looked at for one answer, newest first
  MAX_DOCUMENTS = 300
  NAMES_A_ROW = 10
  TASK_WORDS = 150
  NOT_RECORDED = "not recorded"
  Step = Struct.new(:id, :investor_id, :title, :status, :due, :template_id) do
    # The enum gives "Complete"; a plain pluck of an enum column gives the same words
    def open? = status == "Incomplete"
    def done? = status == "Complete"
    def skipped? = status == "Skip"
  end

  # @param rows [ActiveRecord::Relation<DealInvestor>] the investors asked about, already limited to what the user may see
  def initialize(user:, deal:, rows:)
    @user = user
    @deal = deal
    @rows = rows
    @today = Time.zone.today
  end

  # The fields added to one investor's row
  # @param row [DealInvestor]
  # @return [Hash]
  def for(row)
    money(row).merge(steps_of(row), tasks_of(row), documents_on_file: documents[row.id], **firms_own_words(row))
  end

  # Stuck is for somebody still being worked on: never an investor who declined or has finished
  def stagnant?(row, days_idle)
    return false if row.declined? || finished?(row)

    @deal.stagnant_days.present? && days_idle > @deal.stagnant_days
  end

  # Days since the firm last recorded a contact, or since the row last changed when no contact is recorded
  def days_idle(row) = [(@today - (row.last_interaction_date || row.updated_at.to_date)).to_i, 0].max

  def finished?(row)
    list = steps.fetch(row.id, [])
    DealPipelineReading::COMPLETED.include?(row.status) || (list.any? && list.none?(&:open?))
  end

  # The documents were cut at MAX_DOCUMENTS, so a missing name proves nothing
  def documents_cut? = documents && @documents_cut

  private

  def amount(cents) = DealPipelineReading.money(@deal, cents)

  def money(row)
    # A value of zero is one nobody filled in
    { secondary_investment: amount(row.secondary_investment_cents), fee: amount(row.fee_cents),
      pre_money_valuation: (amount(row.pre_money_valuation_cents) if row.pre_money_valuation_cents.to_d.positive?), tier: row.tier.presence, source: row.source.presence, their_adviser: row.investor_advisor.presence, companys_adviser: row.company_advisor.presence, deal_lead: row.deal_lead.presence }
  end

  # ---- Steps -----------------------------------------------------------------------------------------------------------------------------

  # investor row id => its steps, in order
  def steps
    @steps ||= Pundit.policy_scope!(@user, DealActivity).where(deal_id: @deal.id, deal_investor_id: @rows.select(:id)).reorder(:sequence)
                     .pluck(:id, :deal_investor_id, :title, :status, :by_date, :template_id).map { |values| Step.new(*values) }.group_by(&:investor_id)
  end

  def steps_of(row)
    list = steps.fetch(row.id, [])
    counts = { steps_done: list.count(&:done?), steps_skipped: list.count(&:skipped?).nonzero?, steps_total: list.size }
    return counts if row.declined?

    open = list.select(&:open?)
    # The row points at the deal's own copy of the step, and the investor's step at that copy
    current = open.find { |step| step.template_id == row.deal_activity_id }
    last_due = open.filter_map(&:due).max
    counts.merge(current_step_due: current&.due, current_step_days_late: days_late(current&.due), late_steps: open.count { |step| days_late(step.due) },
                 last_step_due: last_due, last_step_days_after_closing: after_closing(last_due))
  end

  def days_late(due) = ((@today - due).to_i if due && due < @today)
  def after_closing(due) = ((due - @deal.end_date).to_i if due && @deal.end_date && due > @deal.end_date)

  # ---- Tasks -----------------------------------------------------------------------------------------------------------------------------

  # investor row id => its open tasks as [id, due date], the earliest first and those with no date last
  def tasks
    @tasks ||= Pundit.policy_scope!(@user, Task).incomplete.where(owner_type: "DealInvestor", owner_id: @rows.select(:id)).unscope(:order)
                     .pluck(:owner_id, :id, :due_date).sort_by { |_, id, due| [due ? 0 : 1, due || @today, id] }
                     .group_by(&:first).transform_values { |list| list.map { |_, id, due| [id, due] } }
  end

  # The words of the first open task of each investor only: the rest are list_tasks'
  def task_words
    @task_words ||= Task.where(id: tasks.values.map { |list| list.first.first }).includes(:rich_text_details)
                        .to_h { |task| [task.id, task.display_details.squish.truncate(TASK_WORDS, omission: "…")] }
  end

  def tasks_of(row)
    list = row.declined? ? [] : tasks.fetch(row.id, [])
    id, due = list.first
    { next_open_task: task_words[id], next_open_task_due: due, late_tasks: list.count { |_, day| days_late(day) } }
  end

  # ---- Documents -------------------------------------------------------------------------------------------------------------------------

  # investor row id => "Signed NDA; Term Sheet": names only, and only of documents this user may open
  def documents
    @documents ||= begin
      owner_of = steps.values.flatten.to_h { |step| [step.id, step.investor_id] }
      list = Document.where(owner_type: "DealInvestor", owner_id: @rows.select(:id))
                     .or(Document.where(owner_type: "DealActivity", owner_id: owner_of.keys)).unscope(:order)
                     .order(id: :desc).limit(MAX_DOCUMENTS + 1).includes(:folder, :owner).to_a
      @documents_cut = list.size > MAX_DOCUMENTS
      seen = openable(list.first(MAX_DOCUMENTS))
      seen.group_by { |document| document.owner_type == "DealInvestor" ? document.owner_id : owner_of[document.owner_id] }
          .transform_values { |mine| mine.map(&:name).uniq.first(NAMES_A_ROW).reverse.join("; ") }
    end
  end

  # DocumentPolicy#show? for each. Whether the user may see the owner is the same question for every investor of one deal (it goes by the access given
  # to the deal), so it is asked once and handed to the policy, which would otherwise ask it with a query for each investor
  def openable(list)
    memo = {}
    list.select do |document|
      firm = document.owner.try(:entity_id)
      memo[firm] = Pundit.policy(@user, document.owner).show? if document.owner && !memo.key?(firm)
      policy = Pundit.policy(@user, document)
      policy.owner_visibility = { [document.owner_type, document.owner_id] => memo[firm] }
      policy.show?
    end
  end

  # ---- Declined --------------------------------------------------------------------------------------------------------------------------

  # What the firm keeps for itself about an investor: its tags, and why the investor declined with the comment typed beside the reason (the owner
  # allowed the comment and the tags on 28 December 2026). Only for the deal firm's own staff, as on the investor's page
  def firms_own_words(row)
    return {} unless Pundit.policy(@user, row).crm?

    declined = { decline_reason: row.decline_reason.presence || NOT_RECORDED, decline_comment: row.decline_comment.presence } if row.declined?
    { tags: row.tags.presence, **declined.to_h }
  end
end
