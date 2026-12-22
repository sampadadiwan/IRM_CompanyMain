# frozen_string_literal: true

# What is waiting on the person being briefed: approvals only they can give, and tasks past their due date. Always live. The approvals are
# list_approvals' own "waiting for my approval" rule and the tasks are the user's own Pundit scope, so the brief and the lookups agree.
module JarvisBrief
  class MyWork
    NAMED = 3
    TASK_WORDS = 60

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      approvals
      tasks
    end

    private

    # Only an approver can be waited on; the area switch is the one the Approvals screen has
    def approvals
      return unless @ctx.user.has_cached_role?(:approver) && @ctx.user.enable_approvals

      waiting = ListApprovalsTool.approvals(@ctx.user, awaiting_my_approval: true, fund_id: nil, approval_id: nil)
      list = waiting.unscope(:order).order(:due_date, :id).pluck(:id, :title, :due_date)
      return if list.empty?

      named = list.first(NAMED).map { |_, title, due| "#{title} (by #{@ctx.date(due)})" }
      flag("#{list.size} #{'approval'.pluralize(list.size)} #{list.one? ? 'is' : 'are'} waiting for you", named, list.size,
           open: ["Open approval", @ctx.paths.approval_path(list.first.first)], key: "approvals_waiting")
      @ctx.ask("What is waiting for my approval?")
    end

    def tasks
      late = @ctx.scoped(Task).delayed.unscope(:order)
      count = late.count
      return if count.zero?

      mine = late.where(assigned_to_id: @ctx.user.id).count
      # The user's own first, then the longest overdue
      first = late.order(Arel.sql(Task.sanitize_sql_array(["CASE WHEN tasks.assigned_to_id = ? THEN 0 ELSE 1 END", @ctx.user.id])), :due_date, :id)
                  .limit(NAMED).with_rich_text_details.to_a
      named = first.map { |task| "#{task.display_details.squish.truncate(TASK_WORDS)} (#{@ctx.date(task.due_date)})" }
      whose = ", #{mine} of them yours" if mine.positive? && mine < count
      flag("#{count} #{'task'.pluralize(count)} #{count == 1 ? 'is' : 'are'} overdue#{whose}", named, count, open: ["Open task", @ctx.paths.task_path(first.first)], key: "tasks_overdue")
      @ctx.ask("Which tasks are overdue?")
    end

    def flag(short, named, count, open:, key:)
      named << "#{count - NAMED} more" if count > NAMED
      @ctx.flag("medium", "Needs you", "#{short}: #{named.to_sentence}.", short:, actions: [open], key:)
    end
  end
end
