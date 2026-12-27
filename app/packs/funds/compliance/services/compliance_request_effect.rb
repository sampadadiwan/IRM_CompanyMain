# ⑤ What approving a waiting request would change, worked out before the approver decides (H8, E18, E23).
# Read from the pack, the fund's latest stored result and its open items. Nothing is saved and no check is run,
# so a figure here is as of the last run and is labelled so.
#
# Limit 25.00% → 20.00% on Fund II, latest 24.07% → "This fund would breach: 24.07% > 20.00%" (H8)
#
# Worked examples H5, H8, E17, E18, E23 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceRequestEffect
  # One effect in the review popup: title is the change, text explains it, tone is the card colour (action_summary_modal.scss)
  Card = Struct.new(:tone, :icon, :title, :text, keyword_init: true)
  NAMED = 5

  def initialize(request)
    @request = request
    @target = request.target
    @fp = request.fund_compliance_pack
  end

  # What the request is about: the check, or the whole pack
  def subject
    @request.check_name || @fp&.pack_name
  end

  # "25.00% → 20.00%". Once decided, the setting before it is no longer known for every kind, so only what it became
  def change
    after = after_text
    @request.pending? ? "#{before_text} → #{after}" : after
  end

  def cards
    case @request.kind
    when "explanation" then explanation_cards
    when "override" then override_cards
    when "disable" then disable_cards
    when "detach" then detach_cards
    when "classification" then classification_cards
    when "early_adoption" then early_adoption_cards
    end
  end

  # The names an explanation would accept, as stored by the latest run
  def failures
    @failures ||= ComplianceFailures.new(@target.last_result, @target.check)
  end

  private

  def payload = @request.payload_hash
  def version = @fp&.compliance_pack_version
  def check = @check ||= version&.check(@request.check_key) || {}
  def fund_name = @fp.fund.name
  def plural(count, one, many = nil) = ActionController::Base.helpers.pluralize(count, one, plural: many)

  def card(tone, icon, title, text) = Card.new(tone:, icon:, title:, text:)

  def before_text
    case @request.kind
    when "explanation" then "Breach"
    when "override" then current_limit_text
    when "disable" then "On"
    when "detach" then "Attached"
    when "classification" then @fp&.classification.presence || "None"
    when "early_adoption" then version&.label || "—"
    end
  end

  def after_text
    case @request.kind
    when "explanation" then @request.review_on ? "Explained until #{I18n.l(@request.review_on)}" : "Explained"
    when "override" then limit_text(payload["limit"])
    when "disable" then "Off"
    when "detach" then "Detached"
    when "classification" then payload["classification"]
    when "early_adoption" then wanted_version&.label || "—"
    end
  end

  # ── Limit change ─────────────────────────────────────────────────────────────────────────────

  def unit = check.dig("limit", "unit").presence || "pct"

  def currency
    latest&.working_hash&.dig("currency").presence || check.dig("limit", "currency").presence || version&.currency || "INR"
  end

  def limit_text(value)
    unit == "pct" ? "#{format('%.2f', value.to_d)}%" : ComplianceFormat.by_unit(value, unit, currency)
  end

  # An approved change already in force for this fund, else the pack's own limit
  def current_limit_text
    value = @fp&.active_overrides&.dig(@request.check_key)&.payload_hash&.dig("limit") || check.dig("limit", "value")
    value ? limit_text(value) : "The pack's formula"
  end

  def latest
    return @latest if defined?(@latest)

    @latest = @fp && ComplianceResult.current_for([@fp.id]).find_by(check_key: @request.check_key)
  end

  def override_cards
    [override_effect,
     card("blue", "adjustments", "The limit becomes #{limit_text(payload['limit'])} for this fund only", "From the next run. Other funds keep the pack's limit."),
     card("grey", "arrow-back-up", "It can be changed back", "That needs a new request. Results already stored don’t change.")]
  end

  # H8: the latest figure against the new limit. E23: with no figure the effect isn't known, and says so
  def override_effect
    if latest.nil?
      return card("grey", "help-circle", "No result yet, so the effect isn’t known", "The first run after you approve will show it.")
    elsif latest.figure.nil?
      return card("grey", "help-circle", "The last run couldn’t check this, so the effect isn’t known", latest.message.to_s)
    end

    cmp = ComplianceCheckEvaluator.compare_direction(check)
    figure = latest.figure.to_d
    limit = payload["limit"].to_d
    if ComplianceCheckEvaluator.passes?(figure, limit, cmp)
      card("green", "circle-check", "This fund would still pass", "It is at #{limit_text(figure)} on the run of #{I18n.l(latest.run_date)}.")
    else
      sign = ComplianceCheckEvaluator::FAIL_SYMBOLS[cmp]
      card("red", "alert-triangle", "This fund would breach: #{limit_text(figure)} #{sign} #{limit_text(limit)}",
           "On the run of #{I18n.l(latest.run_date)}.#{amount_over(limit)}")
    end
  end

  # " It would be ₹11.00 cr over: ₹65.00 cr − ₹54.00 cr." — when the run stored the two amounts behind the percentage
  def amount_over(limit)
    remedy = latest.working_hash["remedy"] || {}
    return "" unless unit == "pct" && remedy["part"].present? && remedy["base"].present?

    part = remedy["part"].to_d
    allowed = remedy["base"].to_d * limit / 100
    money = ->(v) { ComplianceFormat.amount_cr(v, currency) }
    " It would be #{money.call(part - allowed)} over: #{money.call(part)} − #{money.call(allowed)}."
  end

  # ── Accept a breach ──────────────────────────────────────────────────────────────────────────

  def explanation_cards
    until_text = @request.review_on ? " until #{I18n.l(@request.review_on)}" : ""
    [accepted_card,
     card("green", "check", "It leaves the open list#{until_text}", "It is no longer counted as open or overdue. It still fails."),
     card("amber", "refresh", "It comes back sooner if", "another name fails too, or an accepted one gets worse.")]
  end

  def accepted_card
    count = failures.total
    return card("blue", "user", "You accept the breach as it is now", @target.last_result&.message.to_s) if count.zero?

    shown = failures.rows.first(NAMED).map { |r| r.short.present? ? "#{r.label} (#{r.short} out)" : [r.label, r.text].compact_blank.join(": ") }
    more = count - shown.size
    card("blue", "user", "You accept #{plural(count, 'name')}", "#{shown.join(', ')}#{" and #{more} more" if more.positive?}.")
  end

  # ── The pack on this fund ────────────────────────────────────────────────────────────────────

  def open_items
    @open_items ||= ComplianceRegisterItem.open_items.where(fund_compliance_pack_id: @fp.id)
  end

  def disable_cards
    open = open_items.exists?(check_key: @request.check_key)
    [card("amber", "player-pause", "This check stops for #{fund_name}", "From the next run. Nobody is told if it would fail."),
     open ? card("red", "alert-triangle", "Its open item closes", "It closes as Check disabled, not as fixed.") : nothing_open_card,
     card("green", "history", "Past results stay", "Other funds keep this check.")]
  end

  def nothing_open_card = card("grey", "alert-triangle", "Nothing is open", "The register doesn’t change.")

  # What detaching does to the fund's open items
  def closing_card(open)
    return nothing_open_card if open.zero?

    verb = open == 1 ? "closes" : "close"
    card("red", "alert-triangle", "#{plural(open, 'open item')} #{verb}", "Closed as Pack detached, not as fixed.")
  end

  def detach_cards
    checks = checks_for(version, @fp.classification)
    [card("amber", "player-pause", "#{plural(checks.size, 'check')} #{checks.one? ? 'stops' : 'stop'} for #{fund_name}", "#{@fp.pack_name} no longer runs for this fund."),
     closing_card(open_items.count),
     card("green", "history", "Past results stay", "Requests still waiting for this pack are withdrawn.")]
  end

  # E18: which checks start and which stop
  def classification_cards
    now = checks_for(version, @fp.classification)
    after = checks_for(version, payload["classification"])
    difference_cards(now, after, "They apply to both classifications.")
  end

  # The version may add, drop or rewrite checks
  def early_adoption_cards
    return [card("grey", "help-circle", "That version no longer exists", "Reject this request.")] if wanted_version.nil?

    now = checks_for(version, @fp.classification)
    after = checks_for(wanted_version, @fp.classification)
    difference_cards(now, after, "They are in both versions, though a limit may differ.") <<
      card("red", "lock", "It can’t move back", "The fund is on #{wanted_version.label} from the next run, before it starts for others#{" on #{I18n.l(wanted_version.effective_from)}" if wanted_version.effective_from}.")
  end

  def difference_cards(now, after, same_text)
    now_keys = now.pluck("key")
    after_keys = after.pluck("key")
    starts = after.reject { |c| now_keys.include?(c["key"]) }
    stops = now.reject { |c| after_keys.include?(c["key"]) }
    same = now.size - stops.size
    [card("green", "player-play", "#{plural(starts.size, 'check')} #{starts.one? ? 'starts' : 'start'}", names(starts)),
     card("amber", "player-pause", "#{plural(stops.size, 'check')} #{stops.one? ? 'stops' : 'stop'}", names(stops)),
     card("blue", "equal", "#{plural(same, 'check')} #{same == 1 ? 'stays' : 'stay'} the same", same_text)]
  end

  def names(checks)
    checks.any? ? "#{checks.pluck('name').to_sentence}." : "None."
  end

  def wanted_version
    return @wanted_version if defined?(@wanted_version)

    @wanted_version = CompliancePackVersion.find_by(id: payload["version_id"], compliance_pack_id: @fp&.compliance_pack_id)
  end

  # The checks of a version that apply to a classification (same rule as the run)
  def checks_for(version, classification)
    return [] if version.nil? || classification.blank?

    version.checks.select { |c| c["applies_to"].nil? || c["applies_to"] == "all" || Array(c["applies_to"]).include?(classification) }
  end
end
