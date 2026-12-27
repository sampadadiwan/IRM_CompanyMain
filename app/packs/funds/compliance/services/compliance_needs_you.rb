# ⑥ What waits for this person, most urgent first, worked out from the data on every view: nothing is stored and there
# is nothing to dismiss, so a row leaves by itself when the work is done (D8).
#
#   1 overdue items                          — whoever has it, and the owner and approvers (E42)
#   2 items that came back, are theirs, or are nobody's yet — nobody's go to editors
#   3 requests they can decide               — one row
#   4 checks that stopped                    — editors; one row per fund and missing thing
#   5 their duties, overdue or due in 7 days
#   6 documents with facts to confirm        — editors; one row
#
# At most 8 rows; past that, "See all" opens each full list (E43).
# Worked examples H17, H18, E41–E45, X14 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceNeedsYou
  LIMIT = 8
  # A limit worked out from the fund's own figures (pro-rata) is not something a person fills in: the result says what it
  # is made of, so the row opens that instead of sending them to Setup (H17)
  LIMIT_ITSELF = "limit".freeze

  # id: the row's element id · badge: [text, colour, icon key, tooltip] · modal: opens in the remote_modal frame
  Row = Struct.new(:id, :badge, :title, :detail, :action, :action_icon, :path, :modal, keyword_init: true)

  # The controller's own policy scopes, so this never widens what the reader may see (X14)
  # requests: the ones they can decide · readings: policy scope of DocumentReading
  def initialize(user, items:, requests:, fund_packs:, readings:, today: Time.zone.today)
    @user = user
    @items = items
    @requests = requests
    @fund_packs = fund_packs
    @readings = readings
    @today = today
    @setup = ComplianceEntitySetup.for(user.entity)
  end

  def rows
    @rows ||= [overdue_rows, open_rows, request_rows, stopped_rows, duty_rows, fact_rows].flatten.first(LIMIT)
  end

  # Everything waiting, including what is past the eighth row
  def total = counts.values.sum

  def more? = total > rows.size

  # E43: [label, count, path] of each kind that has something
  def see_all
    register = routes.compliance_home_path(tab: ComplianceHub.pane_id(:register))
    [["Register", counts[:overdue] + counts[:open], register],
     ["Approvals", counts[:requests], routes.compliance_home_path(tab: ComplianceHub.pane_id(:approvals))],
     ["Stopped checks", counts[:stopped], routes.compliance_entity_setup_path],
     ["Duties", counts[:duties], routes.compliance_home_path(tab: ComplianceHub.pane_id(:duties))],
     ["Facts to confirm", counts[:facts], routes.compliance_home_path(tab: ComplianceHub.pane_id(:facts))]].select { |_, n, _| n.positive? }
  end

  private

  def routes = Rails.application.routes.url_helpers

  def editor? = @editor ||= ComplianceAccess.editor?(@user)

  # The firm's compliance owner and its approvers are answerable for everybody's late items
  def answerable? = @setup.owner_id == @user.id || ComplianceAccess.approver?(@user)

  def counts
    @counts ||= { overdue: overdue.count, open: open_ones.count, requests: request_rows.size, stopped: stopped_rows.size, duties: duties.count,
                  facts: fact_rows.size }
  end

  # ── Register items ────────────────────────────────────────────────────────────────────────
  def overdue
    late = @items.needs_action.where(fix_by: ...@today)
    answerable? ? late : late.where(assignee_id: @user.id)
  end

  # Not late yet: theirs, or nobody's. One waiting for an approver is in the requests row instead
  def open_ones
    waiting = @items.needs_action.where(status: %w[open in_progress]).where("fix_by IS NULL OR fix_by >= ?", @today)
    editor? ? waiting.where(assignee_id: [@user.id, nil]) : waiting.where(assignee_id: @user.id)
  end

  def load_items(scope)
    scope.includes(:fund, :assignee, :first_result, :last_result, :approved_result, fund_compliance_pack: :compliance_pack_version)
         .order(:fix_by, :id).limit(LIMIT)
  end

  def overdue_rows
    load_items(overdue).map do |item|
      days = (@today - item.fix_by).to_i
      item_row(item, ["Overdue #{days(days)}", "danger", :overdue, "Fix by was #{I18n.l(item.fix_by)}"])
    end
  end

  # An accepted breach that came back first, then the rest by fix-by date
  def open_rows
    load_items(open_ones).sort_by { |i| i.reopened_reason ? 0 : 1 }.map do |item|
      badge = if item.reopened_reason
                ["Reopened", "danger", :reopened, "An approver had accepted this breach. #{item.reopened_text}"]
              elsif item.assignee_id == @user.id
                ["Yours", "info", :assign, "Assigned to you. Fix by #{item.fix_by ? I18n.l(item.fix_by) : 'no date'}"]
              else
                ["Unassigned", "info", :register, "Nobody is working on this breach yet"]
              end
      item_row(item, badge)
    end
  end

  def item_row(item, badge)
    who = if item.assignee_id == @user.id then "assigned to you"
          else item.assignee ? "with #{item.assignee.full_name}" : "nobody assigned"
          end
    Row.new(id: "needs_you_item_#{item.id}", badge:, title: item_title(item), detail: "#{item.fund.name} · since #{I18n.l(item.opened_on)} · #{who}",
            action: "Open", action_icon: :view, path: routes.compliance_register_item_path(item))
  end

  # "Single-investee concentration is ₹4.50 cr over the limit", "Minimum investment: Arun Mehta is new"
  def item_title(item)
    if item.reopened_reason && item.reopened_reason != "review_due" && item.approved_result && item.last_result
      changes = ComplianceFailures.new(item.last_result, item.check).changes_since(item.approved_result)
      return "#{item.check_name}: #{changes.sentence}" if changes
    end
    room = ComplianceRoom.new(item.last_result, item.check).text
    return "#{item.check_name} is #{room}#{' the limit' if room.end_with?('over')}" if room

    failing = ComplianceFailures.new(item.last_result, item.check)
    failing.rows.any? ? "#{item.check_name}: #{ComplianceFailures.names(failing.rows)}" : item.check_name
  end

  # ── Requests ──────────────────────────────────────────────────────────────────────────────
  def request_rows
    @request_rows ||= begin
      waiting = @requests.includes(:requested_by).order(:created_at).to_a
      waiting.empty? ? [] : [request_row(waiting)]
    end
  end

  def request_row(waiting)
    asked = waiting.map { |r| r.requested_by.full_name }.uniq
    oldest = waiting.first.created_at.to_date
    title = waiting.one? ? "1 request waits for your decision" : "#{waiting.size} requests wait for your decision"
    Row.new(id: "needs_you_requests", badge: [waiting_words((@today - oldest).to_i), "info", :approvals, "The oldest was asked on #{I18n.l(oldest)}"], title:,
            detail: "Asked by #{asked.first(3).to_sentence}#{" and #{asked.size - 3} more" if asked.size > 3}", action: "Review", action_icon: :approvals,
            path: routes.compliance_home_path(tab: ComplianceHub.pane_id(:approvals)))
  end

  # ── Checks that cannot run ────────────────────────────────────────────────────────────────
  # Three checks waiting for the same input of a fund are one piece of work, so they are one row
  def stopped_rows
    @stopped_rows ||= editor? ? stopped.group_by { |r| [r.fund_compliance_pack_id, r.working_hash["missing"].to_s] }.map { |(_, missing), rs| stopped_row(missing, rs) } : []
  end

  def stopped
    packs = @fund_packs.active.pluck(:id)
    ComplianceResult.current_for(packs).where(outcome: "could_not_check").includes(:compliance_pack_version, fund_compliance_pack: :fund).order(:id)
  end

  def stopped_row(missing, results)
    first = results.first
    names = results.map { |r| r.compliance_pack_version.check(r.check_key)&.dig("name") || r.check_key.humanize }
    subject = names.one? ? "#{names.first} can’t run" : "#{names.size} checks can’t run"
    action, icon, path = stopped_action(missing, first)
    Row.new(id: "needs_you_stopped_#{first.id}", badge: ["Stopped", "secondary", :could_not_check, "Could not check. Never counted as a pass"],
            title: "#{subject}#{stopped_reason(missing)}", detail: first.fund_compliance_pack.fund.name, action:, action_icon: icon, path:)
  end

  def stopped_reason(missing)
    return nil if missing.blank?

    missing == LIMIT_ITSELF ? ": its limit could not be worked out" : ": #{missing} is missing"
  end

  def stopped_action(missing, result)
    if missing.match?(/\brate for\b/i) then ["Add the rate", :new, routes.new_exchange_rate_path]
    elsif missing.present? && missing != LIMIT_ITSELF then ["Add it in Setup", :setup, routes.compliance_entity_setup_path]
    else ["Open", :view, routes.compliance_result_path(result)]
    end
  end

  # ── Duties ────────────────────────────────────────────────────────────────────────────────
  # A duty with no owner belongs to the firm's compliance owner, as the Duties grid says
  def duties
    owners = @setup.owner_id == @user.id ? [@user.id, nil] : [@user.id]
    ComplianceDuty.not_done.where(entity_id: @user.entity_id, fund_compliance_pack_id: @fund_packs.select(:id), owner_id: owners)
                  .where(due_on: ..(@today + ComplianceDuty::REMINDER_DAYS))
  end

  def duty_rows
    duties.includes(fund_compliance_pack: %i[fund compliance_pack_version]).order(:due_on, :id).limit(LIMIT).map do |duty|
      late = (@today - duty.due_on).to_i
      badge = late.positive? ? ["Overdue #{days(late)}", "danger", :overdue, "It was due on #{I18n.l(duty.due_on)}"] : [due_words(-late), "info", :calendar, "Due on #{I18n.l(duty.due_on)}"]
      # Only an editor can mark it done; the owner of a duty may be a viewer
      Row.new(id: "needs_you_duty_#{duty.id}", badge:, title: [duty.name, duty.period_key.presence].compact.join(", "), detail: "#{duty.fund_compliance_pack.fund.name} · duty",
              **(editor? ? { action: "Mark done", action_icon: :done, path: routes.mark_done_compliance_duty_path(duty), modal: true } : duty_link))
    end
  end

  def duty_link = { action: "Open", action_icon: :view, path: routes.compliance_home_path(tab: ComplianceHub.pane_id(:duties)) }

  def due_words(left) = left.zero? ? "Due today" : "Due in #{days(left)}"

  # ── Facts ─────────────────────────────────────────────────────────────────────────────────
  def fact_rows
    @fact_rows ||= begin
      waiting = editor? ? waiting_readings : DocumentReading.none
      n = waiting.count
      n.zero? ? [] : [fact_row(waiting, n)]
    end
  end

  # The newest reading of each document and input that still has a fact nobody confirmed (as the digest counts them)
  def waiting_readings
    newest = @readings.group(:document_id, :input_key).maximum(:id).values
    DocumentReading.where(id: newest, status: %w[read failed]).where(id: DocumentFact.where(status: %w[ai_read not_found]).select(:document_reading_id))
  end

  def fact_row(waiting, count)
    oldest = waiting.minimum(:created_at).to_date
    names = waiting.includes(:document).order(:created_at).limit(2).filter_map { |r| r.document&.name }
    Row.new(id: "needs_you_facts", badge: [waiting_words((@today - oldest).to_i), "info", :fact, "The document has been read; a person must confirm what it says"],
            title: count == 1 ? "1 document has facts to confirm" : "#{count} documents have facts to confirm", detail: names.join(", "), action: "Check facts", action_icon: :view,
            path: routes.compliance_home_path(tab: ComplianceHub.pane_id(:facts)))
  end

  def waiting_words(waited) = waited.zero? ? "New today" : "Waiting #{days(waited)}"

  def days(count) = "#{count} #{count == 1 ? 'day' : 'days'}"
end
