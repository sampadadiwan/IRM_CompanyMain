# Scenario Studio: the fund's actual ledger as of `as_of_date`, plus an ordered list of assumptions.
# FundScenarioEngine runs both through the same metrics code, so base and scenario figures are
# comparable. Employee-only (no LP visibility): see FundScenarioPolicy.
# Separate from the older PortfolioScenario / Summary Scenario screens, which remain as they were.
class FundScenario < ApplicationRecord
  belongs_to :entity
  belongs_to :fund
  attr_readonly :fund_id
  belongs_to :user

  has_many :assumptions, -> { order(:position, :id) }, class_name: "FundScenarioAssumption", dependent: :destroy, inverse_of: :fund_scenario
  has_many :results, class_name: "FundScenarioResult", dependent: :destroy
  # Published ratios are scenario-analysis output: meaningless without the scenario, so they go with it
  has_many :fund_ratios, as: :computation_context, dependent: :destroy

  STATUSES = %w[draft published].freeze

  validates :name, presence: true, length: { maximum: 100 }
  validates :as_of_date, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate :fund_belongs_to_entity

  # Access is governed by the fund's access rights (ApplicationPolicy#permissioned_employee?)
  def model_with_access_rights
    fund
  end

  def to_s
    name
  end

  # Fingerprint of everything the engine reads from the scenario itself. A result is current only
  # while its digest matches this. Actuals changing underneath (a new portfolio investment) are not
  # in the digest; the screen shows when the result was computed.
  def inputs_digest
    payload = {
      engine: FundScenarioEngine::VERSION,
      as_of: as_of_date.to_s,
      assumptions: assumptions.map(&:digest_payload)
    }
    Digest::SHA256.hexdigest(payload.to_json)
  end

  def current_result
    results.where(inputs_digest:).order(id: :desc).first
  end

  # Most recent successful result, current or not; shown (marked out of date) while a recompute runs
  def last_ok_result
    results.where(status: "ok").order(computed_at: :desc, id: :desc).first
  end

  # Queue a computation for the current inputs unless one is already done or under way.
  # Returns the result row for the current digest.
  def request_run!(user_id: self.user_id, force: false)
    digest = inputs_digest
    existing = results.where(inputs_digest: digest).order(id: :desc).first
    return existing if existing && !force && %w[ok queued running].include?(existing.status)

    result = results.create!(entity_id:, fund_id:, inputs_digest: digest, engine_version: FundScenarioEngine::VERSION, status: "queued")
    if Rails.env.test?
      FundScenarioRunJob.perform_now(result.id, user_id)
    else
      FundScenarioRunJob.perform_later(result.id, user_id)
    end
    result.reload
  end

  def changed_since_publish?
    published? && published_digest != inputs_digest
  end

  def published?
    status == "published"
  end

  def broadcast_results
    broadcast_replace_to [self, "results"],
                         partial: "fund_scenarios/results",
                         locals: { fund_scenario: self },
                         target: ActionView::RecordIdentifier.dom_id(self, :results)
  end

  def broadcast_sensitivity
    broadcast_replace_to [self, "sensitivity"],
                         partial: "fund_scenarios/sensitivity_grid",
                         locals: { fund_scenario: self },
                         target: ActionView::RecordIdentifier.dom_id(self, :sensitivity)
  end

  def self.ransackable_attributes(_auth_object = nil)
    %w[name as_of_date status updated_at]
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  private

  def fund_belongs_to_entity
    errors.add(:fund, "must belong to your organisation") if fund && entity_id && fund.entity_id != entity_id
  end
end
