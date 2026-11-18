# Assumptions inherit their scenario's rights: anyone who may change the scenario may change them.
class FundScenarioAssumptionPolicy < ApplicationPolicy
  def create?
    scenario_policy.update?
  end

  def new?
    create?
  end

  delegate :update?, to: :scenario_policy

  def edit?
    update?
  end

  def toggle?
    update?
  end

  def move?
    update?
  end

  def destroy?
    scenario_policy.update?
  end

  private

  def scenario_policy
    FundScenarioPolicy.new(user, record.fund_scenario)
  end
end
