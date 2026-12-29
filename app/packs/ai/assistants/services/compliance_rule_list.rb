# frozen_string_literal: true

# Which rules is a fund tested on, where does each come from, and what changes when the next version starts? (list_compliance_rules)
#
# Read from the published version the fund is on, with the limits and switches approved for that fund on top. Nothing is tested here: a rule in this
# list says what is looked at, not whether the fund passes. Drafts are never shown: they are not rules yet.
class ComplianceRuleList
  # What can be done about a limit, from the check's own setting
  CHANGE = { "stricter_only" => "for one fund, only to a stricter limit, with a second person's approval", "any" => "for one fund, with a second person's approval", "none" => "no" }.freeze

  def initialize(user:, fund_ids: nil)
    @funds = ComplianceFunds.new(user, fund_ids)
  end

  def call
    return { error: @funds.error } if @funds.error

    # Funds on the same rules are listed together: the text is long, and most funds of a firm share it
    sets = @funds.packs.group_by { |pack| rule_set(pack) }.map { |set, packs| { funds: packs.map { |pack| pack.fund.name }, **set } }
    { rule_sets: sets, not_monitored: @funds.not_monitored, reminder: "A subject that is not in this list is not checked. That is not the same as being inside a limit." }.compact
  end

  private

  def rule_set(pack)
    version = pack.compliance_pack_version
    return { rule_set: pack.pack_name, note: "No published version, so nothing is checked." } unless version

    { rule_set: pack.pack_name, kind_of_rule: ComplianceFunds.kind_of_rule(pack.compliance_pack), fund_category: pack.classification.presence || "not set, so nothing is checked",
      version: version.label, in_force_since: version.effective_from, retired_on: pack.compliance_pack.retired_on, checks: checks(pack, version), duties: duties(version, pack), next_version: next_version(pack, version),
      view_link: "/compliance/packs/#{pack.compliance_pack_id}" }.compact
  end

  def checks(pack, version)
    ComplianceFunds.applying(version.checks, pack.classification).map do |check|
      changed = pack.active_overrides[check["key"]]
      { check: check["name"], check_key: check["key"], what_it_tests: check["description"], limit: limit(version, check, changed), limit_in_the_rules: (limit(version, check, nil) if changed),
        source: check["citation"], days_to_fix: check["time_to_fix_days"], can_the_limit_be_changed: (CHANGE[check["override"] || "none"] if check["kind"] == "limit"),
        change_waiting_for_approval: (true if pack.pending_override_keys.include?(check["key"])), switched_off: (true if pack.disabled_check_keys.include?(check["key"])) }.compact
    end
  end

  # "at most 25%", "at least 2.5% of corpus": a limit worked out from the fund's figures is said in words
  def limit(version, check, changed)
    return unless check["kind"] == "limit"

    rule = check["limit"] || {}
    value = changed ? changed.payload_hash["limit"] : rule["value"]
    words = value ? ComplianceFormat.limit(value, rule["unit"].presence || "pct", rule["currency"].presence || version.currency) : worked_out(version, rule["expr"])
    "#{{ 'lte' => 'at most', 'lt' => 'less than', 'gte' => 'at least', 'gt' => 'more than' }.fetch(ComplianceCheckEvaluator.compare_direction(check), 'exactly')} #{words}#{', for each one' if check['each']}"
  end

  def worked_out(version, expr)
    measure = version.measures.detect { |row| row["key"] == expr } if expr.is_a?(String)
    ComplianceDescriber.expr(version, measure&.dig("expr") || expr)
  end

  def duties(version, pack)
    ComplianceFunds.applying(version.duties, pack.classification).map { |duty| { duty: duty["name"], how_often: how_often(duty), proof_needed: duty["evidence"] == true } }.presence
  end

  def how_often(duty)
    trigger = duty["trigger"] || {}
    when_ = trigger["schedule"] || trigger["event"]&.humanize(capitalize: false)&.then { |event| "for each #{event}" } || "when a check asks for it"
    days = duty.dig("due", "n")
    days ? "#{when_}, due #{days} days after the #{duty.dig('due', 'days_after').to_s.humanize(capitalize: false)}" : when_
  end

  # The next published version that will start by itself. One that leaves this fund where it is (for new funds only) changes nothing here
  def next_version(pack, version)
    today = pack.compliance_pack.regime_date
    coming = pack.compliance_pack.versions.select { |row| row.published? && row.version_no > version.version_no && row.effective_from && row.effective_from > today && row.applies_to?(pack.fund) != false }.min_by(&:version_no)
    return unless coming

    before, after = [version, coming].map { |row| ComplianceFunds.applying(row.checks, pack.classification).index_by { |check| check["key"] } }
    { version: coming.label, starts_on: coming.effective_from, only_warns_until: coming.transition_ends_on, added_checks: (after.keys - before.keys).map { |key| after[key].slice("name", "description", "citation") }.presence,
      removed_checks: (before.keys - after.keys).map { |key| before[key]["name"] }.presence, changed_limits: changed_limits(version, coming, before, after),
      added_duties: (coming.duties.pluck("key") - version.duties.pluck("key")).map { |key| coming.duties.detect { |duty| duty["key"] == key }["name"] }.presence,
      not_in_setup_yet: missing_inputs(pack, version, coming), note: ("Nothing already checked changes." if (before.keys - after.keys).empty? && changed_limits(version, coming, before, after).nil?) }.compact
  end

  def changed_limits(version, coming, before, after)
    (before.keys & after.keys).filter_map do |key|
      was = limit(version, before[key], nil)
      becomes = limit(coming, after[key], nil)
      { check: after[key]["name"], from: was, to: becomes } if was != becomes
    end.presence
  end

  # What the new version reads that the firm has not entered: its checks will say "could not check"
  def missing_inputs(pack, version, coming)
    fresh = coming.inputs.reject { |input| version.inputs.any? { |old| old["key"] == input["key"] } }
    fresh.reject { |input| ComplianceSetupList.filled?(@funds.setup, input, pack.fund) }.map { |input| input["label"].presence || input["key"].humanize }.presence
  end
end
