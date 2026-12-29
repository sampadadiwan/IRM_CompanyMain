# Removes the SPV and its commitments while nothing has happened to it (design ⑥). Investors, KYCs and logins
# are kept. Every check is an exists?; removal is the usual soft delete, in one transaction.
# Worked examples H8, H9, E17, X18–X20 — openspec/changes/us-spv-vehicle-and-conversion/design.md#worked-examples
class SpvConversionUndo
  MONEY_MESSAGE = "Money has been received, so this SPV cannot be undone.".freeze
  RECORDS_MESSAGE = "This SPV has units, ledger entries, distributions or commitments added by hand, so it cannot be undone.".freeze
  SIGNED_MESSAGE = "A document has been signed, so this SPV cannot be undone.".freeze

  FILINGS_MESSAGE = "The first sale is confirmed or a filing has been made, so this SPV cannot be undone.".freeze

  Result = Struct.new(:ok, :error) do
    def success?
      ok
    end
  end

  def self.call(conversion, user:)
    new(conversion, user).call
  end

  def initialize(conversion, user)
    @conversion = conversion
    @user = user
  end

  def call
    error = nil
    DeferJobsToCommit.during do
      ActiveRecord::Base.transaction(requires_new: true) do
        # Lock order everywhere: the fund, then the conversion
        fund = Fund.lock.find_by(id: @conversion.fund_id)
        @conversion.lock!
        error = refusal(fund)
        next if error

        remove(fund)
        # A payment import does not lock the fund: look for money once more, just before committing. A locking read:
        # MySQL's plain reads repeat this transaction's first snapshot, so would never see a payment made since
        error = MONEY_MESSAGE if CapitalRemittancePayment.lock.exists?(fund_id: fund.id)
        raise ActiveRecord::Rollback if error

        @conversion.update!(status: "undone", active_io_id: nil, undone_at: Time.zone.now, undone_by_id: @user.id)
      end
    end
    Rails.logger.info { "SpvConversionUndo #{@conversion.id} refused: #{error}" } if error
    Result.new(error.nil?, error)
  rescue ActiveRecord::RecordNotDestroyed => e
    # Something added to the SPV since refuses to be deleted; the transaction has rolled back
    Result.new(false, "This SPV cannot be undone: #{e.record.errors.full_messages.to_sentence.presence || 'it has other records'}")
  end

  private

  def refusal(fund)
    return "This SPV creation cannot be undone." unless @conversion.completed? && fund

    money_refusal(fund) || records_refusal(fund) || signed_refusal(fund) || filings_refusal(fund)
  end

  # X18 — a collected amount can stand on a remittance without a payment row, or before it is verified
  def money_refusal(fund)
    paid = CapitalRemittancePayment.exists?(fund_id: fund.id) ||
           CapitalRemittance.where(fund_id: fund.id).where("collected_amount_cents > 0").exists? ||
           CapitalCommitment.where(fund_id: fund.id).where("collected_amount_cents > 0").exists?
    MONEY_MESSAGE if paid
  end

  # X19 — including a commitment this conversion did not make
  def records_refusal(fund)
    made = @conversion.spv_conversion_lines.select(:capital_commitment_id)
    other = FundUnit.exists?(fund_id: fund.id) || AccountEntry.exists?(fund_id: fund.id) ||
            CapitalDistribution.exists?(fund_id: fund.id) ||
            CapitalCommitment.where(fund_id: fund.id).where.not(id: made).exists?
    RECORDS_MESSAGE if other
  end

  # X20, X25, X26 — a signature is a record of an agreement, so one signer on any document of the SPV, its
  # commitments, calls or remittances is enough; the other signers may still be waiting
  def signed_refusal(fund)
    documents = Document.where(owner_type: "Fund", owner_id: fund.id)
    [CapitalCommitment, CapitalCall, CapitalRemittance].each do |owner|
      documents = documents.or(Document.where(owner_type: owner.name, owner_id: owner.where(fund_id: fund.id).select(:id)))
    end

    signed = documents.exists?(esign_status: Document::ESIGN_COMPLETED_STATUSES) || documents.exists?(owner_tag: "Signed") ||
             ESignature.where(document_id: documents.select(:id)).exists?(status: %w[signed completed])
    SIGNED_MESSAGE if signed
  end

  # X28 — the SEC or a state may hold a record of this SPV: a confirmed first sale, uploaded proof, or a Form D found
  # on the public record. A date that is only proposed, and filings that are only owed, go with the SPV
  def filings_refusal(fund)
    filed = fund.first_sale_date.present? ||
            (SpvFilingAccess.ready? && SpvFiling.exists?(fund_id: fund.id, status: SpvFiling::PROVEN))
    FILINGS_MESSAGE if filed
  end

  def remove(fund)
    CapitalCommitment.where(fund_id: fund.id).find_each(&:destroy!)
    # Takes unpaid calls and their remittances with it (E17)
    Fund.find(fund.id).destroy!
  end
end
