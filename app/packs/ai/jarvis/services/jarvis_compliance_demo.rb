# frozen_string_literal: true

# The compliance records the gold questions G606–G610 are about, on the demo firm's Fund VII (JarvisDemoSeed's
# `fund_compliance` scenario): the firm's own rule pack, one real run, one breach accepted by an approver, and one request still waiting.
#
#   corpus ₹100.00 cr; Anil Kulkarni holds ₹24.00 cr = 24.00% of a 25% limit → passes, ₹1.00 cr left, close
#   Gita Nair ₹0.60 cr and Kavita Desai ₹0.50 cr against a ₹1.00 cr minimum  → open breach
#   7 investors against a limit of 5                                          → breach, accepted by Meera
#   Arjun asked to move the 25% limit to 24.5%                                → waits for Meera
#
# Run after JarvisDemoSeed's transaction has ended: a compliance run opens its own snapshot, which MySQL refuses inside another.
# Safe to run twice: each part is looked for first.
# Worked examples H23–H26, E51 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class JarvisComplianceDemo
  PACK = "Demo Capital — LPA rules"

  def self.call(entity, fund, today: Time.zone.today) = new(entity, fund, today).call

  def initialize(entity, fund, today)
    @entity = entity
    @fund = fund
    @today = today
    @meera = User.find_by!(entity_id: entity.id, first_name: "Meera")
    @arjun = User.find_by!(entity_id: entity.id, first_name: "Arjun")
  end

  def call
    switch_on
    attachment = attach(pack)
    ComplianceRunOperation.call_safely(fund_id: @fund.id, run_date: @today, trigger: "nightly", run_at: Time.current)
    accept(ComplianceRegisterItem.open_items.find_by!(fund_compliance_pack: attachment, check_key: "demo_investor_count"))
    ask(attachment)
    true
  end

  private

  def switch_on
    @entity.permissions.set(:enable_compliance)
    @entity.save!(validate: false)
    [@meera, @arjun].each do |user|
      user.permissions.set(:enable_compliance)
      user.save!(validate: false)
    end
    setup = ComplianceEntitySetup.for(@entity)
    setup.owner = @meera
    setup.monitoring_enabled = true
    setup.save!
  end

  def pack
    existing = CompliancePack.find_by(entity_id: @entity.id, name: PACK)
    return existing if existing

    created = CompliancePack.create!(entity: @entity, name: PACK, regime: "Fund agreement", locked: false)
    version = created.versions.create!(version_no: 1, definition: definition)
    version.mark_tested!(@meera)
    version.publish!(user: @meera, attrs: { effective_from: @today - 30, applicability: "all" }) || raise("Demo rules: #{version.errors.full_messages.to_sentence}")
    created.reload
  end

  def attach(rules)
    FundCompliancePack.active.find_by(fund: @fund, compliance_pack: rules) ||
      FundCompliancePack.create!(entity: @entity, fund: @fund, compliance_pack: rules, classification: "All funds", attached_on: @today - 30)
  end

  def accept(item)
    return if item.explained? || item.pending_explanation

    asked = ComplianceRequestSubmit.call(user: @arjun, kind: "explanation", target: item, check_key: item.check_key,
                                         reason: "Two family members joined at the final close; the advisory committee agreed.",
                                         payload: { "review_on" => (@today + ComplianceRequest::REVIEW_DEFAULT).iso8601 })
    raise "Demo explanation: #{asked.error}" unless asked.success?

    decided = ComplianceRequestDecide.call(request: asked.request, decider: @meera, decision: "approve")
    raise "Demo approval: #{decided[:error]}" unless decided.success?
  end

  def ask(attachment)
    return if ComplianceRequest.pending.exists?(entity_id: @entity.id, kind: "override")

    asked = ComplianceRequestSubmit.call(user: @arjun, kind: "override", target: attachment, check_key: "demo_one_investor",
                                         reason: "Agreed with the advisory committee.", payload: { "limit" => "24.5" })
    raise "Demo request: #{asked.error}" unless asked.success?
  end

  def definition
    by_investor = { "source" => "commitments", "filters" => [["amount", "gt", 0]] }
    rule = { "kind" => "limit", "applies_to" => "all", "tested" => "continuous", "override" => "any", "severity" => "breach", "time_to_fix_days" => 30 }
    { "currency" => "INR", "period_basis" => "fy_apr", "classifications" => ["All funds"], "inputs" => [], "duties" => [],
      "measures" => [{ "key" => "corpus", "label" => "Corpus", "op" => "sum", "source" => "commitments", "field" => "amount" },
                     by_investor.merge("key" => "per_investor", "label" => "Commitment per investor", "op" => "sum", "field" => "amount", "group_by" => "investor"),
                     by_investor.merge("key" => "investors", "label" => "Investors", "unit" => "count", "op" => "count_distinct", "field" => "investor")],
      "checks" => [
        rule.merge("key" => "demo_one_investor", "name" => "Largest investor's share", "figure" => %w[/ per_investor corpus], "compare" => "lte",
                   "limit" => { "value" => 25, "unit" => "pct" }, "description" => "No investor may hold more than 25% of the corpus. Usually broken by a large final close."),
        rule.merge("key" => "demo_min_commitment", "name" => "Minimum commitment", "figure" => "per_investor", "each" => true, "compare" => "gte",
                   "limit" => { "value" => 10_000_000, "unit" => "amount" }, "description" => "Each investor must commit at least ₹1 crore."),
        rule.merge("key" => "demo_investor_count", "name" => "Investors in the fund", "figure" => "investors", "compare" => "lte",
                   "limit" => { "value" => 5, "unit" => "count" }, "description" => "The fund may have at most 5 investors.")
      ] }
  end
end
