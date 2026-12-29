# frozen_string_literal: true

# What a plan has come to, in one place: the alert, the card, and what Jarvis is told
module JarvisPlanWords
  module_function

  # "2 of 3 steps done. Step 3 could not be done. ..."
  def outcome(plan)
    total = plan.steps.size
    return "All #{total} steps are done: #{plan.title}." if plan.done? && total > 1
    return "Done: #{plan.title}." if plan.done?

    "Stopped with #{plan.done_count} of #{total} #{'step'.pluralize(total)} done: #{plan.title}. #{plan.outcome}"
  end

  # What Jarvis reads out before the approval, and when asked how the plan stands
  def for_model(plan)
    lines = plan.steps.map do |step|
      state = plan.draft? ? nil : step.status
      problem = step.shown["problem"] || step.message
      "#{step.position}. #{[step.title, step.shown['desc'], changes(step), (Array(step.shown['notes']).join(' ') if plan.draft?), state, problem].compact_blank.join(' | ')}"
    end
    [head(plan), *lines].join("\n")
  end

  def head(plan)
    return "Waiting for the user's approval on screen." if plan.draft? && !plan.lapsed?
    return "Never approved, and too old to approve now." if plan.lapsed?

    plan.done? || plan.stopped? ? outcome(plan) : "The plan is #{plan.status}."
  end

  def changes(step)
    Array(step.shown["changes"]).map { |change| "#{change['label']}: #{change['before']} to #{change['after']}" }.join("; ")
  end
end
