# ② Step 1 of Add loan: the instrument (reused when the borrower already has one of this name), the loan and an empty
# first version of the terms, together or not at all.
# Worked examples E5, H17, X12 — openspec/changes/debt-fund-management/business-rules.md#1-terms-schedule-and-draws--phase-1
module LoanCreator
  module_function

  # @return [Boolean] false leaves the reasons on loan.errors
  def call(loan, user:)
    unless loan.portfolio_company
      loan.errors.add(:base, "Choose a borrower")
      return false
    end

    saved = false
    Loan.transaction do
      loan.investment_instrument = instrument(loan)
      if taken_elsewhere?(loan)
        loan.errors.add(:base, "Another fund already uses the name #{loan.name} for this borrower. Give this loan a different name")
        raise ActiveRecord::Rollback
      end
      # An instrument's currency can't change, so a loan can't join one in another currency
      if loan.currency.present? && loan.investment_instrument.currency != loan.currency
        loan.errors.add(:base, "#{loan.name} already exists in #{loan.investment_instrument.currency}. Choose that currency, or another name")
        raise ActiveRecord::Rollback
      end
      if loan.investment_instrument.errors.any?
        loan.errors.add(:base, loan.investment_instrument.errors.full_messages.to_sentence)
        raise ActiveRecord::Rollback
      end
      raise ActiveRecord::Rollback unless loan.save

      # A second fund joining the same loan shares the terms already there
      if loan.loan_terms_versions.none?
        version = LoanTermsVersion.new(entity_id: loan.entity_id, investment_instrument: loan.investment_instrument, version_no: 1, terms: {})
        result = LoanTermsAction.save(version, {}, user:)
        raise ActiveRecord::RecordInvalid, version unless result.ok?
      else
        join(loan)
      end
      loan.reload
      saved = true
    end
    saved
  rescue ActiveRecord::RecordNotUnique
    # Two people (or two clicks) at once
    loan.errors.add(:base, "This borrower already has a loan with this name in the fund")
    false
  end

  # Prices belong to the instrument, so lending on one another fund holds would change that fund's value too. Sharing
  # one loan between funds needs each fund's share, which no screen asks for yet
  def taken_elsewhere?(loan)
    instrument = loan.investment_instrument
    return false if instrument.new_record?

    others = ->(model) { model.where(investment_instrument_id: instrument.id).where.not(fund_id: loan.fund_id).exists? }
    others.call(Loan) || others.call(AggregatePortfolioInvestment)
  end

  # Terms agreed earlier for this instrument (another fund's share, or a loan deleted and added again): the loan starts
  # where those terms are
  def join(loan)
    latest = loan.latest_version
    active = loan.active_version
    loan.update!(commitment_cents: LoanTerms.cents((active || latest).terms.dig("principal", "face_value")),
                 status: if active
                           "approved"
                         else
                           (latest.submitted? ? "submitted" : "draft")
                         end)
    LoanDuesRebuilder.call(loan, active) if active
  end

  def instrument(loan)
    existing = InvestmentInstrument.find_by(entity_id: loan.entity_id, portfolio_company_id: loan.portfolio_company_id, name: loan.name)
    return existing if existing

    InvestmentInstrument.create(entity_id: loan.entity_id, portfolio_company: loan.portfolio_company, name: loan.name,
                                currency: loan.currency.presence || loan.fund.currency, category: "Unlisted", sub_category: "Debt", sector: loan.portfolio_company.try(:sector))
  end
end
