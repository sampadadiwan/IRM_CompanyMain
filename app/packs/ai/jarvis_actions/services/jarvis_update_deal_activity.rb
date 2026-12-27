# frozen_string_literal: true

# One step of an investor in a deal: marks it done, or changes its due date or details, as its edit form does (CompleteDealActivity).
# Marking the step they are on moves them to the next one, with all that sets off.
class JarvisUpdateDealActivity < JarvisAction
  include JarvisDealValues

  KEY = "update_deal_activity"
  LABEL = "Change a step in a deal"
  ABOUT = "marks an investor's step in a deal as done, or changes its due date or details. Marking the step they are on moves them to the next one."
  FIELDS = [
    JarvisDealValues::DEAL_INVESTOR,
    Field.new(name: "deal_step", type: "line", label: "Step", about: "the step's name as list_deal_steps gives it", required: true),
    Field.new(name: "done", type: "list", label: "Mark as done", about: "yes, only if the user said it is done", in: %w[yes]),
    Field.new(name: "due_date", type: "date", label: "Due date", about: "YYYY-MM-DD"),
    Field.new(name: "details", type: "text", label: "Details", about: "the new text, instead of what is there")
  ].freeze

  def problem
    return deal_investor_problem if deal_investor_problem
    return MOVED_IN_PLAN if moved_in_plan?
    return "#{deal.name} has no step called #{inputs['deal_step']}. It has: #{names(steps.map(&:title), 12)}." unless step
    return "You can't change that step." unless policy_allows?(step, :update?)
    return "Say what to change: mark it as done, its due date or its details." if attributes.empty?
    return "That is already so. Nothing would change." if changes.empty?

    done_problem(step) if inputs["done"] && !step.Complete?
  end

  def preview
    notes = if moves_to then ["#{who} moves on to #{moves_to.title}.", *arrival_notes(moves_to)]
            elsif following then ["#{who} stays at #{current_step&.title || 'no step'}.", *tasks_note(following)]
            else []
            end
    { "icon" => inputs["done"] ? "circle-check" : "edit", "tone" => moves_to && emailed(moves_to).any? ? "amber" : "blue", "title" => inputs["done"] ? "Mark #{step.title} as done" : "Change #{step.title}",
      "desc" => "#{who}, #{deal.name}", "changes" => changes, "notes" => notes, **(moves_to ? investor_email(moves_to) : {}),
      "sources" => [source(deal.name, LOOKED_UP), source(who, LOOKED_UP), source("What changes", HEARD)] }
  end

  def apply
    result = CompleteDealActivity.call(deal_activity: step, params: attributes, user_id: user.id)
    raise Failed, "#{step.title} was not changed: #{step.errors.full_messages.to_sentence.presence || Array(result[:errors]).to_sentence}." unless result.success?

    deal.kanban_board.presence&.broadcast_board_event
    step
  end

  def figures
    { "status" => step.status, "due" => step.by_date.to_s, "details" => step.details.to_plain_text, "at" => deal_investor.deal_activity_id, "next" => following&.id, "tasks" => following&.tasks_csv.to_s, "emails" => moves_to ? emailed(moves_to) : [] }
  end

  def subject = "DealStep:#{inputs.values_at('deal_investor_id', 'deal_step').join(':')}"

  private

  def deal = deal_investor.deal

  def step = @step ||= step_named(inputs["deal_step"])

  # The step whose tasks are made once this one is done (CompleteDealActivity)
  def following
    return unless inputs["done"] && !step.Complete?

    steps.find { |later| later.Incomplete? && later.sequence.to_i > step.sequence.to_i }
  end

  # The investor goes there only from the step they are on
  def moves_to = step == current_step ? following : nil

  def attributes = { "status" => ("Complete" if inputs["done"]), "by_date" => inputs["due_date"], "details" => inputs["details"] && html(inputs["details"]) }.compact

  def changes
    list = []
    list << { "label" => "Done", "before" => "No", "after" => "Yes" } if inputs["done"] && !step.Complete?
    list << { "label" => "Due date", "before" => step.by_date ? day(step.by_date) : "Not set", "after" => day(inputs["due_date"]) } if inputs["due_date"] && step.by_date.to_s != inputs["due_date"]
    before = step.details.to_plain_text.squish
    list << { "label" => "Details", "before" => before.presence&.truncate(200) || "Not set", "after" => inputs["details"].truncate(200) } if inputs["details"] && before != inputs["details"].squish
    list
  end
end
