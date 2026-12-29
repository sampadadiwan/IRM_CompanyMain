# frozen_string_literal: true

# MCP tool: the documents filed on one record, with their approval and e-signature state in the words the
# document page shows. Answers "where is Investor B's agreement?", "why is it not signed?" and, for a
# commitment, "why was it not generated?". list_documents cannot: it covers portfolio company files only.
#
# Never returned: a signer's email address, the document's text, a download link.
#
# It only reads: nothing is generated, approved or sent.
class ListRecordDocumentsTool < ApplicationMcpTool
  ontology "list_record_documents"

  # The records people ask about, each one a type McpRecordLookup can find
  RECORD_TYPES = %w[CapitalCommitment InvestorKyc CapitalCall CapitalRemittance CapitalDistribution
                    CapitalDistributionPayment Fund].freeze
  # Newest first. A fund can hold hundreds of files; one record's own documents are a handful.
  MAX_DOCUMENTS = 50
  # What the document page shows for a document or signer with no e-signature status
  NOT_SENT = "Not sent"
  # Every condition is met and it still has not gone out: someone has to send it
  NOT_SENT_YET = "nothing is blocking it; it has not been sent yet"

  # Signers and reasons a document was not generated are the fund team's business, never an investor's
  def self.accessible_by?(user)
    !user.curr_role_investor?
  end

  def self.call(server_context:, record_type:, record_id:)
    return error("record_type must be one of: #{RECORD_TYPES.join(', ')}") unless RECORD_TYPES.include?(record_type.to_s)

    user = server_context[:user]
    # The record must be one the user may open; missing and not visible read the same
    record, message = McpRecordLookup.find(user, record_type, record_id)
    return error(message) unless record

    documents, more = documents_for(user, record)
    json({
      record_type:, record_id: record.id,
      documents: documents.map { |document| row(document) },
      # Say so when the list is cut, or the newest rows read as "all of them"
      more_documents_not_listed: (true if more),
      generation_blockers: (generation_blockers(record) if record.is_a?(CapitalCommitment))
    }.compact)
  end

  # The record's documents this user may open: the list scope, then the document page's own rule.
  # @return [Array(Array<Document>, Boolean)] the documents, and whether there are more than the cap
  def self.documents_for(user, record)
    # One more than the cap tells "exactly 50" from "more than 50"
    rows = Pundit.policy_scope(user, Document).where(owner: record)
                 .includes(:folder, :e_signatures, :from_template)
                 .order(created_at: :desc, id: :desc).limit(MAX_DOCUMENTS + 1).to_a
    # Every row belongs to this record, which the user may already open: answer the policy's owner question
    # once, and hand it the owner, so neither is a query per document
    owner_visibility = { [record.class.polymorphic_name, record.id] => true }
    visible = rows.first(MAX_DOCUMENTS).select do |document|
      document.association(:owner).target = record
      policy = Pundit.policy(user, document)
      policy.owner_visibility = owner_visibility
      policy.show?
    end
    [visible, rows.size > MAX_DOCUMENTS]
  end

  def self.row(document)
    {
      id: document.id, name: document.name, tag: document.owner_tag.presence, folder: document.folder&.name,
      template: (true if document.template), generated_from: document.from_template&.name,
      approval: approval_label(document), created_at: document.created_at, esign: esign(document),
      view_link: "/documents/#{document.id}"
    }.compact
  end

  # Only a document generated from a template waits for approval; an uploaded one has no approval state
  def self.approval_label(document)
    return "Approved" if document.approved

    "Waiting for approval" if document.to_be_approved?
  end

  # The e-signature card and signer table of the document page. nil when the document has nobody to sign it.
  def self.esign(document)
    signers = document.e_signatures.sort_by { |signer| [signer.position || 0, signer.id] }
    return if signers.empty? && document.esign_status.blank?
    # A template's signers are only copied on to the documents made from it: it is never sent itself
    return if document.template

    {
      status: label(document.esign_status), not_sent_because: not_sent_because(document, signers).presence,
      expires_on: (document.esign_expires_at&.to_date if document.sent_for_esign),
      signers_sign_in_order: document.force_esign_order ? true : nil,
      signers: signers.each_with_index.map { |signer, index| signer_row(document, signer, signers.first(index)) }
    }.compact
  end

  # The record conditions of DocumentPolicy#send_for_esign?, as sentences. Change both together.
  def self.not_sent_because(document, signers)
    return [] if document.sent_for_esign

    reasons = []
    reasons << "the document is not approved" unless document.approved
    reasons << "a signer has no email address" if signers.any? { |signer| signer.email.blank? }
    reasons << "its e-signature request is #{label(document.esign_status).downcase}" if document.esign_expired?
    # US SPV member not eligible yet (DocumentPolicy#esign_refusal); asked only when nothing else holds it back
    refusal = SpvEligibility.esign_refusal(document) if reasons.empty?
    reasons << refusal.delete_prefix("Cannot send for e-signature: ") if refusal
    reasons.presence || [NOT_SENT_YET]
  end

  # @param earlier [Array<ESignature>] the signers before this one, in signing order
  def self.signer_row(document, signer, earlier)
    {
      signer: signer_label(signer, earlier.size + 1), signs_with: signer.signature_method_label.presence,
      status: label(signer.status),
      # With a fixed order, a signer gets the document only after everybody before them has signed
      waiting_for_an_earlier_signer: (true if waiting_turn?(document, signer, earlier)),
      email_missing: (true if signer.email.blank?), last_updated: signer.updated_at
    }.compact
  end

  # The label is free text: one that holds an email address is replaced by the signer's place
  def self.signer_label(signer, place)
    signer.label.blank? || signer.label.include?("@") ? "Signer #{place}" : signer.label
  end

  # ESignature#earlier_signer_pending?, worked out from the loaded signers (that method queries per signer)
  def self.waiting_turn?(document, signer, earlier)
    return false unless document.sent_for_esign && document.force_esign_order
    return false if signer.status.to_s.casecmp?("signed")

    earlier.any? { |other| !other.status.to_s.casecmp?("signed") }
  end

  # As the page writes a status: "Requested", or "Not sent" when there is none
  def self.label(status)
    status.presence&.titleize || NOT_SENT
  end

  # For a commitment: each Commitment Template, whether "Generate" would make it now, and why not. Asks the
  # generation job itself (CapitalCommitmentDocJob), so it cannot give a different reason from the run's.
  def self.generation_blockers(commitment)
    job = CapitalCommitmentDocJob.new
    # The commitment's own template replaces the fund's, and one named at onboarding is the only one used
    all = commitment.templates("Commitment Template").to_a
    return [{ reasons: ["No templates found: neither the fund nor the commitment has a Commitment Template"] }] if all.empty?

    templates = job.only_designated_template(commitment, all)
    if templates.empty?
      return [{ reasons: ["The commitment is set to use the template \"#{commitment.commitment_template_names.join(', ')}\", and there is none of that name. " \
                          "The templates there are: #{all.map(&:name).join(', ')}"] }]
    end

    templates.map do |template|
      reasons = template_blockers(job, commitment, template)
      { template: template.name, can_be_generated: reasons.empty?, reasons: reasons.presence }.compact
    end
  end

  # The checks DocGenJob#generate makes for one commitment and one template, in its order
  def self.template_blockers(job, commitment, template)
    reasons = []
    # Only the result already stored: checking now would write one, and this tool only reads
    check = TemplateCheck.current_for(template)
    reasons << "the template has a problem that stops it: #{check.stop_reason}" if check&.stops_generation?
    allowed, message = job.validate(commitment, template)
    reasons << message unless allowed
    # A document of this name that is signed, approved or out for signature is never replaced
    name = job.generate_doc_name(commitment, template, nil, nil).squish
    reasons << "a signed document already exists" if job.signed_document_already_exists?(commitment, name)
    reasons << "an approved document already exists" if job.approved_document_already_exists?(commitment, name)
    reasons << "a document is already sent for e-signature" if job.sent_for_esign_document_already_exists?(commitment, name)
    reasons
  end
end
