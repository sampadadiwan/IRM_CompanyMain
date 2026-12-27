# frozen_string_literal: true

# How a plan and its steps look on the card (docs/modules/ai/jarvis/jarvis_actions_mocks.html)
module JarvisPlansHelper
  # @return [Array(String, String)] the badge's words and Bootstrap colour
  def jarvis_plan_badge(plan)
    total = plan.steps.size
    return ["Out of date", "bg-secondary"] if plan.lapsed?

    case plan.status
    when "draft" then [pluralize(total, "step"), "bg-primary"]
    when "running" then ["Step #{[plan.done_count + 1, total].min} of #{total}", "bg-primary"]
    when "done" then ["#{total} of #{total} done", "bg-success"]
    when "stopped" then ["Stopped: #{plan.done_count} of #{total} done", "bg-warning"]
    when "closed" then ["Closed: #{plan.done_count} of #{total} done", "bg-secondary"]
    else %w[Dismissed bg-secondary]
    end
  end

  # @return [Hash] icon, tone and line of a step, by how far it has come
  def jarvis_step_look(plan, step)
    shown = step.shown
    return { icon: shown["icon"], tone: shown["tone"], line: shown["desc"] } if plan.draft?
    return { icon: "circle-check", tone: "green", line: "Done." } if step.done?
    return { icon: "alert-triangle", tone: "red", line: step.message } if step.failed?
    return { icon: "alert-triangle", tone: "amber", line: "Not finished. #{step.message}" } if step.waiting? && !plan.running?
    return { icon: shown["icon"], tone: "blue", line: ["Saved. Its result is being checked.", step.message].compact.join(" "), working: true } if step.waiting?
    return { icon: "minus", tone: "grey", line: "Not run." } unless plan.running?
    return { icon: shown["icon"], tone: "blue", line: "Working on it.", working: true } if step.running?

    { icon: "clock", tone: "grey", line: "Waiting." }
  end

  def jarvis_approve_label(plan)
    "Approve #{pluralize(plan.steps.size, 'step')}#{' with passkey' if plan.passkey_needed?}"
  end

  # "Passkey needed: step 1 approves the call and step 2 emails investors."
  def jarvis_passkey_reason(plan)
    "Passkey needed: #{plan.steps.select(&:risky?).map { |step| "step #{step.position} #{step.action_class&.risk || 'is switched off'}" }.to_sentence}."
  end

  def jarvis_emails_investors?(plan) = plan.steps.any? { |step| step.shown["emails"] || step.action_class&.emails_investors? }

  # The box for one value in the step popup
  def jarvis_step_input(field, value)
    name = "values[#{field.name}]"
    id = "jarvis_step_#{field.name}"
    case field.type
    when "text" then text_area_tag(name, value, id:, rows: 3, maxlength: JarvisActionInputs::MAX_TEXT, class: "form-control")
    when "line" then text_field_tag(name, value, id:, maxlength: JarvisActionInputs::MAX_LINE, class: "form-control")
    when "number" then text_field_tag(name, value, id:, inputmode: "decimal", class: "form-control")
    when "date" then date_field_tag(name, value, id:, class: "form-control")
    when "person" then select_tag(name, options_for_select(EntityStaff.picker_options(current_user.entity), value.to_i), id:, include_blank: value.blank?, class: "form-select")
    when "list" then select_tag(name, options_for_select(field.in, value), id:, include_blank: value.blank?, class: "form-select")
    end
  end
end
