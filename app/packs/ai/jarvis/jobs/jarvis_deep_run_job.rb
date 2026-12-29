# frozen_string_literal: true

# Runs one deep investigation in the background (add-jarvis-slow-brain D34, D37, ④). The question and its answer go into the user's
# Support Assistant web conversation (via: jarvis), so the window, transcripts, PDF and escalation all keep working; the engine is the
# Support Assistant's own (GenericChatAgent) with the Jarvis provider subclass.
#
#   claim         queued -> running under the row lock; a duplicate delivery returns without a model call (E344)
#   re-check      the Support Assistant switches and the front door are asked again; off now: failed, not_available (X312)
#   engine        the question + a placeholder answer are saved, GenericChatAgent fills it; progress labels become the card's steps
#   declined      a refusal moves to the next model the firm has a key for, once (E332); none left: failed, refused (X311)
#   cancel        the Cancel flag is read between steps; the run ends cancelled and nothing is saved (owner decision 2026-12-18)
#   time-out      300 s (X313); any other crash: failed, crashed, the developers are told and the error is raised again (X316)
#
# No retries: a retry asks the model again and double-bills the firm. Results kept for citations are deleted in the ensure block.
class JarvisDeepRunJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: 0
  discard_on ActiveRecord::RecordNotFound

  TIMEOUT = 300.seconds
  # The quick profile (typed A / B without voice, D48) is held to a minute
  QUICK_TIMEOUT = 60.seconds
  # How often the watcher looks at the Cancel flag while a model call is in flight (not in tests: the flag is read between steps there)
  CANCEL_POLL = 1.second

  # @param run_id [Integer]
  def perform(run_id)
    @run = JarvisDeepRun.find(run_id)
    # E344 — a run that is not queued is somebody else's (or finished): no model call
    return unless @run.claim!

    JarvisDeepBroadcast.replace(@run)
    return fail!("not_available") unless allowed?

    return run_review if @run.profile == "review"

    run_engine
  rescue JarvisDeepRun::Cancelled
    cancelled!
  rescue Timeout::Error
    Rails.logger.error("[JarvisDeepRunJob] run #{@run&.id} timed out after #{timeout.inspect}")
    fail!("timed_out")
  rescue StandardError => e
    # X316 — closed now, not by the sweep; reported, and raised again
    Rails.logger.error("[JarvisDeepRunJob] run #{@run&.id} crashed: #{e.class}")
    fail!("crashed") if @run&.reload&.status == "running"
    ErrorReport.notify(e, source: "JarvisDeepRunJob")
    raise
  ensure
    JarvisCallRefs.clear(@run) if @run
  end

  private

  # X312 — the same gate the window and the offer used, asked again now (a switch may have gone off since)
  def allowed?
    JarvisDeepRun.available_for?(@run.user)
  end

  # A review has no Support Assistant conversation and no tools: the pack is built in Ruby and one Flash call writes it
  # (JarvisReviewRunner). A refusal or failure ends it; there is no retry on another model.
  def run_review
    failure = watch_for_cancel { Timeout.timeout(timeout) { JarvisReviewRunner.call(@run, on_step: ->(label) { review_step(label) }) } }
    return fail!(failure) if failure

    @run.reload.transition!("done", finished_at: Time.current, quick: @run.elapsed_seconds <= JarvisDeepRunTimerJob::QUICK_MARK.to_i)
    JarvisDeepBroadcast.replace(@run)
  end

  # The card's steps; a cancelled run takes no further step
  def review_step(label)
    raise JarvisDeepRun::Cancelled if @run.cancel_requested?

    @run.update_columns(steps: Array(@run.steps) + [label])
    JarvisDeepBroadcast.replace(@run)
  end

  def run_engine
    agent = JarvisDeepRun.support_agent_for(@run.user)
    result = nil
    model = @run.model
    loop do
      result = attempt(agent, model)
      break unless result[:provider].declined?

      # E332, X311 — the model declined: forget this try's messages, and move to the next model once
      discard_attempt(result)
      model = JarvisSlowBrainModel.next_after(@run.entity, model)
      return fail!("refused") if model.nil? || @retried

      @retried = true
      @run.update_columns(model: model, model_started_at: nil)
    end
    finish(result)
  end

  # One try with one model: saves the question and a placeholder in the user's conversation, runs the engine
  def attempt(agent, model)
    chat_session = GenericChatAgent.session_for(support_agent: agent, target: agent, analyst: @run.user, channel: "web")
    metadata = { "request_id" => @run.request_id, "via" => "jarvis", "jarvis_deep_run_id" => @run.id }
    @question = chat_session.agent_chat_messages.create!(role: "user", content: @run.question, channel: "web", metadata: metadata.merge("page_ref" => @run.page_ref).compact)
    @placeholder = chat_session.agent_chat_messages.create!(role: "assistant", content: AiChatItem::PLACEHOLDERS.first, channel: "web",
                                                            metadata: metadata.merge("turn_status" => "running"))
    result = watch_for_cancel { Timeout.timeout(timeout) { call_engine(agent, model) } }
    raise JarvisDeepRun::Cancelled if @run.cancel_requested?

    result
  end

  def timeout = @run.profile == "quick" ? QUICK_TIMEOUT : TIMEOUT

  def call_engine(agent, model)
    GenericChatAgent.call(
      support_agent_id: agent.id, target: agent, user_message: @question.content, analyst_id: @run.user_id, channel: "web",
      assistant_message: @placeholder, question_message: @question, model: model,
      code_rev: SupportAssistantCodeCopy.current_rev, request_id: @run.request_id, page_ref: SupportAssistantPageRef.from_h(JarvisPrivateText.without_addresses(@run.page_ref.to_h.stringify_keys)),
      on_progress: ->(labels) { progress(labels) },
      provider_class: JarvisSlowBrainProvider, provider_options: { run: @run }
    )
  end

  def discard_attempt(_result)
    AgentChatMessage.where(id: [@question.id, @placeholder.id]).delete_all
  end

  # The progress labels so far, on the card (steps come from the run's own tool calls)
  def progress(labels)
    @run.update_columns(steps: labels)
    JarvisDeepBroadcast.replace(@run)
  end

  # Ends the run from the placeholder the engine filled
  def finish(result)
    @placeholder.reload
    return fail!("model_error") if @placeholder.metadata.to_h["turn_status"] == "failed"

    SupportAssistantRead.attach_to_message!(@run.request_id, @placeholder.id)
    # Design ⑦ — figures, evidence and the spoken script are checked while the lookups' results are still in Redis (the ensure block clears them)
    JarvisDeepChecks.call(@run, @placeholder.content)
    check_verdict(result[:provider])
    @run.transition!("done", finished_at: Time.current, agent_chat_message_id: @placeholder.id, quick: @run.elapsed_seconds <= JarvisDeepRunTimerJob::QUICK_MARK.to_i)
    JarvisDeepBroadcast.replace(@run)
    result
  end

  # A checklist that ran: its verdict must be on the list and cite one of its checks, else "Can't tell" and the run is for review (X321)
  def check_verdict(provider)
    checklist = provider.respond_to?(:playbook_result) && provider.playbook_result
    return unless checklist

    outcome = JarvisPlaybookVerdict.check(@placeholder.content, checklist)
    @run.update_columns(verdict: outcome.verdict, needs_review: outcome.needs_review)
  end

  def fail!(key)
    @run.reload
    @run.transition!("failed", failure: key, finished_at: Time.current)
    JarvisDeepBroadcast.replace(@run)
  end

  # Nothing is saved: the question and the unfinished answer leave the conversation
  def cancelled!
    AgentChatMessage.where(id: [@question&.id, @placeholder&.id].compact).delete_all
    @run.reload.finish_cancelled!
    JarvisDeepBroadcast.replace(@run)
  end

  # While the model call is in flight, a watcher thread reads the Cancel flag and interrupts the call. Tests read the flag between
  # steps only (no threads in a transaction).
  def watch_for_cancel
    return yield if Rails.env.test?

    target = Thread.current
    watcher = Thread.new do
      loop do
        sleep CANCEL_POLL.to_i
        flagged = ActiveRecord::Base.connection_pool.with_connection { JarvisDeepRun.exists?(id: @run.id, cancel_requested: true) }
        if flagged
          target.raise(JarvisDeepRun::Cancelled)
          break
        end
      end
    end
    yield
  ensure
    watcher&.kill
  end
end
