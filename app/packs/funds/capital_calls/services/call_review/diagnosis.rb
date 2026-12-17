# frozen_string_literal: true

# Where one capital call is and what it waits for, as its journey step bar would show it, with who the step is
# waiting on, what the firm's approval rules say while it is unapproved, and the warnings and figures worth knowing.
#
#   CallReview::Diagnosis.new(call).call
#   # => { call: {...}, overall: "in_progress", current_step: {...}, steps: [...], findings: [...], figures: [...] }
#
# The steps are never judged here (design D1, D2):
#   - a call with a journey: WorkflowEvaluator with persist: false, the step bar's own evaluation, reviews and
#     sign-offs included; it saves nothing and sends nothing
#   - a call without one: the seeded step list (Full, or Light for an imported call), each step's skip check and
#     system check from WorkflowChecks::Registry; review and sign-off steps have no history, so "not tracked"
#
# Reads only. Inside JourneyReadCache.around, so the checks' shared reads (skip doc gen, notices sent) run once.
# Worked examples H1–H3, E1–E17 — openspec/changes/add-support-assistant-capital-calls/business-rules.md § 1
module CallReview
  class Diagnosis
    include Formatting

    # Evaluator status → the word the lookup returns
    STATES = { "passed" => "done", "na" => "not_applicable", "current" => "current", "error" => "could_not_check",
               "not_yet" => "to_do" }.freeze
    SEVERITY_ORDER = %w[problem check note].freeze
    # E12 — a call this new with no remittances may still be generating them
    STILL_GENERATING = 1.hour
    # A step the call waits on: the one it is at, or one whose check could not run
    WAITING = %w[current could_not_check].freeze

    def initialize(call)
      @call = call
    end

    def call
      JourneyReadCache.around do
        steps = journey ? journey_steps : seeded_steps
        current = steps.find { |step| WAITING.include?(step[:state]) }
        approval = approval_findings
        findings = [current_finding(current), *approval, *warning_findings, *figure_findings(current)].compact
        findings = findings.sort_by.with_index { |finding, index| [SEVERITY_ORDER.index(finding[:severity]), index] }

        { call: call_summary, overall: overall(current, approval), journey: journey ? "on" : "off",
          current_step: current&.slice(:name, :message, :action),
          steps: steps.map { |step| step.slice(:name, :state, :message).compact },
          findings: }
      end
    end

    private

    # ── Steps ────────────────────────────────────────────────────────────────

    # The call's latest journey, as WorkflowEvaluator.for finds it
    def journey
      return @journey if defined?(@journey)

      @journey = @call.workflow_instances.where(evaluated: true).where.not(status: :archived).order(created_at: :desc).first
    end

    # E2, E13, E17 — the step bar's own evaluation of the firm's own journey, not saved (persist: false)
    def journey_steps
      result = WorkflowEvaluator.call(instance: journey, persist: false)
      keys = journey.snapshot_steps.to_h { |step| [step[:position].to_i, step[:check_key]] }
      Array(result[:results]).map do |row|
        row = row.to_h.with_indifferent_access
        state = STATES.fetch(row[:status].to_s, "to_do")
        step(row[:name], state, row[:message], keys[row[:position].to_i],
             (row[:action_label] && { label: row[:action_label], view_link: row[:action_path] } if state == "current"))
      end
    end

    # E1, E3 — no journey: the list a new firm is seeded with, judged by the same checks
    def seeded_steps
      rows = CapitalCallJourneySetup::FULL_STEPS
      rows = rows.select { |row| CapitalCallJourneySetup::LIGHT_STEP_NAMES.include?(row[0]) } if @call.manual_generation
      prefix = CapitalCallJourneySetup::KEY_PREFIX
      found = false
      rows.map do |name, kind, check, skip, _unlocks, _description|
        check_key = check && "#{prefix}#{check}"
        outcome = seeded_outcome(name, kind, check_key, skip && "#{prefix}#{skip}", found)
        found ||= WAITING.include?(outcome[:state])
        outcome
      end
    end

    def seeded_outcome(name, kind, check_key, skip_key, after_current)
      skipped = skip_key && registered(skip_key)&.call(@call)
      # The seeded CFO sign-off has no approvers until someone picks them: n/a, as on the step bar
      return step(name, "not_applicable", WorkflowEvaluator::NO_APPROVER) if kind == "human"
      return step(name, "not_applicable", skipped.message) if skipped&.passed?
      return step(name, "to_do", nil, check_key) if after_current
      # E1 — nobody can have marked it reviewed without a journey
      return step(name, "not_tracked", "Tracked only when the capital call journey is switched on") unless kind == "system"

      check = registered(check_key)
      return step(name, "not_tracked", nil) unless check

      result = check.call(@call)
      return step(name, "done", result.message, check_key) if result.passed

      step(name, "current", result.message, check_key,
           result.action_label && { label: result.action_label, view_link: result.action_path })
    rescue StandardError => e
      Rails.logger.warn("[CallReview::Diagnosis] call=#{@call.id} step=#{name}: #{e.class}: #{e.message}")
      step(name, "could_not_check", "Could not check this step")
    end

    def registered(key) = WorkflowChecks::Registry.registered?(key) ? WorkflowChecks::Registry.fetch(key) : nil

    def step(name, state, message, check_key = nil, action = nil)
      { name:, state:, message: message.to_s.truncate(240).presence, check_key:, action: }.compact
    end

    # ── Findings ─────────────────────────────────────────────────────────────

    # H1, E11 — the step the call waits on, who it waits for and the button that does it
    def current_finding(current)
      return unless current

      names = current[:check_key] && StepInvestors.new(@call).for(current[:check_key])
      names = nil if names && names[:investors].empty?
      { severity: "problem", about: current[:name], message: current[:message], action: current[:action], **names.to_h }.compact
    end

    # H3, X4 — the firm's approval rules, as the Approve button runs them (CapitalCallApproval); only while they can
    # still act. The asking user's own permissions are never looked at: access questions get the fixed reply.
    def approval_findings
      return [] if @call.approved || @call.manual_generation

      ValidationRuleEvaluator.call(record: @call, entity: @call.entity).map do |result|
        { severity: result.blocker? ? "problem" : "check", about: "Approval rule: #{result.rule.name}",
          message: result.message, blocks_approval: result.blocker? }
      end
    end

    # E6, E7 — CapitalCallWarnings' own sentences (shown until notices are sent); the subscriber one also names them
    def warning_findings
      warnings = WorkflowChecks::CapitalCallWarnings.new(@call).to_a
      warnings.map do |text|
        finding = { severity: "check", about: "Before notices are sent", message: text }
        next finding unless text.include?("subscribed")

        names = CapitalCallRuleContextProvider.new.send(:investors_without_notification_subscribers, @call)
        finding.merge(investors_named: names).compact
      end
    end

    def figure_findings(current)
      [unverified_payments, shortfall, still_generating(current)].compact
    end

    # E9 — paid but not verified: recorded on the remittance, left out of the call's collected amount
    def unverified_payments
      # unscope(:order): an aggregate beside an ORDER BY fails on MySQL (only_full_group_by)
      count, cents = @call.capital_remittances.unscope(:order).where(verified: false).where("collected_amount_cents > 0")
                          .pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(collected_amount_cents)"))
      return if count.to_i.zero?

      { severity: "note", about: "Collected amount",
        message: "#{count} #{'remittance'.pluralize(count)} #{count == 1 ? 'has' : 'have'} #{money(cents, currency)} of payments " \
                 "recorded but #{count == 1 ? 'is' : 'are'} not verified, so the call's collected amount does not include them",
        action: { label: "Verify Pending Remittances", view_link: call_link(@call) } }
    end

    # E10 — what the call could not ask for: excluded or capped investors nobody covered (stored when it was made)
    def shortfall
      parts = @call.allocation_summary.to_h["shortfall"].to_h.select { |_, cents| cents.to_f.positive? }
      return if parts.empty?

      words = { "excluded" => "left out with excluded investors", "capped" => "cut from capped investors and not covered",
                "no_room" => "no investor had room left for" }
      { severity: "note", about: "Shortfall",
        message: parts.map { |kind, cents| "#{money(cents, currency)} #{words.fetch(kind, kind)}" }.join("; ") }
    end

    # E12 — none created yet, and the call is new: the background job may still be at work
    def still_generating(current)
      return unless current && current[:check_key] == "capital_call.create_remittances"
      return unless @call.created_at > STILL_GENERATING.ago && @call.capital_remittances.none?

      { severity: "note", about: "Create remittances",
        message: "The call was created at #{I18n.l(@call.created_at)}; remittances may still be being created. Look again in a few minutes" }
    end

    # ── Summary ──────────────────────────────────────────────────────────────

    def overall(current, approval)
      return "complete" unless current
      return "blocked" if approval.any? { |finding| finding[:blocks_approval] }

      "in_progress"
    end

    def call_summary
      { name: @call.name, fund: @call.fund.name, basis: @call.call_basis, approved: @call.approved,
        recorded_only: @call.manual_generation, call_date: date(@call.call_date), due_date: date(@call.due_date),
        called: money(@call.call_amount_cents, currency), collected: money(@call.collected_amount_cents, currency),
        view_link: call_link(@call) }.compact
    end

    def currency = @call.fund.currency
  end
end
