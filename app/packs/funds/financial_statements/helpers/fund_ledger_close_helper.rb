# fund-ledger-simplify K1 / K2 / K9 (mocks/simplify/01_close.html, 07_setup.html): helpers for the Close the period page and
# the Setup page. Theme colours only; the confirm popups use the shared action-summary layout (fs_action_summary).
module FundLedgerCloseHelper
  # "Why" for each close step, shown as a tooltip beside the step's title ("What to do" is always on the page)
  CLOSE_STEP_WHY = {
    "recorded" => "The ledger can't see an uploaded row that no rule places, or a dividend from a portfolio company (it doesn't read " \
                  "those). These are the only gaps CapHive can detect.",
    "journals" => "Only approved journals count. A waiting one changes no figure, so the statements would leave it out.",
    "bank" => "CapHive works the bank out from every event. The real bank statement proves nothing was missed.",
    "generated" => "Generating works every figure out again from today's records. Regenerate after uploading entries or approving journals.",
    "checks" => "Each check compares two figures that must agree. A failed check keeps Lock off.",
    "locked" => "Locked figures are what investors and auditors rely on. They never change unless the period is unlocked, and " \
                "the audit support Excel is filed automatically."
  }.freeze

  # A close step's title row: the number (a tick when done), the title, the status badge and the "why" tooltip
  def fl_close_step_title(step, badge)
    safe_join([
      fl_step_badge(step.number, done: step.done),
      tag.span("#{step.number} · #{step.title}", class: "fw-semibold"),
      badge,
      tag.i(class: "ti ti-info-circle text-muted", data: { bs_toggle: "tooltip" }, title: "Why: #{CLOSE_STEP_WHY[step.key]}")
    ].compact, " ")
  end

  # A status badge in the theme's colours: success (done), danger (needs you), info (waiting on someone), secondary (not yet)
  def fl_close_badge(text, tint, icon)
    tag.span(safe_join([tag.i(class: "ti #{icon}"), text], " "), class: "badge bg-#{tint}-subtle text-#{tint}")
  end

  # The comparison result of one stored check: Agree / the difference / skipped with why
  def fl_close_check_result(check, fund)
    case check["status"]
    when "passed" then fl_close_badge("Agree", "success", "ti-equal")
    when "failed" then fl_close_badge("#{fs_amount(check['diff'].to_d.abs, fund, decimals: 2)} apart", "danger", "ti-alert-triangle")
    else fl_close_badge("Skipped", "secondary", "ti-circle-minus")
    end
  end

  # The locked allocation run covering a statement set — the allocation runs' Unlock takes the set back to Draft
  def fl_close_locked_run(statement, runs)
    runs.find { |run| run.start_date <= statement.end_date && run.end_date >= statement.start_date }
  end

  # "Unlock" for a locked set: the allocation run's unlock (it unlocks every locked run over the period and takes the
  # locked sets back to Draft, telling Fund accounting) — confirmed first with the action-summary popup, whose
  # "I understand" box must be ticked before Proceed is enabled (as on Previous Runs)
  def fl_close_unlock_button(statement, run, id:, label: "Unlock")
    button_to unlock_allocation_run_path(run), method: :patch, class: "btn btn-sm btn-outline-danger", form_class: "d-inline", id:,
                                               data: { turbo: false, action: "click->confirm#popup", method: :patch,
                                                       title: "Unlock #{statement.period_label}?",
                                                       msg: fs_unlock_action_summary([statement], runs_text: "The allocation runs over #{statement.period_label}"),
                                                       acknowledge: allocation_run_unlock_acknowledgement(statements_affected: true) } do
      safe_join([tag.i(class: "ti ti-lock-open"), label], " ")
    end
  end

  # A bank reconciliation amount with Dr / Cr as the bank's balance reads (the bank is an asset: Dr when positive)
  def fl_close_bank_balance(cents, fund)
    # Dr / Cr only on the India site (Tally); the US site shows the plain figure (K10, FundLedgerAccountsHelper#fla_india?)
    return fs_amount(cents.to_d, fund, decimals: 2) unless fla_india?

    "#{fs_amount(cents.to_d.abs, fund, decimals: 2)} #{cents.to_d.negative? ? 'Cr' : 'Dr'}"
  end
end
