module CommitmentDocuments
  extend ActiveSupport::Concern

  def folder_path
    "#{fund.folder_path}/Commitments/#{investor.investor_name.delete('/')}-#{folio_id.delete('/')}"
  end

  def document_list
    # fund.commitment_doc_list&.split(",")
    docs = fund.documents.templates.map(&:name)
    docs += fund.documents.templates.map { |d| ["#{d.name} Header", "#{d.name} Footer"] }.flatten
    docs += fund.commitment_doc_list.split(",").map(&:strip) if fund.commitment_doc_list.present?
    # Offering the exact label the extraction agent watches for is what lets an
    # upload auto-trigger obligation extraction — a hand-typed name never matches.
    docs << side_letter_document_label if side_letter_document_label
    docs += ["Other"] if docs.present?
    docs.uniq.sort
  end

  # The side letter document label for this tenant, or nil when the Side Letter
  # Obligation agent is off. The flag is a cheap bitmask read, so the agent row
  # is only fetched for tenants actually running the feature.
  def side_letter_document_label
    return nil unless entity&.support_agents&.set?(:side_letter_obligation_agent)

    agent = SupportAgent.where(entity_id: entity_id, agent_type: "SideLetterObligationAgent").last
    SideLetterObligationAgent.doc_label(agent)
  end

  class_methods do
    # The documents an LP may see, out of docs (one folio's documents, or many folios'): approved generated
    # documents, plus every other document that is not a template. One definition for docs_for_investor and
    # the LP folio cards' batched read (CapitalCommitmentFolioTotalsHelper), so the two never differ.
    def investor_visible_documents(docs)
      docs.where(owner_tag: "Generated", approved: true).or(docs.where.not(owner_tag: "Generated")).or(docs.where(owner_tag: nil)).not_template
    end
  end

  def docs_for_investor
    self.class.investor_visible_documents(documents)
  end

  # Retrieves the templates to be used for rendering as Investor Statement, FRA etc.
  # Per-commitment customisation: a template on this commitment with the SAME NAME as one of the fund's
  # templates replaces it - for this commitment only (docs/commitment_template_overrides.md).
  #   - the fund's templates of the tag, narrowed by name: / id: when given
  #   - each one this commitment overrides (same name, any tag) is swapped for the commitment's own
  #   - the rest stay the fund's - the SAME narrowed set, so a picked id: or name: never widens to every
  #     other template of the tag (CO-H2: a statement run for "Quarterly Statement" used to hand an
  #     overriding folio every other statement template too)
  def templates(owner_tag, name: nil, id: nil)
    # 1) The fund's templates of the tag, narrowed as asked
    fund_templates = fund.documents.templates.where(owner_tag:)
    fund_templates = fund_templates.where(name:) if name
    fund_templates = fund_templates.where(id:) if id
    # Loaded once: their names come from the loaded rows, and the same rows are returned when nothing overrides them
    fund_templates = fund_templates.to_a
    fund_template_names = fund_templates.map(&:name)
    # 2) This commitment's own templates that override one of those by name (none to look for without fund templates)
    commitment_templates = fund_template_names.empty? ? [] : documents.templates.where(name: fund_template_names).to_a

    # 3) Override wins: drop the fund templates the commitment replaced, keep the others of the narrowed set
    overridden_names = commitment_templates.map(&:name)
    fund_templates = fund_templates.reject { |template| overridden_names.include?(template.name) } if overridden_names.any?

    # Legacy data can hold two live templates with the same owner_tag AND name on one owner
    # (a revised template uploaded without deleting the old one; Document now validates
    # against this, but rows created before that validation still exist). Every DocGenJob
    # subclass keys its "delete the previous generated doc" step on template.name, so feeding
    # it two same-named templates makes it generate a notice, delete it, and generate it again
    # — which the investor sees as a document link that goes "access denied" seconds later.
    # Collapse to one template per name, preferring the newest upload (highest id): that's
    # the one the user most recently intended to use, and it's stable across runs.
    dedupe_templates_by_name(commitment_templates + fund_templates)
  end

  # The templates this commitment's KYC may generate (Document#allows_generation_for?): every template for a verified
  # KYC, only the unticked ones for an unverified KYC, none without a KYC. Feeds the Actions menu and the statement
  # form (template-kyc-verification-toggle H4, E5, E6).
  def generatable_templates(owner_tag)
    templates(owner_tag).select { |template| template.allows_generation_for?(investor_kyc) }
  end

  private

  # Keeps one Document per name, the most recently created (highest id). Commitment-level
  # overrides are listed before fund-level ones by the caller, and the two sets never share
  # a name (fund templates overridden by the commitment are dropped above), so the
  # collapse only ever removes true duplicates within the same owner. Order of first
  # appearance is preserved so job notification numbering stays deterministic.
  def dedupe_templates_by_name(templates)
    templates.group_by(&:name).values.map { |same_name| same_name.max_by(&:id) }
  end
end
