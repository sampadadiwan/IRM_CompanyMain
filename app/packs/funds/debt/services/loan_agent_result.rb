# ⑨ One report of a loan agent as its page shows it: the proposals, who asked and for what, and what has been saved since the
# report was written. The same few queries whatever the number of proposals.
# Worked examples H-GA–H-GE, E-GB, X-GF — openspec/changes/debt-fund-management/phase9-agents.md#11-queries-and-limits
class LoanAgentResult
  TITLES = { "LoanReceiptsAgent" => "Proposed receipts", "LoanCovenantsAgent" => "Proposed from a document", "LoanReviewAgent" => "Loan review" }.freeze
  # Rows a person looks at first
  ORDER = %w[matched part more check recorded none].freeze

  attr_reader :report

  # @return [Hash, nil] one proposal of a report on this record, for the form it opens (LoanCovenantsController,
  #   LoanCovenantTestsController). A report of another record, or one this person can't use, is refused
  def self.proposal(id, key, owner:, user:)
    report = LoanAgentReportPolicy::Scope.new(user, SupportAgentReport).resolve.where(owner:).includes(:support_agent, :owner).find(id)
    raise Pundit::NotAuthorizedError unless LoanAgentReportPolicy.new(user, report).use?

    found = Array(report.json_fields["proposals"]).find { |p| p["key"] == key.to_s }
    found&.merge("document_id" => report.json_fields.dig("input", "document_id"))
  end

  def initialize(report, user)
    @report = report
    @user = user
  end

  def title = TITLES.fetch(type)
  def type = report.support_agent.agent_type
  def fields = report.json_fields
  def ready? = report.completed?
  def problem = fields["problem"] || fields["error_message"]
  def input = fields["input"].to_h

  # Runs from the schedule have no one
  def asked_by = fields["asked_by"]

  # ---------- Receipts ----------

  # E-GB: a row recorded since the report was written can't be ticked any more
  def rows
    @rows ||= begin
      since = recorded_since
      Array(fields["proposals"]).map { |p| p["row"].in?(since) ? p.merge("status" => "recorded", "reason" => "Recorded since this was read") : p }.sort_by { |p| [ORDER.index(p["status"]), p["row"]] }
    end
  end

  def usable = rows.select { |p| p["status"].in?(LoanStatementMatcher::USABLE) }

  # ---------- Covenants ----------

  def proposals = Array(fields["proposals"])

  # Results saved since for the dates proposed, as [covenant id, ISO date]: the form will ask why they change (X-GF)
  def results_since
    @results_since ||= begin
      pairs = proposals.select { |p| p["offer"] == "result" && p["test_on"] }.map { |p| [p["covenant_id"], p["test_on"]] }
      pairs.empty? ? [] : LoanCovenantTest.counting.where(loan_covenant_id: pairs.map(&:first).uniq, test_on: pairs.map(&:last).uniq).where.not(result: LoanCovenantRecorder::GAPS).pluck(:loan_covenant_id, :test_on).map { |id, on| [id, on.iso8601] }
    end
  end

  # Names of the covenants the loan has now, to spot one that is there already
  def names_now = @names_now ||= report.owner.loan_covenants.running.pluck(:name).to_set { |name| name.downcase.gsub(/[^\p{L}\p{N}]/, "") }

  def there_already?(proposal) = names_now.include?(proposal["name"].downcase.gsub(/[^\p{L}\p{N}]/, ""))

  private

  # Row numbers whose money is on a loan now
  def recorded_since
    offered = Array(fields["proposals"]).select { |p| p["status"].in?(LoanStatementMatcher::USABLE) }
    return [] if offered.empty?

    known = LoanReceipt.live.cash.where(loan_id: offered.pluck("loan_id").uniq).order(:id).pluck(:loan_id, :reference, :received_on, :cash_cents)
    offered.filter_map do |p|
      at = known.index { |receipt| same?(p, *receipt) } or next
      # One receipt answers for one row, as in LoanStatementMatcher
      known.delete_at(at)
      p["row"]
    end
  end

  # Two references decide by themselves; otherwise the same loan, day and amount
  def same?(row, loan_id, reference, on, cents)
    mine, theirs = [row["reference"], reference].map { |text| LoanStatementMatcher.reference_key(text) }
    return mine == theirs if mine && theirs

    loan_id == row["loan_id"] && on.iso8601 == row["on"] && cents.to_i == row["cents"]
  end
end
