# frozen_string_literal: true

# What the plan and step controllers share: finding the person's own plan, and answering with its card
module JarvisPlanCards
  extend ActiveSupport::Concern

  included do
    before_action :set_plan, except: :index

    rescue_from(ActiveRecord::RecordNotFound) { render plain: "Not found", status: :not_found }
    # Jarvis was switched off while the card was open. The app-wide answer is a redirect, which a card's request can't show
    rescue_from(Pundit::NotAuthorizedError) do
      # Not format.html?: that is true for a Turbo stream as well, whose type is "text/vnd.turbo-stream.html"
      next redirect_to(root_path, alert: JarvisPlanPolicy::NOT_AVAILABLE) if request.format.symbol == :html
      next render(json: { error: JarvisPlanPolicy::NOT_AVAILABLE }, status: :forbidden) if request.format.json?

      refuse(JarvisPlanPolicy::NOT_AVAILABLE, status: :forbidden)
    end
  end

  private

  def set_plan
    @plan = policy_scope(JarvisPlan).find(plan_id)
    # Reading a card, or its popups, is showing it; changing a step is updating it
    authorize @plan, { "confirm" => :show?, "challenge" => :approve?, "confirm_stop" => :show?, "edit" => :update?, "destroy" => :update? }[action_name]
  end

  def card_stream(plan = @plan, replacing: plan, problem: nil)
    turbo_stream.replace_all(JarvisPlanBroadcast.selector(replacing), partial: "jarvis_plans/card", locals: { plan:, problem: })
  end

  # In words, on the card or in the open popup (the browser drops a target that isn't there)
  def refuse(sentence, redraw: false, status: :unprocessable_content)
    streams = redraw ? [card_stream(@plan.reload, problem: sentence)] : [turbo_stream.update_all("#{JarvisPlanBroadcast.selector(@plan)} .jarvis-plan-message", partial: "jarvis_plans/refusal", locals: { sentence: })]
    streams << turbo_stream.update("jarvis_plan_popup_message", partial: "jarvis_plans/refusal", locals: { sentence: })
    # The popup shows a version that is gone: nothing is left to press in it
    streams << turbo_stream.update("jarvis_plan_popup_footer", partial: "jarvis_plans/close_button") if redraw
    render turbo_stream: streams, status:
  end
end
