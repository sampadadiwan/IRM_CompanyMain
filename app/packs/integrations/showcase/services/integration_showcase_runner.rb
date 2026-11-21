# Runs showcase scenarios step by step or all at once (integration-showcase, card ③, D3). A step's
# failure stops the run with what was expected and what happened. Worked examples H3, H4, E2, X1.
module IntegrationShowcaseRunner
  module_function

  # The current run of a scenario for a firm, or a fresh one
  def run_for(entity:, key:, user:)
    IntegrationShowcaseRun.latest_for(entity.id, key).first ||
      IntegrationShowcaseRun.create!(entity:, scenario_key: key, status: "ready", context: {}, step_results: [], started_by: user)
  end

  class Busy < StandardError; end

  LOCK_TTL = 5.minutes

  # Steps run outside any transaction, so the business changes they make commit as they would in the
  # app and after_commit work (integration events) happens inside the step. A Redis SET NX claim stops
  # two clicks running the same run at once.
  def step!(run, user:)
    claimed(run) { advance(run, user, IntegrationShowcase.find_by(entity_id: run.entity_id)) }
    run
  end

  # One claim and one showcase load for the whole run (no per-step reloads)
  def run_all!(run, user:)
    claimed(run) do
      showcase = IntegrationShowcase.find_by(entity_id: run.entity_id)
      advance(run, user, showcase) until run.finished?
    end
    run
  end

  def claimed(run)
    key = "integrations:showcase_run:#{run.id}"
    raise Busy, "This scenario is already running" unless Sidekiq.redis { |r| r.call("SET", key, "1", "NX", "EX", LOCK_TTL.to_i) } == "OK"

    begin
      run.reload
      yield
    ensure
      Sidekiq.redis { |r| r.call("DEL", key) }
    end
  end

  def advance(run, user, showcase)
    return if run.finished?

    scenario_class = IntegrationShowcaseCatalogue.fetch(run.scenario_key)
    context = run.context.dup
    scenario = scenario_class.new(entity: run.entity, showcase:, user:, ctx: context)
    # Readiness is checked before the first step only: later steps may change what was checked on
    # purpose (access_removed_reconnect puts the connection into Needs reconnecting at step 2)
    if run.current_step.to_i.zero? && !scenario.ready?
      missing = scenario.ready_checks.reject { |check| check[:ok] }.pluck(:label).join(", ")
      raise IntegrationShowcaseScenario::Failed.new(expected: "ready", got: missing)
    end

    record(run, scenario, scenario_class.steps.fetch(run.current_step), context)
  end

  def reset!(run, user:)
    IntegrationShowcaseRun.create!(entity_id: run.entity_id, scenario_key: run.scenario_key, status: "ready",
                                   context: {}, step_results: [], started_by: user)
  end

  def record(run, scenario, step, context)
    result = scenario.public_send(step.method_name)
    entry = { "title" => step.title, "side" => step.side, "ok" => true, "caphive" => result.caphive,
              "vendor" => result.vendor, "links" => result.links }
    finish(run, entry, context, last: run.current_step + 1 >= scenario.class.steps.size)
  rescue IntegrationShowcaseScenario::Failed => e
    fail_step(run, step, context, e.expected, e.got)
  rescue StandardError => e
    Rails.logger.error("[showcase] #{run.scenario_key} step #{run.current_step} raised #{e.class}: #{e.message}")
    fail_step(run, step, context, step.title, "#{e.class}: #{e.message.truncate(200)}")
  end

  def finish(run, entry, context, last:)
    run.update!(status: last ? "passed" : "running", current_step: run.current_step + 1, context:,
                step_results: run.results + [entry], started_at: run.started_at || Time.current,
                finished_at: (Time.current if last))
  end

  def fail_step(run, step, context, expected, got)
    entry = { "title" => step.title, "side" => step.side, "ok" => false, "expected" => expected, "got" => got }
    run.update!(status: "failed", context:, step_results: run.results + [entry], finished_at: Time.current,
                started_at: run.started_at || Time.current)
  end
end
