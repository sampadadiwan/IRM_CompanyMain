# frozen_string_literal: true

# Turns "approve Distribution 3" into a PROPOSAL the person must confirm with a passkey. Nothing about the distribution changes here. It:
#   1. checks the user may use this at all (DistributionActionProposalPolicy) and may do this action now (DistributionActionPlan),
#   2. replaces the user's older open proposal: one live proposal per person, so a forgotten card can't be confirmed later,
#   3. writes the proposal with the fingerprint of the figures shown, a digest of the decision and its own challenge, valid five minutes.
class DistributionActionPropose
  Result = Struct.new(:proposal, :action, :draft, :refusal, keyword_init: true) do
    def ok? = proposal.present?
  end

  # @param user [User]
  # @param dist [CapitalDistribution] already found in the user's scope
  # @param key [String] one of DistributionActionPlan::KEYS
  # @param params [Hash] payment_ids, title, distribution_date
  def self.act(user:, dist:, key:, params: {}, jarvis_session: nil, turn_seq: nil)
    new(user, jarvis_session, turn_seq).act(dist, key, params)
  end

  # @param fund [Fund] already found in the user's scope
  # @param params [Hash] DistributionDraft::KEYS
  def self.create(user:, fund:, params:, jarvis_session: nil, turn_seq: nil)
    new(user, jarvis_session, turn_seq).create(fund, params)
  end

  def initialize(user, jarvis_session, turn_seq)
    @user = user
    @jarvis_session = jarvis_session
    @turn_seq = turn_seq
  end

  def act(dist, key, params)
    return refuse(DistributionActionProposalPolicy::NOT_AVAILABLE) unless allowed?

    params = strings(params)
    problem = edit_problem(dist, params) if key == "edit_details"
    return refuse(problem) if problem

    plan = DistributionActionPlan.new(@user, dist, params)
    action = plan.action(key)
    return refuse(action.reason) unless action.available?

    Result.new(proposal: write(fund_id: dist.fund_id, capital_distribution_id: dist.id, action_key: key, params:, fingerprint: plan.facts.fingerprint(key)), action:)
  end

  def create(fund, params)
    return refuse(DistributionActionProposalPolicy::NOT_AVAILABLE) unless allowed?

    params = strings(params)
    draft = DistributionDraft.new(@user, fund, params)
    problem = draft.problem
    return refuse(problem) if problem

    Result.new(proposal: write(fund_id: fund.id, capital_distribution_id: nil, action_key: DistributionActionProposal::CREATE, params:, fingerprint: draft.fingerprint), draft:)
  end

  private

  def allowed? = DistributionActionProposalPolicy.new(@user, DistributionActionProposal).create?

  def refuse(sentence) = Result.new(refusal: sentence)

  # Kept as text, so what was signed is the same after the database hands it back (a JSON number may change its form)
  def strings(params)
    params.to_h.stringify_keys.compact.transform_values { |value| value.is_a?(Array) ? value.map(&:to_s) : value.to_s }
  end

  # The edit form's own checks, on a copy: a name already used in the fund, a date that is not one, or nothing to change
  def edit_problem(dist, params)
    changes = params.slice("title", "distribution_date").compact_blank
    return "Say the new name or the new date." if changes.empty?

    Date.iso8601(changes["distribution_date"]) if changes["distribution_date"]
    copy = CapitalDistribution.find(dist.id)
    copy.assign_attributes(changes)
    return "That is already its name and date." unless copy.changed?

    copy.errors.full_messages.to_sentence unless copy.valid?
  rescue Date::Error
    "distribution_date must be a date as YYYY-MM-DD"
  end

  def write(**decision)
    ApplicationRecord.transaction do
      # Two proposals at once (two tabs) take turns here, so only the later one stays open
      User.lock.find(@user.id)
      DistributionActionProposal.where(user_id: @user.id, status: "proposed").lock.update_all(status: "superseded", updated_at: Time.current)
      proposal = DistributionActionProposal.create!(
        **decision, entity_id: @user.entity_id, user: @user, jarvis_session_id: @jarvis_session&.id, turn_seq: @turn_seq,
                    digest: DistributionActionProposal.digest_of(**decision), nonce: SecureRandom.bytes(32), challenge: "0" * 64,
                    challenge_expires_at: DistributionActionProposal::TTL.from_now
      )
      # The challenge needs the row's own id
      proposal.update_columns(challenge: proposal.challenge_bytes.unpack1("H*"))
      proposal
    end
  end
end
