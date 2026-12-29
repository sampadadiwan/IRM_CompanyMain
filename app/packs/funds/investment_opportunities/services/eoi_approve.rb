# Approves an interest. One sent by a relationship manager (RM) is for their client: the client becomes an investor of
# the firm and the KYC the RM filled in moves to them, so what is created from the interest (e.g. an SPV's
# commitment) is the client's. Nothing is saved when that cannot be done.
class EoiApprove < EoiAction
  step :approve
  step :check_valid
  step :check_investor_kyc
  step :create_investor
  step :save
  step :repoint_investor_kyc_to_investor
  left :handle_errors, Output(:failure) => End(:failure)

  def approve(_ctx, expression_of_interest:, **)
    expression_of_interest.approved = true
  end

  # Before the client is created: an interest that cannot be saved must not leave an investor behind
  def check_valid(_ctx, expression_of_interest:, **)
    expression_of_interest.valid?
  end

  # H19-10 — the KYC id comes from the RM's form, so it must be one the RM holds (or already the client's own)
  def check_investor_kyc(ctx, expression_of_interest:, **)
    kyc = expression_of_interest.investor_kyc
    return true unless for_client?(expression_of_interest) && kyc

    held = kyc.entity_id == expression_of_interest.entity_id &&
           (kyc.investor_id == existing_client(expression_of_interest)&.id || held_by_rm?(expression_of_interest, kyc))
    ctx[:refusal] = [:investor_kyc, "belongs to another investor"] unless held
    held
  end

  def create_investor(ctx, expression_of_interest:, **)
    # We only want to create an investor if the user is a relationship manager, as they can create ROIs for their clients
    return true unless for_client?(expression_of_interest)

    # See if we already have this investor, else create a new one for the expression of interest
    ctx[:investor] = existing_client(expression_of_interest) ||
                     Investor.create(investor_name: expression_of_interest.investor_name, primary_email: expression_of_interest.investor_email, entity_id: expression_of_interest.entity_id, category: "LP", description: "EOI Investor from IO: #{expression_of_interest.investment_opportunity_id},  EOI: #{expression_of_interest.id}")
    return true if ctx[:investor].persisted?

    # H19-12 — e.g. the name is taken with another email. Approved without a client, it would count as the RM's own
    ctx[:refusal] = [:base, "The client could not be made an investor: #{ctx[:investor].errors.full_messages.to_sentence}"]
    false
  end

  def repoint_investor_kyc_to_investor(ctx, expression_of_interest:, **)
    kyc = expression_of_interest.investor_kyc
    # Only an RM's client has ctx[:investor]; a KYC that is already theirs stays (H19-11)
    if ctx[:investor] && kyc && kyc.investor_id != ctx[:investor].id
      move_kyc(kyc, from: expression_of_interest.investor, to: ctx[:investor],
                    comment: "Moved to the client: expression of interest #{expression_of_interest.id} approved")
    end
    true
  end

  # The base validates again, which clears the errors, so a refusal is added after it
  def handle_errors(ctx, expression_of_interest:, **)
    super
    return false unless ctx[:refusal]

    expression_of_interest.errors.add(*ctx[:refusal])
    ctx[:errors] = expression_of_interest.errors.full_messages.join(", ")
    false
  end

  private

  # An RM who names no client is interested for themselves
  def for_client?(expression_of_interest)
    expression_of_interest.user&.has_cached_role?(:rm) && expression_of_interest.investor_name.present?
  end

  def existing_client(expression_of_interest)
    Investor.where(investor_name: expression_of_interest.investor_name, primary_email: expression_of_interest.investor_email, entity_id: expression_of_interest.entity_id).first
  end

  # eoi_entity_id is set from the RM's investor record on create and only the firm may change it, while investor_id
  # can be posted on an edit: both must agree
  def held_by_rm?(expression_of_interest, kyc)
    kyc.investor_id == expression_of_interest.investor_id &&
      expression_of_interest.investor.investor_entity_id == expression_of_interest.eoi_entity_id
  end
end
