# The deal grid's Next Task / Due columns: each deal investor's open task that is due first.
#
# Built once for all the rows of a list, so the grid costs three queries however many investors it shows.
#
#   DealInvestorNextTasks.new(deal_investors).for(deal_investor) # => Entry or nil
class DealInvestorNextTasks
  # title: plain text; due_date: Date or nil; more: how many other open tasks the investor has
  Entry = Struct.new(:task_id, :title, :due_date, :more, keyword_init: true) do
    # Days past the due date, 0 when not late
    def overdue_days
      due_date && due_date < Time.zone.today ? (Time.zone.today - due_date).to_i : 0
    end
  end

  TITLE_LENGTH = 80

  # @param deal_investors [Enumerable<DealInvestor>] the rows shown
  def initialize(deal_investors)
    # A declined investor has nothing left to chase
    @ids = deal_investors.reject(&:declined?).map(&:id)
  end

  # @return [Entry, nil] nil when the investor has no open task
  def for(deal_investor)
    entries[deal_investor.id]
  end

  private

  def entries
    @entries ||= build_entries
  end

  def build_entries
    return {} if @ids.empty?

    # 1. Every open task of these investors, ids and dates only. Support-only tasks are not the firm's to see
    open_tasks = Task.incomplete.not_for_support.where(owner_type: "DealInvestor", owner_id: @ids)
                     .pluck(:owner_id, :id, :due_date).group_by(&:first)

    # 2. Per investor the earliest due; undated tasks come last, then the oldest task
    first_ids = open_tasks.transform_values do |rows|
      rows.min_by { |_owner_id, id, due_date| [due_date ? 0 : 1, due_date || Date.new(0), id] }[1]
    end

    # 3. The text of the chosen tasks only
    tasks = Task.where(id: first_ids.values).includes(:rich_text_details).index_by(&:id)

    first_ids.each_with_object({}) do |(owner_id, task_id), result|
      # Deleted between the two reads
      next unless (task = tasks[task_id])

      result[owner_id] = Entry.new(task_id:, title: title_of(task), due_date: task.due_date,
                                   more: open_tasks[owner_id].size - 1)
    end
  end

  # Rich text, or the legacy column's HTML, as one short plain line
  def title_of(task)
    text = task.legacy_details? ? ActionController::Base.helpers.strip_tags(task.details_html) : task.details.to_plain_text
    text.to_s.squish.truncate(TITLE_LENGTH).presence || "Task"
  end
end
