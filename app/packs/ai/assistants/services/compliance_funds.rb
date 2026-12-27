# frozen_string_literal: true

# The funds and rule packs one person may read about, for the compliance lookups. The same rules as the screens: ComplianceAccess for the funds,
# FundCompliancePackPolicy for the packs. Which checks apply to a fund is the nightly run's own rule (ComplianceRunOperation#applicable_checks).
class ComplianceFunds
  # The same words whether the fund is another firm's, hidden from this user or does not exist (X20)
  NOT_FOUND = "No fund found, or no access"

  attr_reader :user, :error

  # @param user [User]
  # @param fund_ids [Array<Integer>, Integer, nil] only these funds
  def initialize(user, fund_ids = nil)
    @user = user
    @asked = Array(fund_ids).compact_blank.map(&:to_i).uniq
    @error = "Compliance is not open to this user." unless ComplianceAccess.viewer?(user)
    @error ||= NOT_FOUND if @asked.any? && (@asked - list.map(&:id)).any?
  end

  def list
    @list ||= begin
      funds = Fund.where(id: ComplianceAccess.fund_ids(user))
      funds = funds.where(id: @asked) if @asked.any?
      funds.unscope(:order).order(:name).to_a
    end
  end

  def packs
    @packs ||= Pundit.policy_scope!(user, FundCompliancePack).active.where(fund_id: list.map(&:id)).includes(:fund, :compliance_pack_version, compliance_pack: :versions).order(:id).to_a
                     .tap { |packs| FundCompliancePack.preload_requests(packs) }
  end

  def packs_of(fund) = packs.select { |pack| pack.fund_id == fund.id }
  def setup = @setup ||= ComplianceEntitySetup.for(user.entity)

  def not_monitored
    watched = packs.to_set(&:fund_id)
    list.reject { |fund| watched.include?(fund.id) }.map(&:name).presence
  end

  # A pack with no firm of its own is one CapHive keeps for a regulator; the rest are the firm's own
  def self.kind_of_rule(pack) = pack.entity_id.nil? ? "regulation (#{pack.regime})" : "the firm's own rule (#{pack.regime}), not a regulation"

  # The checks and duties of a version that apply to a fund of this kind. A fund with no kind set is not checked at all (E9)
  def self.applying(rows, classification)
    return [] if classification.blank?

    rows.reject { |row| row["kind"] == "manual" }.select { |row| row["applies_to"].nil? || row["applies_to"] == "all" || Array(row["applies_to"]).include?(classification) }
  end
end
