# ⑦ Maker–checker: an editor requests, a different approver decides (R6, R11).
# kinds: override / disable / detach / explanation / early_adoption / classification
# status: pending → approved / rejected; overrides later become dropped / archived across versions (E92, E93).
# A waiting request that is no longer needed (its breach closed, its pack was removed) becomes dropped and its maker
# is told — H5–H9, E17–E23, X1–X6 in openspec/changes/compliance-trust-and-daily-use/business-rules.md
# Worked examples H14, H15, H16, E12, E13, X17, X18, X52, X53, X56, H55 — openspec/changes/archive/2026-11-06-fund-compliance-monitoring/business-rules.md
class ComplianceRequest < ApplicationRecord
  KINDS = %w[override disable detach explanation early_adoption classification].freeze
  STATUSES = %w[pending approved rejected dropped archived].freeze
  # Allow-listed polymorphic targets — never constantized from params (Security item 4)
  TARGET_TYPES = { "FundCompliancePack" => FundCompliancePack, "ComplianceRegisterItem" => ComplianceRegisterItem }.freeze
  MIN_REASON = 10
  # An accepted breach comes back for another look within a year; 90 days is suggested (X1, X2)
  REVIEW_DEFAULT = 90.days
  REVIEW_MAX = 12.months
  # What people call each kind
  KIND_LABELS = { "explanation" => "Explanation", "override" => "Limit change", "disable" => "Disable check", "detach" => "Detach pack",
                  "early_adoption" => "Early version", "classification" => "Classification" }.freeze
  NO_LONGER_NEEDED = "No longer needed".freeze

  belongs_to :entity
  belongs_to :requested_by, class_name: "User"
  belongs_to :decided_by, class_name: "User", optional: true

  # The app's Trackable (soft delete + audits + associated audits), auditing changes and deletions only —
  # the row itself records its creation (who/when columns, created_at) (R177, R178)
  include Trackable.new(on: %i[update destroy])

  attr_readonly :entity_id

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :target_type, inclusion: { in: TARGET_TYPES.keys }
  validate :reason_long_enough, on: :create
  validate :target_in_same_firm, on: :create
  validate :override_allowed, on: :create
  validate :early_adoption_allowed, on: :create
  validate :classification_in_pack, on: :create
  validate :review_date_allowed, on: :create

  # E19, E20: told only once the change is committed, so a run that is rolled back tells nobody. An approved
  # override dropped by a stricter version (E92) is not a waiting request: the digest says that one
  after_update_commit -> { ComplianceNotices.request_dropped(self) },
                      if: -> { saved_change_to_status == %w[pending dropped] }

  scope :pending, -> { where(status: "pending") }
  # Requests about these funds, directly or through a register item (X7)
  scope :for_funds, lambda { |fund_ids|
    packs = FundCompliancePack.where(fund_id: fund_ids).select(:id)
    items = ComplianceRegisterItem.where(fund_id: fund_ids).select(:id)
    where(target_type: "FundCompliancePack", target_id: packs).or(where(target_type: "ComplianceRegisterItem", target_id: items))
  }

  # The Approvals filter
  def self.ransackable_attributes(_auth_object = nil)
    %w[check_key created_at decided_at kind].sort
  end

  def self.ransackable_associations(_auth_object = nil)
    %w[requested_by]
  end

  # The Approvals list loads its targets in two queries and hands each row its own (preload_targets)
  attr_writer :target

  def target
    return @target if @target

    @target = TARGET_TYPES.fetch(target_type).find_by(id: target_id)
  end

  def reload(*)
    @target = nil
    super
  end

  # Targets of many requests with their fund, pack and version: two queries however long the list is
  def self.preload_targets(requests)
    includes = { "FundCompliancePack" => [:fund, :compliance_pack, { compliance_pack_version: :compliance_pack }],
                 "ComplianceRegisterItem" => [:fund, :last_result, { fund_compliance_pack: %i[compliance_pack compliance_pack_version] }] }
    requests.group_by(&:target_type).each do |type, rows|
      targets = TARGET_TYPES.fetch(type).where(id: rows.map(&:target_id)).includes(includes.fetch(type)).index_by(&:id)
      rows.each { |r| r.target = targets[r.target_id] }
    end
    requests
  end

  def payload_hash
    if payload.is_a?(Hash)
      payload
    else
      (payload.present? ? JSON.parse(payload) : {})
    end
  end

  def pending?
    status == "pending"
  end

  # The fund pack this request is about (directly or through a register item)
  def fund_compliance_pack
    t = target
    t.is_a?(ComplianceRegisterItem) ? t.fund_compliance_pack : t
  end

  def explanation?
    kind == "explanation"
  end

  def kind_label
    KIND_LABELS.fetch(kind)
  end

  # The day the accepted breach comes back; nil for requests made before review dates existed (E10)
  def review_on
    Date.iso8601(payload_hash["review_on"].to_s)
  rescue Date::Error
    nil
  end

  # The check the request is about, by name; nil when it is about the whole pack
  def check_name
    return target&.check_name if explanation?
    return nil if check_key.blank?

    fund_compliance_pack&.compliance_pack_version&.check(check_key)&.dig("name") || check_key.humanize
  end

  # X4, E19, E20: is there still something to decide? Read again when the approver decides
  def still_needed?
    return target.present? && target.open? if explanation?

    fp = target
    return false unless fp&.active?

    version = fp.compliance_pack_version
    case kind
    when "override", "disable" then version&.check(check_key).present? && fp.disabled_check_keys.exclude?(check_key)
    when "classification" then fp.classification != payload_hash["classification"]
    when "early_adoption"
      wanted = CompliancePackVersion.find_by(id: payload_hash["version_id"])
      wanted.present? && wanted.version_no > (version&.version_no || 0)
    else true
    end
  end

  # Withdraw a waiting request, saying why. A decided one is left as it is
  def drop!(why)
    return false unless pending?

    update!(status: "dropped", decision_note: why, decided_at: Time.current)
  end

  # Label shown in the register, history and exports (E109, E110)
  def approval_label
    return nil unless status == "approved"

    self_approved? ? "Self-approved — single approver" : "approved by #{decided_by&.full_name}"
  end

  private

  # E13, X17: at least 10 characters
  def reason_long_enough
    return if reason.to_s.strip.length >= MIN_REASON

    errors.add(:base, "Give a reason (at least #{MIN_REASON} characters)")
  end

  # X21, X23: the target must be in the requester's firm
  def target_in_same_firm
    t = TARGET_TYPES[target_type]&.find_by(id: target_id)
    return errors.add(:base, "Target not found") if t.nil?

    errors.add(:base, "Target not found") unless t.entity_id == entity_id
  end

  # X52, X53, X54: overrides on a locked pack only tighten "stricter only" checks
  def override_allowed
    return unless kind == "override"

    fcp = fund_compliance_pack
    check = fcp&.compliance_pack_version&.check(check_key)
    return errors.add(:base, "Unknown check") if check.nil?

    policy = check["override"].presence || (fcp.compliance_pack.locked ? "stricter_only" : "any")
    return errors.add(:base, "This check cannot be overridden") if policy == "none"

    value = payload_hash["limit"]
    return errors.add(:base, "Enter the new limit") if value.blank?

    pack_limit = check.dig("limit", "value")
    return if pack_limit.nil? || policy == "any"

    cmp = ComplianceCheckEvaluator.compare_direction(check)
    if value.to_d == pack_limit.to_d
      errors.add(:base, "Same as the pack's limit")
    elsif !ComplianceCheckEvaluator.stricter?(value.to_d, pack_limit.to_d, cmp)
      errors.add(:base, "Locked pack: overrides can only tighten this limit")
    end
  end

  # X5: only a classification the attached pack's version defines — checked when asked, not when approved
  def classification_in_pack
    return unless kind == "classification"

    offered = fund_compliance_pack&.compliance_pack_version&.classifications || []
    errors.add(:base, "Choose a classification from this pack") unless offered.include?(payload_hash["classification"])
  end

  # X1, X2: accepting a breach always says when to look again
  def review_date_allowed
    return unless explanation?

    date = review_on
    return errors.add(:base, "Choose a review date after today") if date.nil? || date <= Time.zone.today

    errors.add(:base, "Choose a date within 12 months") if date > Time.zone.today + REVIEW_MAX
  end

  # X56, X58: only where the newer version allows it, before its effective date, never backwards
  def early_adoption_allowed
    return unless kind == "early_adoption"

    version = CompliancePackVersion.find_by(id: payload_hash["version_id"])
    fcp = fund_compliance_pack
    return errors.add(:base, "Version not found") if version.nil? || fcp.nil? || version.compliance_pack_id != fcp.compliance_pack_id
    return errors.add(:base, "Versions cannot be moved backwards") if fcp.compliance_pack_version && version.version_no <= fcp.compliance_pack_version.version_no

    errors.add(:base, "This version does not allow early adoption") unless version.published? && version.allows_early_adoption
  end
end
