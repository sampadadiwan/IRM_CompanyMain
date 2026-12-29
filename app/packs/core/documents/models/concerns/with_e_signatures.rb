module WithESignatures
  extend ActiveSupport::Concern

  included do
    # Document can have many e_signatures attached
    has_many :e_signatures, as: :owner, dependent: :destroy
    has_many :stamp_papers, as: :owner, dependent: :destroy
    # Template can be setup with e_signatures required for generated docs
    accepts_nested_attributes_for :e_signatures, :stamp_papers, allow_destroy: true
    validates_associated :e_signatures, :stamp_papers
    validate :no_duplicate_esign_emails
  end

  def no_duplicate_esign_emails
    emails = e_signatures.reject(&:marked_for_destruction?)
                         .map { |e| e.email.to_s.strip.downcase }
    # checks if any email appears more than once
    # ignores blank emails
    dups = emails.compact_blank.group_by { |e| e }.select { |_k, v| v.size > 1 }.keys
    errors.add(:e_signatures, "contain duplicate emails: #{dups.join(', ')}") if dups.any?
  end

  def esign?
    e_signatures.any?
  end

  # This gets called from the document generator, and returns the e_signatures for the document, based on the e_signatures in the template and data in the model
  # The e_signature in the template document is just a placeholder with a label
  # The e_signature in the generated document is the actual e_signature, with the user who needs to sign
  # The model must have a method with the same name as the label in the e_signature, which returns the user who needs to sign. Ex - if the e_signature label is "Buyer", then the model must have a method called "buyer" which returns the user who needs to sign
  def e_signatures_for(model)
    return unless esign? && model

    @position = 1
    e_signatures.order(:id).map do |e_signature|
      method = e_signature.label.delete(' ').underscore
      allowed_methods = %w[investor_signatories fund_signatories buyer_signatories seller_signatories]
      if model.respond_to?(method) && allowed_methods.include?(method)
        process_allowed_methods(model, method, e_signature)
      else
        process_other_labels(model, e_signature)
      end
    end.flatten
  end

  def process_allowed_methods(model, method, e_signature)
    e_signatures_created = []
    model.send(method)&.each do |email|
      email = email&.strip&.downcase
      e_signatures_created << create_e_signature(email, e_signature.label&.singularize, model, e_signature)
    end
    e_signatures_created
  end

  def process_other_labels(model, e_signature)
    e_signatures_created = []
    email = e_signature.notes&.strip&.downcase
    e_signatures_created << create_e_signature(email, e_signature.label, model, e_signature)
    e_signatures_created
  end

  def create_e_signature(email, label, _model, e_signature)
    e_signature = e_signature.dup
    e_signature.assign_attributes(email:, label:, position: @position)
    @position += 1
    e_signature
  end

  def stamp_papers_for(model)
    stamp_papers.map(&:dup) if stamp_papers && model
  end

  # This can be called from the controller to send the document for e-signing
  def send_for_esign(force: false, user_id: nil)
    if signature_enabled
      Rails.logger.debug { "Signature enabled for #{name}, sending for eSigning" }
      if !sent_for_esign || force
        Rails.logger.debug { "Sending #{name} #{id} for eSigning" }
        # Tell the provider to send it for eSigning
        EsignJob.perform_later(id, user_id)
        true
      else
        Rails.logger.debug { "Document #{name} #{id} already queued for eSigning" }
        false
      end
    else
      Rails.logger.debug { "Signature not enabled for #{name}" }
      false
    end
  end

  # called by the provider once esign is completed. Returns whether this call actually did the
  # completion (vs. a no-op because another concurrent call already had) - the atomic update_all
  # below is what protects against a document getting marked completed twice (e.g. a webhook and
  # a manual "fetch updates" landing close together), so callers that do extra provider-side work
  # on completion (downloading a signed copy, a certificate, etc.) should gate that work on this
  # return value too, or it'll run once per caller instead of once per document.
  def signature_completed(signed_doc_from_provider)
    if Document.where(id:).where.not(esign_status: "completed").update_all(esign_status: "completed").positive?
      # We create a new document, and leave the old one intact.
      signed_doc = Document.new(attributes.slice("entity_id", "name", "orignal", "download", "printing", "user_id"))
      signed_doc.file = File.open(signed_doc_from_provider, "rb")
      signed_doc.from_template = self
      signed_doc.owner = owner
      # A document with no owner has no owner folder for the copy to fall back on
      signed_doc.folder = folder if owner.nil?
      signed_doc.owner_tag = "Signed"
      signed_doc.approved = true
      signed_doc.send_email = false
      signed_doc.locked = true
      signed_doc.save
      # CKYC 2.0: a signed CKYC consent form downloads the investor's record (Ckyc::ConsentDocuments);
      # only with CKYC_VERSION=2 (restore-ckyc-1-0 E18)
      Ckyc::ConsentDocuments.signed(self, signed_doc) if Ckyc.v2?
      # A US SPV investor has signed: the first sale date is proposed now, not at night (us-spv-filings H1)
      SpvFirstSaleJob.perform_later(owner.fund_id) if owner.is_a?(CapitalCommitment) && owner.fund.us_spv?
      true
    else
      Rails.logger.debug { "Document #{name} #{id} already marked as completed, hence skipping" }
      false
    end
  end

  # Attaches a provider-supplied supplementary eSign file (e.g. Zoho's completion certificate, Digio's audit trail)
  # as its own Document, alongside the signed copy. Deliberately not tagged "Signed" - that tag
  # drives Document.signed/.signed?/DocumentsBulkActionJob behavior, which should stay keyed to
  # the actual signed copy only.
  def attach_esign_supplementary_document(file_path, name_suffix:, owner_tag:)
    supplementary_doc = Document.new(attributes.slice("entity_id", "orignal", "download", "printing", "user_id"))
    supplementary_doc.name = "#{name} - #{name_suffix}"
    supplementary_doc.file = File.open(file_path, "rb")
    supplementary_doc.from_template = self
    supplementary_doc.owner = owner
    supplementary_doc.folder = folder if owner.nil?
    supplementary_doc.owner_tag = owner_tag
    supplementary_doc.approved = true
    supplementary_doc.send_email = false
    supplementary_doc.locked = true
    supplementary_doc.save
  end
end
