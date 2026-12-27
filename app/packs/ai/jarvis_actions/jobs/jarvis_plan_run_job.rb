# frozen_string_literal: true

# Carries out an approved plan. Safe to run again: a finished step is never repeated (JarvisPlanRunner).
class JarvisPlanRunJob < ApplicationJob
  queue_as :default

  def perform(plan_id)
    plan = JarvisPlan.find_by(id: plan_id)
    JarvisPlanRunner.new(plan).call if plan&.running?
  end
end
