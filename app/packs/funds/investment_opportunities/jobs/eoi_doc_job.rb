class EoiDocJob < DocGenJob
  def templates(_model = nil)
    @investment_opportunity.documents.templates
  end

  def models
    [@expression_of_interest]
  end

  # template-kyc-verification-toggle: the opportunity template's setting decides, as on every other path
  def validate(_expression_of_interest, template = nil)
    return false, "No Expression of Interest found" if @expression_of_interest.blank?

    allowed = template ? template.allows_generation_for?(@investor_kyc) : @investor_kyc&.verified
    return false, "InvestorKyc not verified" unless allowed

    [true, ""]
  end

  def generator
    EoiDocGenerator
  end

  def cleanup_previous_docs(model, template)
    model.documents.not_templates.where(name: template.name).find_each(&:destroy)
  end

  # This is idempotent, we should be able to call it multiple times for the same ExpressionOfInterest
  def perform(expression_of_interest_id, _user_id = nil)
    Chewy.strategy(:sidekiq) do
      @expression_of_interest = ExpressionOfInterest.find(expression_of_interest_id)
      @investment_opportunity = @expression_of_interest.investment_opportunity
      @investor = @expression_of_interest.investor
      @investor_kyc = @expression_of_interest.investor_kyc
      @templates = @investment_opportunity.documents.templates

      @start_date = Time.zone.today
      @end_date = Time.zone.today

      generate(@start_date, @end_date, @user_id) if valid_inputs
    end

    nil
  end
end
