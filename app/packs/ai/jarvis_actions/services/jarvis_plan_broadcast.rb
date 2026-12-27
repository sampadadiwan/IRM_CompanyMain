# frozen_string_literal: true

# Redraws a plan's card wherever the person has it open: the Jarvis panel and "My Jarvis plans" both listen to [user, :jarvis].
module JarvisPlanBroadcast
  module_function

  # The card can be on the page twice (the panel and the plan's own page), so it is found by attribute, not by id
  def selector(plan) = "[data-jarvis-plan='#{plan.id}']"

  # Never raises: a missed redraw must not stop a plan. The card also asks for itself every few seconds while it runs
  def replace(plan)
    html = ApplicationController.render(partial: "jarvis_plans/card", formats: [:html], locals: { plan: })
    Turbo::StreamsChannel.broadcast_replace_to([plan.user, :jarvis], targets: selector(plan), html:)
  rescue StandardError => e
    Rails.logger.warn("[JarvisPlanBroadcast] #{e.class} for plan #{plan.id}")
  end
end
