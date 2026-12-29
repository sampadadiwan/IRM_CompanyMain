# ⑤ Records that a filing was made, with its proof. Marks it Evidenced, never Verified: only the SEC check does that.
# Worked examples H6, H7, X5, X6, X13 — openspec/changes/us-spv-filings/business-rules.md
class SpvFilingEvidence
  Result = Struct.new(:error) do
    def success? = error.nil?
  end

  # The usual ways a receipt or filed copy arrives
  CONTENT_TYPES = %w[application/pdf image/png image/jpeg].freeze
  MAX_BYTES = 20.megabytes

  def self.call(...)
    new(...).call
  end

  def initialize(filing:, user:, file:, filed_on:, filed_by:, accession: nil)
    @filing = filing
    @user = user
    @file = file
    @filed_on = filed_on
    @filed_by = filed_by
    @accession = accession.to_s.strip.presence
  end

  def call
    error = refusal
    return Result.new(I18n.t("spv_filings.errors.#{error}")) if error

    # Document and row together, or neither
    @filing.with_lock do
      store_document
      # A state notice has no accession number
      @filing.update!(status: "evidenced", filed_on: @filed_on, filed_by: @filed_by, evidenced_by: @user,
                      accession_number: @filing.sec? ? @accession : nil, not_required_reason: nil)
    end
    # The next amendment or renewal is dated from this filing
    SpvFilingSync.call(@filing.fund)
    SpvFormDVerifyJob.perform_later(@filing.id) if @filing.verifiable? && @filing.fund.spv_offering&.cik.present?
    Result.new
  rescue ActiveRecord::RecordInvalid => e
    Result.new(e.record.errors.full_messages.to_sentence)
  end

  private

  # The first thing wrong, as a key of spv_filings.errors
  def refusal
    return :confirm_first if @filing.provisional
    return :proof_missing if @file.blank?
    return :proof_type unless proof_acceptable?
    return :filed_on_missing if @filed_on.nil?
    return :date_future if @filed_on > Time.zone.today
    return :filed_by_missing unless SpvFiling::FILED_BY.key?(@filed_by)

    :accession if @filing.sec? && !@accession.to_s.match?(SpvFiling::ACCESSION)
  end

  def proof_acceptable?
    # Read from the file itself: the browser's content type is the sender's claim
    type = Marcel::MimeType.for(@file.tempfile)
    CONTENT_TYPES.include?(type) && @file.size <= MAX_BYTES
  end

  def store_document
    # Earlier proof is kept, so each upload needs its own name
    count = @filing.documents.count
    name = ["Proof of filing", (count + 1 if count.positive?)].compact.join(" ")
    Document.create!(entity_id: @filing.entity_id, owner: @filing, folder: @filing.document_folder, user: @user, name:, file: @file)
  end
end
