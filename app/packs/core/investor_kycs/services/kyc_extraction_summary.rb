# What the KYC document extractor found on one KYC, in a few words: for lists and reports, where the
# KYC page's Extraction Report tab would be too much. Reads InvestorKyc#extraction_results (written by
# KycDocExtractorAgent) and counts the same way as that tab (investor_kycs/_details).
#
# Gives outcomes, field names and document names only, never the values read from the documents: those
# stay on the tab, which only the fund's own staff see.
class KycExtractionSummary
  NOT_RUN = "Not Run".freeze
  NO_ISSUES = "No Issues".freeze
  # Worst first, the order the KYC form's badge uses (investor_kycs/_extraction_indicator)
  ISSUES = ["Invalid Doc", "Mismatch", "Partial Match", "Stale Doc"].freeze
  STATUSES = [*ISSUES, NO_ISSUES, NOT_RUN].freeze

  # A result's field as these lists and the Extraction Report tab (investor_kycs/_details) name it. A name in capitals
  # (PAN) stays as it is: humanize makes it "Pan", while the KYC page and its popups say "PAN"
  def self.field_label(target_field)
    name = target_field.to_s
    name.match?(/\A[A-Z0-9_]+\z/) ? name.tr("_", " ") : name.humanize.titleize
  end

  def initialize(kyc)
    @results = Array(kyc.extraction_results).grep(Hash)
  end

  def run?
    @results.any?
  end

  # The worst thing found
  def status
    return NOT_RUN unless run?

    ISSUES.find { |issue| issues[issue].any? } || NO_ISSUES
  end

  def needs_review?
    ISSUES.include?(status)
  end

  # "2 mismatches, 1 partial match, 5 verified, 6 extracted" - the tab's badges as text
  def counts
    parts = [[issues["Invalid Doc"].size, "invalid doc"], [issues["Mismatch"].size, "mismatch"],
             [issues["Partial Match"].size, "partial match"], [issues["Stale Doc"].size, "stale doc"]]
            .filter_map { |count, label| "#{count} #{label.pluralize(count)}" if count.positive? }
    parts += %w[verified extracted].filter_map { |status| "#{fields(status).size} #{status}" if fields(status).any? }
    parts.join(", ").presence
  end

  # "Mismatch: Address, Name Nominee1; Stale Doc: CML" - what somebody has to look at
  def to_review
    issues.filter_map { |issue, names| "#{issue}: #{names.join(', ')}" if names.any? }.join("; ").presence
  end

  def last_extracted_on
    # ISO 8601 text, so the greatest is the latest
    latest = @results.filter_map { |result| result["extracted_at"].presence }.max
    Time.zone.parse(latest)&.to_date if latest
  end

  private

  # issue => the fields (or documents) that have it
  def issues
    @issues ||= {
      "Invalid Doc" => documents { |result| result["document_valid"] == false },
      "Mismatch" => fields("mismatch"),
      "Partial Match" => fields("partial_match"),
      "Stale Doc" => documents { |result| result["freshness_status"] == "stale" }
    }
  end

  # A result without a target field is about a whole document, not a field
  def fields(status)
    @results.select { |result| result["target_field"].present? && result["status"] == status }
            .map { |result| self.class.field_label(result["target_field"]) }
  end

  # One document can feed several fields: each is named once
  def documents(&)
    @results.select(&).pluck("primary_doc").uniq
  end
end
