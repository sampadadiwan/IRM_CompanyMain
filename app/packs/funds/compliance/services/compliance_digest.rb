# ⑨ The daily digest of one firm, cut to what each reader may see: only when something changed or a duty is overdue (E45).
# The facts are gathered once (#initialize … #facts), then #for_user keeps the lines about funds that reader can open (X10).
# A line is a hash — text, fund_id, fund, path — so the email can group by fund and link each one (H11). Lines about the
# firm as a whole (facts waiting, versions, reassignments — E2, E75, E112, E113, E135) have no fund and go to every reader.
# Told once, on the day it happens: new and closed breaches, reopened ones (notes left by the run and the 08:00 job — H12),
# checks that stopped being checked (H10, E24, E25), and figures that became close to their limit (E27).
# Summary line as H29: "3 new breaches, 1 needs review, 1 duty due in 7 days".
# H10–H12, E24–E27, X10 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceDigest
  Digest = Struct.new(:summary, :lines, keyword_init: true) do
    delegate :empty?, to: :lines
  end

  def initialize(entity, as_of)
    @entity = entity
    @date = as_of
    @setup = ComplianceEntitySetup.for(entity)
    @since = @setup.last_digest_on || (@date - 1.day)
    @fund_names = Fund.where(entity_id: entity.id).pluck(:id, :name).to_h
  end

  # The digest as this reader should get it; empty when nothing in it is about a fund they can see
  def for_user(user)
    fund_ids = ComplianceAccess.fund_ids(user).to_set
    mine = facts.select { |f| f[:fund_id].nil? || fund_ids.include?(f[:fund_id]) }
    parts = [count_part(mine, :new_breach, "new breach", "new breaches"), count_part(mine, :needs_review, "needs review", "needs review"), due_part(mine)].compact
    # A duty that is only coming up is counted in the summary, not listed (as before)
    lines = combine_counts(mine.reject { |f| f[:kind] == :duty_due }).map { |f| line(f) }
    Digest.new(summary: parts.join(", ").presence || (lines.any? ? pluralize(lines.size, "update", "updates") : nil), lines:)
  end

  private

  # Everything that could be said today: { kind:, text:, fund_id:, path: }
  def facts
    @facts ||= new_breaches + notes + stopped_and_close + needs_review + closed + unclassified + duties + waiting_readings
  end

  def routes = Rails.application.routes.url_helpers

  def fact(kind, text, fund_id: nil, path: nil, **extra)
    { kind:, text:, fund_id:, path:, **extra }
  end

  def line(fact)
    { "text" => fact[:text], "fund_id" => fact[:fund_id], "fund" => @fund_names[fact[:fund_id]], "path" => fact[:path] }
  end

  def items
    ComplianceRegisterItem.where(entity_id: @entity.id).includes(:first_result, fund_compliance_pack: :compliance_pack_version)
  end

  def new_breaches
    items.where("opened_on > ? AND opened_on <= ?", @since, @date).map { |i| fact(:new_breach, "New breach: #{i.check_name}", fund_id: i.fund_id, path: routes.compliance_register_item_path(i)) }
  end

  def closed
    items.where("closed_on > ? AND closed_on <= ?", @since, @date).map do |i|
      fact(:closed, "#{i.closed_label}: #{i.check_name}", fund_id: i.fund_id, path: routes.compliance_register_item_path(i))
    end
  end

  # One-off notes, sent once: plain text about the firm, or a hash about one fund (ComplianceRegisterItem#digest_note)
  def notes
    Array(@setup.digest_notes).map { |n| n.is_a?(Hash) ? fact(:note, n["text"], fund_id: n["fund_id"], path: n["path"]) : fact(:note, n.to_s) }
  end

  # Results since the last digest, against the ones before it, so each change is told on one day only
  def stopped_and_close
    fresh.filter_map do |r|
      check = r.compliance_pack_version.check(r.check_key)
      name = check&.dig("name") || r.working_hash["check_name"] || r.check_key.humanize
      before = previous[[r.fund_compliance_pack_id, r.check_key]]
      if r.outcome == "could_not_check"
        # E24: told yesterday already; E25: a check that never worked is told once
        next if before&.outcome == "could_not_check"

        missing = r.working_hash["missing"]
        reason = missing.present? ? "#{missing} is missing" : r.message.to_s.sub(/\ACould not check — /, "")
        fact(:stopped, "Stopped: #{name}#{" — #{reason}" if reason.present?}", fund_id: r.compliance_run.fund_id, path: routes.compliance_result_path(r))
      elsif (room = ComplianceRoom.new(r, check)).close?
        # E27: 22.00% yesterday, 24.07% today
        next if before && ComplianceRoom.new(before, before.compliance_pack_version.check(before.check_key)).close?

        fact(:close, "Close to limit: #{name} — #{room.text}", fund_id: r.compliance_run.fund_id, path: routes.compliance_result_path(r))
      end
    end
  end

  def needs_review
    fresh.select { |r| r.outcome == "needs_review" }.map do |r|
      name = r.compliance_pack_version.check(r.check_key)&.dig("name") || r.check_key.humanize
      fact(:needs_review, "Needs review: #{name}", fund_id: r.compliance_run.fund_id, path: routes.compliance_result_path(r))
    end
  end

  # The latest result of each check, when a run since the last digest wrote it
  def fresh
    @fresh ||= begin
      active = FundCompliancePack.active.where(entity_id: @entity.id).pluck(:id)
      ComplianceResult.current_for(active).includes(:compliance_run, :compliance_pack_version).to_a.select { |r| r.compliance_run.run_date > @since }
    end
  end

  # What each of those checks showed when the last digest went out
  def previous
    @previous ||= begin
      asked = fresh.select { |r| %w[could_not_check pass].include?(r.outcome) }
      ids = ComplianceResult.joins(:compliance_run).where(fund_compliance_pack_id: asked.map(&:fund_compliance_pack_id).uniq, check_key: asked.map(&:check_key).uniq)
                            .where(compliance_runs: { run_date: ..@since }).group(:fund_compliance_pack_id, :check_key).maximum(:id).values
      ComplianceResult.where(id: ids).includes(:compliance_pack_version).index_by { |r| [r.fund_compliance_pack_id, r.check_key] }
    end
  end

  def unclassified
    FundCompliancePack.active.where(entity_id: @entity.id, classification: [nil, ""]).includes(:compliance_pack).map do |fp|
      fact(:unclassified, "#{fp.pack_name}: no classification — no checks run", fund_id: fp.fund_id, path: routes.fund_compliance_pack_path(fp))
    end
  end

  # Duties are counted per fund here and added up per reader (#combine_counts), so a count never includes a hidden fund
  def duties
    open_duties = ComplianceDuty.where(entity_id: @entity.id).joins(:fund_compliance_pack)
    pending = open_duties.where(done_on: nil)
    path = routes.compliance_home_path(tab: ComplianceHub.pane_id(:duties))
    due = pending.where(due_on: @date..(@date + ComplianceDuty::REMINDER_DAYS.days)).group("fund_compliance_packs.fund_id")
    nearest = due.minimum(:due_on)
    overdue = pending.where(due_on: ...@date).group("fund_compliance_packs.fund_id").count
    # E108: bulk event duties in one line
    fresh_events = open_duties.where(subject_type: "Investor").where("compliance_duties.created_at > ?", @since.end_of_day).group("fund_compliance_packs.fund_id").count
    due.count.map { |fund_id, n| fact(:duty_due, nil, fund_id:, count: n, on: nearest[fund_id]) } +
      overdue.map { |fund_id, n| fact(:duty_overdue, nil, fund_id:, count: n, path:) } +
      fresh_events.map { |fund_id, n| fact(:investor_duties, nil, fund_id:, count: n, path:) }
  end

  # "2 duties overdue", "312 new investors — 312 due-diligence duties": one line for all the reader's funds
  def combine_counts(mine)
    counted, plain = mine.partition { |f| f[:count] }
    plain + counted.group_by { |f| f[:kind] }.map do |kind, rows|
      n = rows.sum { |f| f[:count] }
      text = if kind == :duty_overdue
               "#{pluralize(n, 'duty', 'duties')} overdue"
             else
               "#{pluralize(n, 'new investor', 'new investors')} — #{pluralize(n, 'due-diligence duty', 'due-diligence duties')}"
             end
      fact(kind, text, path: rows.first[:path])
    end
  end

  # E75: documents waiting for next month's reading cap; E135: facts waiting for a person, with their age
  def waiting_readings
    path = routes.compliance_home_path(tab: ComplianceHub.pane_id(:facts))
    out = []
    capped = DocumentReading.where(entity_id: @entity.id, status: "capped").count
    out << fact(:capped, "#{pluralize(capped, 'document', 'documents')} waiting — cap reached", path:) if capped.positive?

    current = DocumentReading.where(entity_id: @entity.id).group(:document_id, :input_key).maximum(:id).values
    waiting = DocumentReading.where(id: current, status: %w[read failed])
                             .where(id: DocumentFact.where(entity_id: @entity.id, status: %w[ai_read not_found]).select(:document_reading_id))
    return out unless waiting.exists?

    days = (@date - waiting.minimum(:created_at).to_date).to_i
    out << fact(:facts, "#{pluralize(waiting.count, 'document', 'documents')} with facts to confirm — facts waiting #{pluralize(days, 'day', 'days')}", path:)
  end

  def count_part(mine, kind, one, many)
    n = mine.count { |f| f[:kind] == kind }
    n.positive? ? pluralize(n, one, many) : nil
  end

  def due_part(mine)
    due = mine.select { |f| f[:kind] == :duty_due }
    return nil if due.empty?

    days = (due.pluck(:on).min - @date).to_i
    "#{pluralize(due.sum { |f| f[:count] }, 'duty', 'duties')} due in #{pluralize(days, 'day', 'days')}"
  end

  def pluralize(n, one, many)
    "#{n} #{n == 1 ? one : many}"
  end
end
