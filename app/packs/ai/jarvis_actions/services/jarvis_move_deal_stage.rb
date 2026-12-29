# frozen_string_literal: true

# Moves an investor on to a later step of a deal, as dragging their card on the board does (PerformActivityAction): the step they are on is
# marked done, the new step's tasks are made, and people are emailed where the step says so
class JarvisMoveDealStage < JarvisAction
  include JarvisDealValues

  KEY = "move_deal_stage"
  LABEL = "Move an investor in a deal"
  ABOUT = "moves an investor in a deal on to a later step, and marks the step they are on as done. A step can email the investor: the card says so. Moving back is done on the board."
  FIELDS = [
    JarvisDealValues::DEAL_INVESTOR,
    Field.new(name: "to_step", type: "line", label: "Move to", about: "the step's name as list_deal_steps gives it. Leave out for the next one")
  ].freeze

  def problem
    return deal_investor_problem if deal_investor_problem
    return MOVED_IN_PLAN if moved_in_plan?
    return "#{who} is at no step of #{deal.name}. Put them on one on the board first." unless current_step
    return "#{who} is already at the last step, #{current_step.title}." if inputs["to_step"].nil? && target.nil?
    return "#{deal.name} has no step called #{inputs['to_step']}. #{who} can move to: #{names(later.map(&:title), 10)}." unless target
    return "#{who} is at #{current_step.title} already." if target == current_step
    return "#{target.title} comes before #{current_step.title}. Moving back is done on the deal's board." if later.exclude?(target)

    done_problem(current_step)
  end

  def preview
    skipped = later.take_while { |step| step != target }.reject(&:Complete?).map(&:title)
    { "icon" => "arrow-right", "tone" => emails? ? "amber" : "blue", "title" => "Move #{who} to #{target.title}", "desc" => deal.name,
      "changes" => [{ "label" => "Step", "before" => current_step.title, "after" => target.title }], **investor_email(target),
      "notes" => ["#{current_step.title} is marked as done.", ("#{names(skipped)} #{skipped.one? ? 'is' : 'are'} skipped, and #{skipped.one? ? 'stays' : 'stay'} not done." if skipped.any?), *arrival_notes(target)].compact,
      "sources" => [source(deal.name, LOOKED_UP), source(who, LOOKED_UP), source(target.title, inputs["to_step"] ? HEARD : "the next step")] }
  end

  def apply
    result = PerformActivityAction.call(deal_investor:, deal_activity: current_step, initial_deal_activity_id: deal_investor.deal_activity_id, target_deal_activity_id: target.id, user_id: user.id)
    raise Failed, "#{who} was not moved: #{Array(result[:errors]).to_sentence}." unless result.success?

    deal_investor
  end

  def figures = { "from" => current_step.id, "to" => target.id, "tasks" => target.tasks_csv.to_s, "emails" => emailed(target) }

  def subject = "DealInvestor:#{inputs['deal_investor_id']}"

  private

  def deal = deal_investor.deal

  def later = @later ||= steps.select { |step| step.sequence.to_i > current_step.sequence.to_i }

  def target = @target ||= inputs["to_step"] ? step_named(inputs["to_step"]) : later.find(&:Incomplete?)

  def emails? = emailed(target).any?
end
