class CapitalCommitmentDocGenerator
  include CurrencyHelper
  include DocumentGeneratorBase

  attr_accessor :working_dir, :fund_doc_template_name

  # capital_commitment - we want to generate the document for this CapitalCommitment
  # fund document template - the document are we using as  template for generation
  def initialize(capital_commitment, fund_doc_template, start_date, end_date, user_id, options: nil)
    Rails.logger.debug { "CapitalCommitmentDocGenerator #{capital_commitment.id}, #{fund_doc_template.name}, #{start_date}, #{end_date}, #{user_id}, #{options} " }

    @fund_doc_template_name = fund_doc_template.name

    fund_doc_template.file.download do |tempfile|
      fund_doc_template_path = tempfile.path
      create_working_dir(capital_commitment)
      generate(capital_commitment, fund_doc_template_path, fund_doc_template)
      upload(fund_doc_template, capital_commitment, user_id: user_id)
    ensure
      cleanup
    end
  end

  # The merge data a commitment template is filled with, images aside (they download files). Shared with the
  # Template Check's record check (TemplateContextRegistry, add-sablon-template-check card ⑦), so both read
  # the same names and values.
  def self.context_for(capital_commitment)
    {
      date: Time.zone.today.strftime("%d %B %Y"),
      entity: capital_commitment.entity,
      fund: TemplateDecorator.decorate(capital_commitment.fund),
      capital_commitment: TemplateDecorator.decorate(capital_commitment),
      investor_kyc: TemplateDecorator.decorate(capital_commitment.investor_kyc),
      fund_unit_setting: TemplateDecorator.decorate(capital_commitment.fund_unit_setting),
      capital_remittances: TemplateDecorator.decorate_collection(capital_commitment.capital_remittances.verified.order(:created_at))
    }.merge(
      # The commitment date as the document's end date, no start date (dates.date_as_legal_end_date).
      # Built here so the Template Check's record check sees the same dates. E6, E13
      DocGeneratorHelper.top_level_dates_context(end_date: capital_commitment.commitment_date)
    )
  end

  private

  def generate(capital_commitment, fund_doc_template_path, fund_doc_template)
    template = Sablon.template(File.expand_path(fund_doc_template_path))

    context = self.class.context_for(capital_commitment)

    # Can we have more than one LP signer ?
    add_image(context, :investor_signature, capital_commitment.investor_kyc.signature)
    add_image(context, :profile_image, capital_commitment.investor_kyc.documents.where(owner_tag: "Profile Image").first&.file)
    add_image(context, :profile_image_2, capital_commitment.investor_kyc.documents.where(owner_tag: "Profile Image 2").first&.file) # rubocop:disable Naming/VariableNumber

    # This is only for dumping keys for debugging inside the template
    context.store :context, DocGenContext.new(context)

    Rails.logger.debug { "Using context #{context} to render template" }

    file_name = generated_file_name(capital_commitment)
    convert(template, context, file_name, template_name: @fund_doc_template_name, doc_template: fund_doc_template)

    # Sometimes we have additional documents we want to append to the contribution agreement.
    # E.x Kyc PAN, KYC address proof etc
    additional_footers = []

    if fund_doc_template.template_docs_to_append.present?
      doc_names = fund_doc_template.template_docs_to_append.downcase.split(",").map(&:strip)
      # Ensure the additional_footers are in the order specified in the append_to_commitment_agreement
      footer_docs = capital_commitment.investor_kyc.documents.where(name: doc_names).to_a.sort_by { |doc| doc_names.index(doc.name.downcase) || Float::INFINITY }
      Rails.logger.debug { "Appending #{footer_docs.map(&:name)} to the commitment agreement" }
      additional_footers += footer_docs
    end

    additional_footers += commitment_docs_to_append(capital_commitment, fund_doc_template)

    additional_footers += capital_commitment.documents.where(name: ["#{@fund_doc_template_name} Footer", "#{@fund_doc_template_name} Signature"])
    additional_headers = capital_commitment.documents.where(name: ["#{@fund_doc_template_name} Header", "#{@fund_doc_template_name} Stamp Paper"])
    add_header_footers(capital_commitment, file_name, additional_headers, additional_footers, nil, file_name: @fund_doc_template_name)
  end

  # Documents attached to the commitment itself, in the order the template lists them. A generated document
  # and its e-signed copy share a name and differ only in owner_tag, so an entry may be "Name:Tag" (no tag =
  # any copy). A tag may differ per entry: "Side Letter:Signed, NDA:Generated". A name with no matching
  # document is skipped, as with the KYC list above.
  def commitment_docs_to_append(capital_commitment, fund_doc_template)
    return [] if fund_doc_template.template_commitment_docs_to_append.blank?

    entries = fund_doc_template.template_commitment_docs_to_append.downcase.split(",").map(&:strip).compact_blank.map do |entry|
      name, _, tag = entry.rpartition(":")
      name.blank? ? [tag.strip, nil] : [name.strip, tag.strip.presence] # no colon: rpartition leaves the name in `tag`
    end
    # LOWER() so the match is case-insensitive on every database, not only under MySQL's default collation
    docs = capital_commitment.documents.where("LOWER(documents.name) IN (?)", entries.map(&:first)).to_a
    picked = entries.flat_map do |name, tag|
      docs.select { |doc| doc.name.downcase == name && (tag.nil? || doc.owner_tag.to_s.downcase == tag) }
    end.uniq
    Rails.logger.debug { "Appending commitment documents #{picked.map(&:name)} to the commitment agreement" }
    picked
  end
end
