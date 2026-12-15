module AllocationReview
  # Which of the fund's data an allocation run reads was edited after the run. Read from what is stored anyway:
  # each row's last change, and the change history.
  #
  # A row's last change alone is not enough: filing a document on a folio moves it without changing the folio.
  # So where a record keeps a change history, only a change to one of its values counts.
  class EditsSince
    # Rows newer than the run whose history is looked at, per source
    MAX_ROWS = 500
    # Changes that no formula reads
    NOT_INPUTS = %w[updated_at lock_version document_folder_id slug import_upload_id notes notification_sent compliant
                    esign_required esign_completed esign_provider esign_link esign_emails payment_proof_data].freeze

    # @param rules [Array<String>] the text of the run's rules: some data is loaded for every run and read by few
    def initialize(fund, start_date:, end_date:, since:, rules: [])
      @fund = fund
      @rules = rules
      @start_date = start_date
      @end_date = end_date
      @since = since
    end

    # @return [Array<Hash>] [{ what: "Commitments", last_edited_at: "…" }]
    def call
      sources.filter_map do |what, relation|
        latest = last_edit(relation)
        { what:, last_edited_at: latest.iso8601 } if latest
      end
    end

    private

    def last_edit(relation)
      rows = relation.unscope(:order).where(relation.arel_table[:updated_at].gt(@since))
      klass = relation.klass
      # No change history: the row's own last change is all there is
      return rows.maximum(:updated_at) unless klass.respond_to?(:auditing_enabled) && klass != AccountEntry

      ids = rows.limit(MAX_ROWS).pluck(:id)
      return if ids.empty?

      Audited.audit_class.where(auditable_type: klass.polymorphic_name, auditable_id: ids).where("created_at > ?", @since)
             .select(:id, :audited_changes, :created_at).reject { |audit| (audit.audited_changes.to_h.keys - NOT_INPUTS).empty? }.map(&:created_at).max
    end

    # What the engine loads for a run, by the name a fund manager knows it by
    def sources
      funds = { fund_id: @fund.id }
      {
        "Commitments" => CapitalCommitment.where(funds),
        "Commitment adjustments" => CommitmentAdjustment.where(funds),
        "Remittances" => CapitalRemittance.where(funds),
        "Remittance payments" => CapitalRemittancePayment.where(funds),
        "Distribution payments" => CapitalDistributionPayment.where(funds),
        "Unit settings" => FundUnitSetting.where(funds),
        "Fund units" => FundUnit.where(funds),
        # Its history leaves out what a revaluation recomputes, so only people's edits count
        "Portfolio investments" => PortfolioInvestment.where(funds),
        # Entries people uploaded or typed for the period: fund and date lead the index
        "Uploaded entries" => AccountEntry.where(funds).where(reporting_date: @start_date..@end_date, generated: false),
        "Valuations" => Valuation.where(owner_type: "Investor", owner_id: company_ids, valuation_date: ..@end_date),
        "Exchange rates" => ExchangeRate.where(entity_id: @fund.entity_id, as_of: ..@end_date)
      }.merge(kycs)
    end

    # KYCs are edited all the time for reasons of their own, so they count only when a rule reads them
    def kycs
      return {} unless @rules.any? { |rule| rule.to_s.include?("investor_kyc") }

      { "Investor KYCs" => InvestorKyc.where(id: CapitalCommitment.where(fund_id: @fund.id).unscope(:order).where.not(investor_kyc_id: nil).select(:investor_kyc_id)) }
    end

    def company_ids
      PortfolioInvestment.where(fund_id: @fund.id).unscope(:order).distinct.pluck(:portfolio_company_id)
    end
  end
end
