# frozen_string_literal: true

# Where one capital distribution is and what it waits for, as its journey step bar would show it, with who the step is
# waiting on, what approval unlocks, and the warnings and figures worth knowing.
#
#   DistributionReview::Diagnosis.new(dist).call
#   # => { distribution: {...}, overall: "in_progress", journey: "on", current_step: {...}, steps: [...], findings: [...] }
#
# The steps are never judged here:
#   - a distribution with a journey: WorkflowEvaluator with persist: false, the step bar's own evaluation, reviews and
#     sign-offs included; it saves nothing and sends nothing
#   - a distribution without one: the seeded step list (Full, or Light for an imported distribution), each step's skip
#     check and system check from WorkflowChecks::Registry; review and sign-off steps have no history, so "not tracked"
#
# Reads only. Inside JourneyReadCache.around, so the checks' shared reads (skip doc gen, all emailed) run once.
# Worked examples H1–H5, E1–E13 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class Diagnosis
    include Formatting

    # Evaluator status → the word the lookup returns
    STATES = { "passed" => "done", "na" => "not_applicable", "current" => "current", "error" => "could_not_check",
               "not_yet" => "to_do" }.freeze
    SEVERITY_ORDER = %w[problem check note].freeze
    # E5 — a distribution this new with no payments may still be generating them
    STILL_GENERATING = 1.hour
    # A step the distribution waits on: the one it is at, or one whose check could not run
    WAITING = %w[current could_not_check].freeze
    # Figures whose edit after payments exist leaves the payments sharing the old totals (E7)
    SHARED_FIGURES = %w[income_cents cost_of_investment_cents reinvestment_cents].freeze
    KEY_PREFIX = CapitalDistributionJourneySetup::KEY_PREFIX

    def initialize(dist)
      @dist = dist
    end

    def call
      JourneyReadCache.around do
        # E13 — an evergreen settlement has no journey of its own: its steps are on the dealing date's page
        next evergreen_result if @dist.skip_journey?

        steps = journey ? journey_steps : seeded_steps
        current = steps.find { |step| WAITING.include?(step[:state]) }
        findings = [current_finding(current), *approval_findings, *warning_findings, *figure_findings].compact
        findings = findings.sort_by.with_index { |finding, index| [SEVERITY_ORDER.index(finding[:severity]), index] }

        { distribution: summary, overall: current ? "in_progress" : "complete", journey: journey ? "on" : "off",
          current_step: current&.slice(:name, :message, :action),
          steps: steps.map { |step| step.slice(:name, :state, :message).compact },
          findings: }
      end
    end

    private

    # ── Steps ────────────────────────────────────────────────────────────────

    # The distribution's latest journey, as WorkflowEvaluator.for finds it
    def journey
      return @journey if defined?(@journey)

      @journey = @dist.workflow_instances.where(evaluated: true).where.not(status: :archived).order(created_at: :desc).first
    end

    # H1–H5, E2, E11, E12 — the step bar's own evaluation of the firm's own journey, not saved (persist: false)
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

    # E1, E2 — no journey: the list a new firm is seeded with (Light when imported), judged by the same checks
    def seeded_steps
      rows = CapitalDistributionJourneySetup::FULL_STEPS
      rows = rows.select { |row| CapitalDistributionJourneySetup::LIGHT_STEP_NAMES.include?(row[0]) } if @dist.manual_generation
      found = false
      rows.map do |name, kind, check, skip, _unlocks, _description|
        check_key = check && "#{KEY_PREFIX}#{check}"
        outcome = seeded_outcome(name, kind, check_key, skip && "#{KEY_PREFIX}#{skip}", found)
        found ||= WAITING.include?(outcome[:state])
        outcome
      end
    end

    def seeded_outcome(name, kind, check_key, skip_key, after_current)
      skipped = skip_key && registered(skip_key)&.call(@dist)
      # E1 — the seeded CFO sign-off has no approvers until someone picks them: n/a, as on the step bar
      return step(name, "not_applicable", WorkflowEvaluator::NO_APPROVER) if kind == "human"
      # E2, E11 — skipped steps (imported, no email, no notice template, no unit prices) read not applicable
      return step(name, "not_applicable", skipped.message) if skipped&.passed?
      return step(name, "to_do", nil, check_key) if after_current
      # E1 — nobody can have marked a review done without a journey
      return step(name, "not_tracked", "Tracked only when the capital distribution journey is switched on") unless kind == "system"

      check = registered(check_key)
      return step(name, "not_tracked", nil) unless check

      result = check.call(@dist)
      return step(name, "done", result.message, check_key) if result.passed

      step(name, "current", result.message, check_key,
           result.action_label && { label: result.action_label, view_link: result.action_path })
    rescue StandardError => e
      # E12 — one check raising loses only that step
      Rails.logger.warn("[DistributionReview::Diagnosis] distribution=#{@dist.id} step=#{name}: #{e.class}: #{e.message}")
      step(name, "could_not_check", "Could not check this step")
    end

    def registered(key) = WorkflowChecks::Registry.registered?(key) ? WorkflowChecks::Registry.fetch(key) : nil

    def step(name, state, message, check_key = nil, action = nil)
      { name:, state:, message: message.to_s.truncate(240).presence, check_key:, action: }.compact
    end

    # ── Findings ─────────────────────────────────────────────────────────────

    # H1, H3, H4, E6, E8 — the step the distribution waits on, who it waits for and the button that does it
    def current_finding(current)
      return unless current

      names = current[:check_key] && StepInvestors.new(@dist).for(current[:check_key])
      names = nil if names && names[:investors].empty?
      # H1 — an unverified KYC is the other guide's question
      guide = ("kyc_not_verified" if current[:message].to_s.include?("unverified KYC"))
      { severity: "problem", about: current[:name], message: current[:message], action: current[:action],
        see_guide: guide, **names.to_h, **upload_failure(current), **still_generating(current) }.compact
    end

    # H2, E8, E9 — what approval unlocks (the record-state halves of CapitalDistributionPolicy#payments_completed? and
    # #send_payment_notifications?), and whether approval was withdrawn. The asking user's own role is never looked at.
    def approval_findings
      return [] if @dist.approved

      findings = []
      # H2 — an imported distribution is exempt from approval for Mark Payments Completed, never emailed
      unless @dist.manual_generation
        findings << { severity: "note", about: "Approval",
                      message: "Mark Payments Completed and Send Payment Notifications are available once the distribution is approved" }
      end
      # E9 — with maker-checker on, a figure edit takes approval back
      withdrawn = approval_withdrawn_on
      findings << { severity: "note", about: "Approval", message: "Approval was withdrawn on #{date(withdrawn)} when its figures changed" } if withdrawn
      findings
    end

    # E9 — when an update audit last took approved from true to false (the same audit read as ApproveDistribution#approved_at)
    def approval_withdrawn_on
      return unless @dist.maker_checker_on?

      @dist.audits.where(action: "update").order(created_at: :desc).limit(20)
           .find { |audit| Array(audit.audited_changes["approved"]) == [true, false] }&.created_at
    end

    # E10 — CapitalDistributionWarnings' own sentences (shown until investors are emailed)
    def warning_findings
      WorkflowChecks::CapitalDistributionWarnings.new(@dist).to_a.map do |text|
        { severity: "check", about: "Before investors are emailed", message: text }
      end
    end

    def figure_findings
      [totals_drift].compact
    end

    # E4 — an upload distribution whose payment upload had failed rows: rows are named, never investors
    def upload_failure(current)
      return {} unless current[:check_key] == "#{KEY_PREFIX}create_payments" && !generated?

      upload = ::ImportUpload.where(owner_type: "CapitalDistribution", owner_id: @dist.id, import_type: "CapitalDistributionPayment")
                             .where("failed_row_count > 0").order(id: :desc).first
      return {} unless upload

      rows = Array(upload.row_errors).first(MAX_NAMES).map { |error| { row: error["row"], message: error["message"] } }
      { failed_rows: rows, upload_link: "/import_uploads/#{upload.id}" }
    end

    # E5 — none created yet, and the distribution is new: the background job may still be at work
    def still_generating(current)
      return {} unless current[:check_key] == "#{KEY_PREFIX}create_payments" && generated?
      return {} unless @dist.created_at > STILL_GENERATING.ago && payments_total[:count].zero?

      { note: "The distribution was created at #{I18n.l(@dist.created_at)}; payments may still be being created. Look again in a few minutes" }
    end

    # E7 — payments share the totals as they were when made; nothing re-shares them when Income, FVR or Reinvestment is
    # edited. Reported only for generated payments, and only when their sum is off by more than rounding (a cent each).
    def totals_drift
      return unless generated? && payments_total[:count].positive?

      totals = payments_total
      pairs = { "Income" => [@dist.income_cents, totals[:income]],
                "Face value for redemption" => [@dist.cost_of_investment_cents, totals[:fvr]],
                "Reinvestment" => [@dist.reinvestment_cents, totals[:reinvestment]] }
      off = pairs.select { |_, (own, shared)| (own.to_d - shared.to_d).abs > totals[:count] }
      return if off.empty?

      parts = off.map { |label, (own, shared)| "#{label} is #{money(own, currency)} but its payments add up to #{money(shared, currency)}" }
      { severity: "note", about: "Totals", message: "#{parts.join('; ')}#{drift_edit_sentence}. Payments are not worked out again when a figure is edited" }
    end

    # E7 — the audit that changed a shared figure after the first payment was made, with who and when
    def drift_edit_sentence
      first_payment = payments_total[:first_at]
      audit = @dist.audits.where(action: "update").order(created_at: :desc).limit(20).find do |row|
        row.created_at > first_payment && row.audited_changes.keys.intersect?(SHARED_FIGURES)
      end
      return "" unless audit

      who = audit.user&.full_name
      " (changed on #{date(audit.created_at)}#{" by #{who}" if who})"
    end

    # One aggregate over the distribution's payments, shared by the drift and still-generating notes
    def payments_total
      @payments_total ||= begin
        count, income, fvr, reinvestment, first_at = @dist.capital_distribution_payments.unscope(:order)
                                                          .pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(income_cents)"), Arel.sql("SUM(cost_of_investment_cents)"),
                                                                Arel.sql("SUM(reinvestment_cents)"), Arel.sql("MIN(created_at)"))
        # A raw MIN() comes back as text on SQLite (MySQL gives a time): cast it as the column is, so it compares with audit times
        { count: count.to_i, income:, fvr:, reinvestment:, first_at: ::CapitalDistributionPayment.type_for_attribute("created_at").cast(first_at) }
      end
    end

    # ── Summary ──────────────────────────────────────────────────────────────

    # E13 — an evergreen settlement: where its steps live
    def evergreen_result
      dealing_date_id = DealingDate.where(redemption_distribution_id: @dist.id).pick(:id)
      { distribution: summary, overall: "evergreen", journey: "off", current_step: nil, steps: [],
        findings: [{ severity: "note", about: "Dealing date",
                     message: "This distribution was made by a dealing date, so its steps are on the dealing date's page",
                     view_link: dealing_date_id && "/dealing_dates/#{dealing_date_id}" }.compact] }
    end

    def generated? = @dist.generate_payments && !@dist.distribution_on_upload?

    def summary
      { name: @dist.title, fund: @dist.fund.name, basis: @dist.distribution_on, approved: @dist.approved,
        recorded_only: @dist.manual_generation, distribution_date: date(@dist.distribution_date),
        income: money(@dist.income_cents, currency), face_value_for_redemption: money(@dist.cost_of_investment_cents, currency),
        gross_payable: money(@dist.gross_amount_cents, currency), net_payable: money(@dist.distribution_amount_cents, currency),
        marked_paid: money(@dist.completed_distribution_amount_cents, currency),
        payments: payments_total[:count], view_link: distribution_link(@dist) }.compact
    end

    def currency = @dist.fund.currency
  end
end
