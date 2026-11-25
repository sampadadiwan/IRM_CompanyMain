# The kinds of CapHive document a storage connection can copy (document-storage-sync ②), each with the folder it
# lands in and whether a new connection copies it. A document's kind comes from what owns it — a capital call
# notice belongs to the investor's remittance, a distribution notice to the investor's payment, statements and
# agreements to the commitment, KYC documents to the investor's KYC, fund documents to the fund. Anything else
# (templates, a deal's papers, an entity logo) is never copied. Worked examples H1, E1, E2, E3.
module DocumentStorageKinds
  Kind = Data.define(:key, :label, :folder, :owner_type, :default_on, :help)

  ALL = [
    Kind.new(key: "call_notices", label: "Capital call notices", folder: "Capital call notices", owner_type: "CapitalRemittance",
             default_on: true, help: "The notice generated for each investor's remittance"),
    Kind.new(key: "distribution_notices", label: "Distribution notices", folder: "Distribution notices",
             owner_type: "CapitalDistributionPayment", default_on: true, help: "The notice generated for each investor's distribution payment"),
    Kind.new(key: "statements", label: "Statements (SOA)", folder: "Statements", owner_type: "CapitalCommitment", default_on: true,
             help: "Statements of account generated on a commitment"),
    Kind.new(key: "agreements", label: "Agreements and commitment documents", folder: "Agreements", owner_type: "CapitalCommitment",
             default_on: true, help: "Signed and generated commitment agreements, side letters and other commitment documents"),
    Kind.new(key: "kyc", label: "KYC documents", folder: "KYC", owner_type: "InvestorKyc", default_on: false,
             help: "Identity and address proofs on an investor's KYC (off unless you switch it on)"),
    Kind.new(key: "fund_documents", label: "Fund documents", folder: "Fund documents", owner_type: "Fund", default_on: false,
             help: "Documents kept on the fund itself, such as the PPM or LPA (off unless you switch it on)")
  ].freeze

  OWNER_TYPES = ALL.map(&:owner_type).uniq.freeze

  # Owner tags that are never investor-facing documents even on a copied owner
  EXCLUDED_TAGS = ["DB Dump", "logo", "Profile Image", "Style"].freeze

  module_function

  def keys = ALL.map(&:key)
  def fetch(key) = ALL.find { |kind| kind.key == key.to_s }
  def defaults = ALL.select(&:default_on).map(&:key)

  # The kind of a document, or nil when no kind covers it (H1, E1)
  # soa_template_ids: the statement templates among a batch's sources, found in one query (the backfill)
  def for(document, soa_template_ids: nil)
    return nil if document.template? || EXCLUDED_TAGS.include?(document.owner_tag)

    case document.owner_type
    when "CapitalRemittance" then fetch("call_notices")
    when "CapitalDistributionPayment" then fetch("distribution_notices")
    when "CapitalCommitment" then statement?(document, soa_template_ids) ? fetch("statements") : fetch("agreements")
    when "InvestorKyc" then fetch("kyc")
    when "Fund" then fetch("fund_documents")
    end
  end

  # A statement of account: the document or the template it was generated from is tagged SOA / investor statement
  def statement?(document, soa_template_ids = nil)
    return true if document.is_soa_template?
    return false if document.from_template_id.blank?
    return soa_template_ids.include?(document.from_template_id) if soa_template_ids

    owner_tag, tag_list = Document.with_deleted.where(id: document.from_template_id).pick(:owner_tag, :tag_list)
    soa_tags?(owner_tag, tag_list)
  end

  # Document#is_soa_template? on plucked columns (an unsaved Document, so the rule stays Document's own)
  def soa_tags?(owner_tag, tag_list)
    Document.new(owner_tag:, tag_list:).is_soa_template?
  end

  # Ready for investors: a generated document only once it is approved (the gate e-mail attachments and the investor
  # portal use); an uploaded or signed document at once
  def released?(document)
    needs_approval = document.owner_tag == "Generated" || document.subject_to_approval?
    !needs_approval || document.approved?
  end
end
