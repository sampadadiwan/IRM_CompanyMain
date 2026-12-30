# ⑥ Finds a Form D (or its amendment) on the SEC's public record and compares it with CapHive. The only code that sets
# Verified or Differs. When the SEC cannot be read, nothing changes.
# Worked examples H10, H11, E18–E22, X8–X11 — openspec/changes/us-spv-filings/business-rules.md
class SpvFormDVerification
  FORMS = { "form_d" => "D", "form_d_amendment" => "D/A" }.freeze

  # @return [Symbol] :verified, :differs, :not_found, :no_cik, :confirm_first or :not_applicable
  # Raises SecEdgarClient::Error or FormDDocument::Unreadable, with nothing changed
  def self.call(filing, client: SecEdgarClient.new)
    new(filing, client).call
  end

  def initialize(filing, client)
    @filing = filing
    @fund = filing.fund
    @client = client
  end

  def call
    return :not_applicable unless @filing.verifiable? && @filing.status != "not_required"
    return :confirm_first if @filing.provisional || @fund.first_sale_date.nil?

    cik = @fund.spv_offering&.cik
    # X11 — no request is made
    return :no_cik if cik.blank?

    # The SEC is asked before any lock is taken
    found = locate(@client.submissions(cik))
    if found.nil?
      # X9 — the status stays; the weekly sweep looks again later
      @filing.update_columns(checked_at: Time.current)
      return :not_found
    end

    form = FormDDocument.parse(@client.primary_doc(cik, found[:accession]))
    record(found, form)
  end

  private

  # The stored accession number, else the newest filing of the right form made since the clock started (H11)
  def locate(submissions)
    rows = submissions.select { |row| row[:form] == FORMS.fetch(@filing.kind) }
    return rows.find { |row| row[:accession] == @filing.accession_number } if @filing.accession_number.present?

    # Another row of this SPV already stands for that one
    taken = SpvFiling.where(fund_id: @fund.id).where.not(accession_number: nil).pluck(:accession_number)
    rows.select { |row| row[:filed_on] >= @filing.triggered_on && taken.exclude?(row[:accession]) }.max_by { |row| row[:filed_on] }
  end

  def record(found, form)
    results = FormDComparison.call(filing: @filing, form:, filed_on: found[:filed_on])
    outcome = results.any? { |row| row["result"] == "differs" } ? "differs" : "verified"
    turned = nil
    @filing.with_lock do
      # Changed while the SEC was being read (new proof, marked not required): this answer is about something else
      return :not_found if @filing.accession_number.present? && @filing.accession_number != found[:accession]
      return :not_applicable if @filing.status == "not_required"

      turned = outcome == "differs" && @filing.status != "differs"
      SpvFilingCheck.create!(entity_id: @filing.entity_id, spv_filing: @filing, outcome:, accession_number: found[:accession], results:)
      # H11 — filed by someone else: the public record gives the number and the day
      @filing.update!(status: outcome, checked_at: Time.current, accession_number: found[:accession],
                      filed_on: @filing.filed_on || found[:filed_on])
    end
    # E22 — once, when it turns
    SpvFilingNotices.differs(@filing) if turned
    # A newly found filing starts the next amendment's year
    SpvFilingSync.call(@fund)
    outcome.to_sym
  end
end
