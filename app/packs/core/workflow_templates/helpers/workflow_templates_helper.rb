module WorkflowTemplatesHelper
  # Acronyms that `humanize` would lower-case ("Investor kyc", "Kpi report")
  WORKFLOWABLE_TYPE_ACRONYMS = /\b(kyc|kpi)\b/i

  # Readable name for a workflowable type: "CapitalCall" -> "Capital call", "InvestorKyc" -> "Investor KYC".
  # Used wherever a record type is shown to a user, instead of the class name ("Capitalcall").
  def workflowable_type_label(type)
    return "" if type.blank?

    type.to_s.underscore.humanize.gsub(WORKFLOWABLE_TYPE_ACRONYMS, &:upcase)
  end

  # The "Immediate Actions" body for the shared confirm popup (confirm#popup data-msg): an intro bar, then
  # one tinted card per effect. Same layout as the KYC Request Updates popup (action_summary_modal.scss);
  # tints must be the stylesheet's: blue / amber / green / purple / red / grey.
  # cards: [[tint, icon, title, description], ...] — built with tag helpers, so every string is escaped.
  def workflow_action_summary(cards, action:)
    intro = tag.div(class: "action-summary__intro") do
      tag.div("Immediate Actions", class: "fw-bold text-dark") +
        tag.div(safe_join(["The following will happen when you click ", tag.strong("Proceed"), " to #{action}:"]), class: "text-muted")
    end
    items = cards.compact.map do |tint, icon, title, desc|
      tag.div(class: "action-summary__item action-summary__item--#{tint}") do
        tag.span(tag.i(class: "ti #{icon}"), class: "action-summary__icon") +
          tag.div(tag.div(title, class: "action-summary__title") + tag.div(desc, class: "action-summary__desc"))
      end
    end
    intro + tag.div(safe_join(items), class: "action-summary__list")
  end

  # Remind / Resend email: what WorkflowInstancesController#send_reminder does
  def workflow_remind_summary(instance)
    step = instance.current_step_data&.dig(:name) || "the current step"
    workflow_action_summary([
                              ["blue", "ti-mail-forward", "Approvers who haven't answered are emailed",
                               "Each approver on \"#{step}\" who hasn't responded yet gets a reminder"],
                              ["grey", "ti-history", "Logged", "Each reminder is recorded in the workflow's history"]
                            ], action: "send the reminder")
  end

  # Reset: what WorkflowInstanceReset does (plus the re-check WorkflowInstancesController#reset runs on a journey)
  def workflow_reset_summary(instance)
    first_step = instance.snapshot_steps.first || {}
    first = first_step[:name] || "step 1"
    workflow_action_summary([
                              ["amber", "ti-rotate", "Back to the first step", "The workflow restarts at \"#{first}\""],
                              ["red", "ti-message-x", "Answers cleared", "Every response so far is archived — approvers answer again"],
                              # WorkflowStepActorNotifier emails the first step's actors; a journey whose first
                              # step is an automatic check has none, so promising an email there would be wrong
                              (["blue", "ti-mail", "First-step approvers emailed", "They are asked to respond again"] if Array(first_step[:actor_ids]).any?),
                              (if instance.evaluated
                                 ["green", "ti-refresh", "Journey re-checked",
                                  "The record's data then decides which step it is really on"]
                               end)
                            ], action: "reset")
  end

  # Archive: what WorkflowArchiver does (status archived; nothing is deleted)
  def workflow_archive_summary(instance)
    record = instance.workflowable.respond_to?(:workflow_display_name) ? instance.workflowable.workflow_display_name : "the record"
    workflow_action_summary([
                              ["grey", "ti-player-stop", "The workflow stops", "No more steps, reminders or sign-offs"],
                              ["amber", "ti-eye-off", "Off the record's page", "Its step bar no longer shows on #{record}"],
                              ["green", "ti-history", "History kept", "Responses and the audit trail stay on this page"]
                            ], action: "archive")
  end

  # What a workflow run is on, in words, for the instances list's "Current task" column:
  #   active   -> the current step's name ("Collect payments"), falling back to "Step 3"
  #   complete -> "All done"
  #   rejected -> "Stopped at <step>"
  #   archived -> "—"
  # The bare step number told nobody anything, and read oddly next to "Complete" ("Complete · Step 1").
  def workflow_instance_task_label(instance)
    # The current step's name from the run's frozen snapshot, not the (possibly edited) template
    name = instance.current_step_data&.dig(:name).presence || "Step #{instance.current_step_position}"
    case instance.status
    when "active" then name
    when "complete" then "All done"
    when "rejected" then "Stopped at #{name}"
    else "—"
    end
  end

  # [label, id] for the actor / owner selects in template and step forms: staff of the current
  # entity — employees plus Fund Advisors, wherever they are switched (H7; EntityStaff). Memoised per
  # request, since a template form renders one select per step.
  def entity_users_for_select
    @entity_users_for_select ||= EntityStaff.picker_options(current_user.entity)
  end

  # Confirmation text for the Enable/Disable button, on the template list and the template page.
  # Spells out both halves of the switch, because the half people get wrong is what happens to work
  # that is already under way: nothing. For a journey template it also says what new records lose —
  # the whole journey, since the step bar only exists where an instance was launched.
  #
  # The rules are kept, and they are not inert in isolation: disabling moves the records they matched
  # on to whatever comes next in the chain. That successor is named here, at the moment of the
  # decision, because it is the one consequence an admin cannot see from this page.
  def workflow_template_toggle_message(template)
    unless template.enabled
      return "\"#{template.name}\" will be used again: records created from now on can be assigned " \
             "and launched on it. Records created while it was disabled are not given one retrospectively."
    end

    records = template.workflowable_type.present? ? template.workflowable_type.underscore.humanize.downcase.pluralize : "records"
    journey = template.journey? ? " New #{records} will have no journey at all — no step bar and no task reminders." : ""
    rules = template.workflow_auto_assignment_rules.size
    inert = rules.positive? ? " Its #{pluralize(rules, 'auto-assignment rule')} will be kept but go dormant.#{workflow_template_successor_sentence(template)}" : ""

    "\"#{template.name}\" will no longer be used for new work: it will not be auto-assigned, " \
      "will not appear in the Launch Workflow picker, and cannot be launched.#{inert}#{journey} " \
      "Workflows already running on it carry on exactly as they are — they follow the snapshot taken " \
      "when they launched. You can enable it again at any time."
  end

  # What takes over once this template's rules go dormant. Three outcomes, worded apart because they
  # mean different things to the records involved:
  #   a catch-all successor  — everything the dormant rule matched goes there instead
  #   a conditional one      — some of those records go there, the rest get nothing
  #   nothing live behind it — they get no workflow at all
  def workflow_template_successor_sentence(template)
    # The rule that runs first is the one whose records are most at stake, so its chain is the one to
    # report on — a template's rules are all one type in practice, but nothing enforces that.
    rule  = template.workflow_auto_assignment_rules.min_by { |r| [r.priority, r.id] }
    chain = workflow_rule_chain_for(rule) if rule
    return "" if chain.blank?

    successor = chain.successor_for(rule)
    return " Records that matched #{rules_pronoun(template)} will then match no other rule, so they will get no workflow." if successor.blank?

    name = successor.workflow_template.name
    if chain.certain_successor?(rule)
      " Records that matched #{rules_pronoun(template)} will fall through to \"#{name}\" instead."
    else
      " Records that matched #{rules_pronoun(template)} will fall through to \"#{name}\" where they also " \
        "meet its conditions, and otherwise get no workflow."
    end
  end

  # The chain for a rule's entity and type, built once per page: the templates list asks for every row,
  # and each new chain re-read the same rules (one query per row). Held on the view, so per request.
  def workflow_rule_chain_for(rule)
    @workflow_rule_chains ||= {}
    @workflow_rule_chains[[rule.entity_id, rule.workflowable_type]] ||= WorkflowRuleChain.for_rule(rule)
  end

  # Status of one rule in the rules table: whether it can ever win, and when it cannot, why.
  # A shadowed rule's blocker is linked, because it almost always lives on another template's page —
  # which is exactly why shadowing was invisible before.
  def workflow_rule_status_badge(finding)
    return nil if finding.blank? # a rule outside any chain we built — say nothing rather than guess

    case finding.status
    when :active
      tag.span("Active", class: "badge bg-success-subtle text-success border border-success-subtle")
    when :dormant
      tag.span("Dormant", class: "badge bg-secondary-subtle text-secondary border border-secondary-subtle",
                          data: { bs_toggle: "tooltip",
                                  bs_title: "This template is disabled, so the rule is skipped and the " \
                                            "next matching rule for this type applies. It resumes unchanged " \
                                            "when the template is enabled." })
    when :orphaned
      tag.span("No template", class: "badge bg-danger-subtle text-danger border border-danger-subtle",
                              data: { bs_toggle: "tooltip",
                                      bs_title: "This rule points at a template that no longer exists, so it " \
                                                "is skipped. Delete it." })
    when :shadowed
      badge = tag.span("Shadowed",
                       class: "badge bg-warning-subtle text-warning-emphasis border border-warning-subtle",
                       data: { bs_toggle: "tooltip",
                               bs_title: "An earlier rule always matches first, so no record ever reaches " \
                                         "this one. Give the earlier rule conditions, raise its priority " \
                                         "number, or delete it." })
      blocker = tag.span(workflow_rule_blocker_link(finding.blocker), class: "d-block small text-muted mt-1")
      safe_join([badge, blocker])
    end
  end

  # "by <template> (priority N)" — the blocking rule named, and reachable
  def workflow_rule_blocker_link(blocker)
    safe_join(["by ",
               link_to(blocker.workflow_template.name, workflow_template_path(blocker.workflow_template)),
               " (priority #{blocker.priority})"])
  end

  private

  def rules_pronoun(template)
    template.workflow_auto_assignment_rules.size == 1 ? "it" : "them"
  end
end
