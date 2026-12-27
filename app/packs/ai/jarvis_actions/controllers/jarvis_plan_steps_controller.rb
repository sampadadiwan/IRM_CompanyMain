# frozen_string_literal: true

# The pencil and the cross on the card. Each writes a new version of the draft, checked as if Jarvis had suggested it (H4).
class JarvisPlanStepsController < ApplicationController
  include JarvisPlanCards

  before_action :set_step

  def edit
    render turbo_stream: turbo_stream.append_all("body", partial: "jarvis_plans/step_modal", locals: { plan: @plan, step: @step })
  end

  def update
    names = @step.action_class.editable_fields.map(&:name)
    given = params.fetch(:values, {}).permit(*names).to_h
    # A box that was empty and still is says nothing; one that was emptied is refused by the planner (X2)
    given = given.reject { |name, value| value.blank? && @step.inputs[name].blank? }
    changed(planner.revise(@plan, changes: { @step.position => given }, mark: "edited", version: @plan.version))
  end

  def destroy
    changed(planner.revise(@plan, remove: [@step.position], version: @plan.version))
  end

  private

  def plan_id = params[:jarvis_plan_id]

  # The version too: "remove step 2" of an older card could be another step by now. The planner asks again once it holds the plan
  def set_step
    return refuse(JarvisPlanApprove::OLD_VERSION, redraw: true) unless @plan.draft? && @plan.version == params[:version].to_i

    @step = @plan.steps.find_by!(position: params[:position])
  end

  def planner = JarvisPlanner.new(current_user)

  def changed(result)
    result.ok? ? render(turbo_stream: card_stream(result.plan, problem: result.note)) : refuse(result.refusal, redraw: result.refusal == JarvisPlanApprove::OLD_VERSION)
  end
end
