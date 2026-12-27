# ⑩ Newcomer guidance (Phase 5): the words come from one glossary (config/locales/compliance.en.yml,
# D15) so a tooltip, a page intro and the user guide never say different things. Only existing pieces
# are used — the tooltip icon, the explainer alert, the user-guide button (D16).
# Worked examples H86, H88, H90, H92, E184, E185 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
module ComplianceGuidanceHelper
  GUIDE = "compliance_monitoring_user_guide".freeze

  # Which section bar pill is active (H89). The page's guide is ComplianceHelp::PAGES
  PAGE_SECTIONS = {
    "compliance_home" => :home, "fund_compliance_packs" => :home, "compliance_results" => :register, "compliance_register_items" => :register,
    "compliance_requests" => :approvals, "compliance_duties" => :duties, "document_facts" => :facts, "compliance_packs" => :packs,
    "compliance_pack_versions" => :packs, "compliance_check_drafts" => :packs, "compliance_entity_setups" => :setup
  }.freeze

  # H89: counts on the section bar — open items, duties due or overdue, facts waiting. Memoised per request.
  def compliance_section_counts
    @compliance_section_counts ||= begin
      today = Time.zone.today
      fp_ids = policy_scope(FundCompliancePack).select(:id)
      {
        open: policy_scope(ComplianceRegisterItem).needs_action.count,
        approvals: compliance_requests_to_decide.count,
        due: ComplianceDuty.where(entity_id: current_user.entity_id, fund_compliance_pack_id: fp_ids, done_on: nil)
                           .where(due_on: ..(today + ComplianceDuty::REMINDER_DAYS)).count,
        facts: DocumentFact.where(document_reading_id: policy_scope(DocumentReading).select(:id)).where.not(status: "confirmed").count
      }
    end
  end

  def compliance_requests_to_decide
    ComplianceAccess.to_decide(current_user, policy_scope(ComplianceRequest))
  end

  # H88: the info-circle tooltip with the glossary's wording for a term
  def cmp_term(key)
    cmp_tip(t("compliance.glossary.#{key}"))
  end

  # H19, E46, E47: "How this page works", beside every page title. Opens the page's guide in the remote modal
  def cmp_guide_button(page = nil)
    page ||= ComplianceHelp.page_for(controller_name, action_name)
    cmp_help_link(page, t("compliance.help.button"), id: "guide_btn_#{page}") if page
  end

  # H21: "What do these mean?" beside a list with results or statuses (list: one of ComplianceHelp::MEANINGS)
  def cmp_meanings_button(list)
    cmp_help_link(list, t("compliance.help.meanings_button"), id: "meanings_btn_#{list}")
  end

  # The popup shows the same badges as the page it explains
  def cmp_meaning_badge(list, meaning)
    return cmp_badge(meaning.label, *ComplianceUiHelper::CMP_DUTY_STATES.fetch(meaning.key).drop(1)) if list == "duty_states"
    return cmp_badge(meaning.label, ComplianceUiHelper::CMP_ITEM_STATUSES.fetch(meaning.key).last) if list == "statuses"
    return cmp_outcome_badge(meaning.key) if ComplianceUiHelper::CMP_OUTCOMES.key?(meaning.key)

    cmp_badge(meaning.label, *(meaning.key == "close" ? ["info", :room] : ["secondary", :approve]))
  end

  # H22: the data a button needs to say what it will do before it does it (confirm#popup with action-summary cards).
  # http_method is the button's own: the popup sends the form again, as a delete unless told otherwise
  def cmp_confirm(key, http_method:, **vars)
    words = ComplianceHelp.confirm(key, **vars)
    { action: "click->confirm#popup", title: words.title, method: http_method, msg: action_summary(words.cards, action: words.button) }
  end

  # E48: who can make changes, for someone who can only read
  def cmp_editor_names
    editors = User.where(entity_id: current_user.entity_id, active: true).includes(:roles, :entity).order(:id).select { |u| ComplianceAccess.editor?(u) }
    names = editors.first(5).map(&:full_name)
    names << "#{editors.size - 5} more" if editors.size > 5
    names.to_sentence.presence || "nobody yet"
  end

  def cmp_help_link(page, label, id:)
    link_to compliance_help_path(page), id:, class: "btn btn-sm btn-outline-primary d-inline-flex align-items-center text-nowrap", data: { turbo_frame: "remote_modal" } do
      safe_join([cmp_icon(:help), label])
    end
  end

  # H92 / R160: "Step by step, from your records as they stood at the 02:00 IST run on 06/11/2026" —
  # nightly runs name the firm's 02:00; Run now names its own start time
  def cmp_how_we_checked_subtitle(run, time_zone)
    return nil unless run

    tz = time_zone.presence || "Asia/Kolkata"
    started = (run.created_at || Time.current).in_time_zone(tz)
    key = run.trigger == "nightly" ? "subtitle_nightly" : "subtitle_manual"
    time = run.trigger == "nightly" ? format("%02d:00", ComplianceScheduleJob::RUN_HOUR) : l(started, format: :time_only)
    t("compliance.how_we_checked.#{key}", time:, zone: started.strftime("%Z"), date: l(run.run_date))
  end

  # H86 / E184 / E185: which run the page's results come from, and when the next one is
  def cmp_timing_banner(setup, last_success:, failed_since: false)
    tz = setup&.time_zone.presence || "Asia/Kolkata"
    now = Time.current.in_time_zone(tz)
    zone = now.strftime("%Z")
    run_time = format("%02d:00", ComplianceScheduleJob::RUN_HOUR)
    if last_success.nil?
      text = t("compliance.timing.none", time: run_time, zone:)
      css = nil
    elsif failed_since || last_success.finished_at.nil? || last_success.finished_at < ComplianceRun::STALE_AFTER.ago
      done = last_success.created_at.in_time_zone(tz)
      text = t("compliance.timing.stale", date: l(done.to_date), time: l(done, format: :time_only), zone:)
      css = "alert-warning"
    else
      next_run = now.hour < ComplianceScheduleJob::RUN_HOUR ? now.to_date : now.to_date + 1
      time = last_success.trigger == "nightly" ? run_time : l(last_success.created_at.in_time_zone(tz), format: :time_only)
      text = t("compliance.timing.latest", time:, zone:, date: l(last_success.run_date), next_date: l(next_run), next_time: run_time)
      css = nil
    end
    # Normal and "no results yet": a small muted line under the intro. Stale (E185): the amber box,
    # because it needs attention.
    if css
      tag.div(class: "alert #{css} d-flex align-items-center gap-2 py-2 small", id: "timing_banner") do
        safe_join([tag.i(class: "ti ti-clock"), text])
      end
    else
      tag.p(class: "text-muted small d-flex align-items-center gap-1 mb-3", id: "timing_banner") do
        safe_join([tag.i(class: "ti ti-clock"), text])
      end
    end
  end

  # R160 / D: results stored before structured steps (R113) only carry text lines. Turn each into the same
  # numbered step the new results show — "Corpus = ₹375.72 cr" → label + value; "Investable funds =
  # A − B = C" → label, calculation, value; "41.91% > 25% → Breach" → the result row. A line that only
  # restates a value ("₹2.00 cr = ₹2.00 cr") is dropped. Nothing is recomputed.
  def cmp_steps_from_lines(lines)
    n = 0
    Array(lines).filter_map do |raw|
      text = raw.to_s.strip.sub(/ · \d+ earlier not checked/, "")
      next if text.empty?

      step = if (m = text.match(/\A(.+?)\s*(?:→|->)\s*(Pass|Breach|Warning.*|Needs review)\z/))
               { "label" => "Result", "calc" => m[1], "value" => m[2].start_with?("Pass") ? "Pass" : m[2], "final" => true }
             elsif (m = text.match(/\A([^=:]+?):\s*(.+?)\s*=\s*([^=]+)\z/)) || (m = text.match(/\A([^=]+?)\s*=\s*(.+)\s*=\s*([^=]+)\z/))
               { "label" => m[1].strip, "calc" => m[2].strip, "value" => m[3].strip }
             elsif (m = text.match(/\A([^=]+?)\s*=\s*([^=]+)\z/))
               next if m[1].strip == m[2].strip

               { "label" => m[1].strip, "value" => m[2].strip }
             else
               { "label" => text }
             end
      n += 1
      step.merge("n" => n)
    end
  end

  # The timing banner for the whole firm (home, register) or one fund (its compliance page)
  def cmp_runs_timing_banner(fund: nil)
    runs = fund ? ComplianceRun.where(fund_id: fund.id) : ComplianceRun.where(entity_id: current_user.entity_id)
    last = runs.where(status: "succeeded").order(:created_at, :id).last
    failed = last.present? && runs.where(status: "failed").exists?(["created_at > ?", last.created_at])
    cmp_timing_banner(ComplianceEntitySetup.for(current_user.entity), last_success: last, failed_since: failed)
  end

  # "The next run is on 28/12/2026 at 02:00 IST." (H18)
  def cmp_next_run_sentence
    now = Time.current.in_time_zone(ComplianceEntitySetup.for(current_user.entity).time_zone.presence || "Asia/Kolkata")
    date = now.hour < ComplianceScheduleJob::RUN_HOUR ? now.to_date : now.to_date + 1
    "The next run is on #{l(date)} at #{format('%02d:00', ComplianceScheduleJob::RUN_HOUR)} #{now.strftime('%Z')}."
  end

  # "tonight at 02:00 IST" for empty states (E188)
  def cmp_next_run_words(setup)
    tz = setup&.time_zone.presence || "Asia/Kolkata"
    { time: format("%02d:00", ComplianceScheduleJob::RUN_HOUR), zone: Time.current.in_time_zone(tz).strftime("%Z") }
  end
end
