module AllocationRunsHelper
  # How many runs the Unlock popup names before "and N more", so Unlock All on a fund with years of
  # locked runs stays a short card
  UNLOCK_RUNS_LISTED = 5

  # "Mark as crashed" popup on Previous Runs: what clicking does, as action-summary cards
  # (the same Immediate Actions layout as Unlock, built by fs_action_summary)
  def allocation_run_crash_action_summary(run)
    period = "#{l(run.start_date)} – #{l(run.end_date)}"
    fs_action_summary([
                        ["amber", "ti-player-stop", "Run marked as crashed",
                         "No server is running it: its process stopped, or its job is still waiting in the queue (a queued job will not start). The status becomes \"Crashed\"."],
                        ["blue", "ti-list-details", "Entries it wrote stay",
                         "Anything it already wrote for #{period} stays until the next run for this period replaces it, so re-run the period."],
                        ["green", "ti-player-play", "Fund free to run again",
                         "You can start a new allocation run on this fund straight away."]
                      ], intro_action: "Mark as crashed")
  end

  # The locked runs an Unlock of `run` reaches, from the fund's already-loaded runs (no query). Same
  # rule as AllocationRunsController#unlock: every locked run whose dates overlap the clicked run's
  def allocation_run_unlock_reach(run, runs)
    runs.select { |other| other.locked && other.start_date <= run.end_date && other.end_date >= run.start_date }
        .sort_by { |other| [other.start_date, other.end_date, other.id] }
  end

  # Lock popup: what locking does (no "I understand" tick — locking only protects)
  def allocation_run_lock_action_summary(run)
    period = "#{l(run.start_date)} – #{l(run.end_date)}"
    fs_action_summary([
                        ["purple", "ti-lock", "Run locked", "Run ##{run.id} for #{period} is marked as locked"],
                        ["blue", "ti-shield-lock", "Period protected",
                         "Allocate and allocation run groups refuse any run whose dates overlap #{period} until it is unlocked"],
                        ["green", "ti-list-check", "Entries unchanged", "Nothing is deleted or recalculated; Unlock reverses this"]
                      ], intro_action: "Proceed")
  end

  # Unlock / Unlock All popup: exactly which runs unlock, what that allows, and — only when locked
  # statement sets overlap — that they go back to Draft and Fund accounting is told (the card titles
  # the financial statement scenarios check: H16)
  def allocation_run_unlock_action_summary(runs, statements: [])
    cards = [
      ["amber", "ti-lock-open", "#{pluralize(runs.size, 'run')} unlocked", allocation_run_unlock_list(runs)],
      ["red", "ti-refresh-alert", "Period can be re-run",
       "A new allocation run over these dates deletes the account entries these runs generated and creates them again"]
    ]
    if statements.any?
      # Same wording as fs_unlock_action_summary, so both unlock popups read alike
      periods = statements.map(&:period_label).to_sentence
      cards << ["red", "ti-file-alert", "Statements back to Draft", "Locked financial statements for #{periods} return to Draft; what was published is kept"]
      cards << ["blue", "ti-bell", "Fund accounting notified", "Users tagged FundAccounting get an email and an in-app alert"]
    end
    fs_action_summary(cards, intro_action: "Proceed")
  end

  # The "I understand" checkbox label every allocation run unlock asks for (confirm_controller.js
  # keeps Proceed disabled until it is ticked)
  def allocation_run_unlock_acknowledgement(statements_affected: false)
    text = "I understand that unlocking allows these periods to be re-run, which deletes and recreates the account entries they generated"
    text += ", and that the locked financial statements go back to Draft" if statements_affected
    "#{text}. I want to unlock."
  end

  # Allocate screen's "replace the existing entries?" popup (funds/_allocation_replace_modal): how many generated
  # entries the run deletes and from which formulas, that it creates them again, and what it leaves alone
  def allocation_run_replace_action_summary(replacement)
    period = allocation_run_replace_period(replacement)
    # Which formulas: "the 42 formulas this run uses (For: Accounting; tags: Fees)"
    scope = "For: #{replacement.rule_for.presence || 'Both'}"
    scope += "; tags: #{replacement.tag_list.split(',').map(&:strip).join(', ')}" if replacement.tag_list.present?
    deleted = "Entries generated for #{period} by the #{pluralize(replacement.formula_ids.size, 'formula')} this run uses (#{scope})."
    # Who last produced these figures, so the user knows whose numbers are being replaced
    if (last = replacement.last_run)
      deleted += " Last run over these dates: ##{last.id} on #{l(last.created_at.to_date)} by #{last.user&.full_name}."
    end
    fs_action_summary([
                        ["red", "ti-trash", "#{allocation_run_replace_count(replacement)} deleted", deleted],
                        ["green", "ti-refresh", "Created again",
                         "The run regenerates them from today's data and formulas, so figures can change"],
                        ["grey", "ti-hand-stop", "Not touched",
                         "Entries entered or imported by hand, and entries from formulas outside this run, stay as they are"]
                      ], intro_action: "Delete and re-run")
  end

  # The "I understand" checkbox label of that popup ("Delete and re-run" stays disabled until it is ticked)
  def allocation_run_replace_acknowledgement(replacement)
    "I understand that the #{allocation_run_replace_count(replacement)} generated for #{allocation_run_replace_period(replacement)} " \
      "will be deleted and created again, and I want to proceed."
  end

  # "01/01/2026 – 31/03/2026" — the period the popup talks about
  def allocation_run_replace_period(replacement)
    "#{l(replacement.start_date)} – #{l(replacement.end_date)}"
  end

  private

  # "12,480 account entries" / "1 account entry"
  def allocation_run_replace_count(replacement)
    count = replacement.entry_count
    "#{number_with_delimiter(count)} account #{count == 1 ? 'entry' : 'entries'}"
  end

  # "#101 (01/01/2026 – 31/03/2026) and #103 (…)", capped at UNLOCK_RUNS_LISTED names
  def allocation_run_unlock_list(runs)
    labels = runs.first(UNLOCK_RUNS_LISTED).map { |run| "##{run.id} (#{l(run.start_date)} – #{l(run.end_date)})" }
    labels << "#{runs.size - UNLOCK_RUNS_LISTED} more" if runs.size > UNLOCK_RUNS_LISTED
    labels.to_sentence
  end
end
