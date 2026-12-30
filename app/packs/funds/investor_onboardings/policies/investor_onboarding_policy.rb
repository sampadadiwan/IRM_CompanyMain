# Who may use the Onboard Stakeholder wizard and its helper endpoints.
#
# Two kinds of people:
#   * fund staff - exactly the rule the wizard always had: whoever may create a stakeholder (InvestorPolicy#create?)
#   * an outside advisor - anyone holding Onboard on a fund (OnboardingAuthority). With a fund in the record
#     (the wizard's fund_id) it must be one of THEIR Onboard funds, so a tampered id is refused here and
#     again by the form's own validation and by InvestorOnboard. The same for an opportunity, a deal
#     or a sale (OnboardingTarget), where the prospect comes in with an interest instead of a commitment.
#
# The record is an InvestorOnboarding (the form object). Worked examples H1, E4, X2, X3 —
# openspec/changes/advisor-lp-onboarding/design.md#-two-doors
class InvestorOnboardingPolicy < ApplicationPolicy
  def create?
    staff_may_create? || advisor_may_onboard?
  end

  # The wizard's front door: an advisor with no fund yet is sent on to Onboard LPs by the controller
  def new?
    staff_may_create? || advisor_may_onboard?(fund_required: false)
  end

  def fund_fields?
    create?
  end

  # Unchanged: the same test the wizard has always used
  def staff_may_create?
    Pundit.policy!(user, Investor.new(entity_id: user.entity_id)).create?
  end

  private

  # An advisor is always asked about ONE fund, opportunity, deal or sale (create, the helper endpoints, fund_fields), so a request with none
  # cannot use them to probe the stakeholders of whatever company the advisor is switched into
  def advisor_may_onboard?(fund_required: true)
    named = OnboardingTarget::KINDS.select { |kind| record.try(kind.id_attribute).present? }
    # Never two: which company's checks would apply would be unclear
    return false if named.many?
    return !fund_required && OnboardingAuthority.any?(user) if named.empty?

    OnboardingAuthority.records_for(user, named.first).exists?(id: record.public_send(named.first.id_attribute))
  end
end
