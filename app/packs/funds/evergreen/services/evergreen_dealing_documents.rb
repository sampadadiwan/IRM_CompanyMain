# Contract notes and redemption advices on a dealing date (open-ended-funds § Dealing-date documents).
# Templates are optional:
#  - no "Contract Note Template" / "Redemption Advice Template" for the folio → the investor email goes
#    out as soon as units are allotted / the redemption is paid (no PDF);
#  - a template → ① Generate documents (EvergreenDocumentsJob) → ② Approve & send (emails with the PDF).
class EvergreenDealingDocuments
  TAGS = { contract_note: "Contract Note Template", redemption_advice: "Redemption Advice Template" }.freeze

  # Answers template_for for many fills of one fund from a few queries, instead of the ~4 queries
  # CapitalCommitment#templates runs per call. A dealing date page asks it up to five times per fill
  # (orphaned, to_generate, the status badge, the actions column twice), so a 500-investor date cost
  # ~10,000 queries per view. Build one per page or job and pass it along; it is never cached
  # globally, so a template uploaded between two requests is always seen.
  #
  # Same answer as CommitmentDocuments#templates(tag).first:
  #  - fund templates of the tag; a commitment template with the same NAME overrides it
  #  - when a commitment overrides any, the fund side becomes all the fund's documents of the tag
  #    whose name the commitment did not override (not only templates - as #templates does)
  #  - one document per name, the highest id, in order of first appearance (#dedupe_templates_by_name)
  class TemplateResolver
    def initialize(fund)
      @fund = fund
      @by_tag = {}
      @generation_ran = {}
    end

    def template_for(fill)
      commitment = fill.dealing_order.capital_commitment
      return nil unless commitment
      # A fill of another fund (never expected) takes the original per-commitment path
      return commitment.templates(TAGS[EvergreenDealingDocuments.kind(fill)])&.first if commitment.fund_id != @fund.id

      data = tag_data(TAGS[EvergreenDealingDocuments.kind(fill)])
      overrides = data[:overrides][commitment.id] || []
      fund_side = if overrides.any?
                    # where.not(name: ...) in SQL also drops NULL names, so this does too
                    overridden = overrides.map(&:name)
                    data[:fund_tagged].call.reject { |d| d.name.nil? || overridden.include?(d.name) }
                  else
                    data[:fund_templates]
                  end
      # CommitmentDocuments#dedupe_templates_by_name: one per name, highest id, first appearance order
      (overrides + fund_side).group_by(&:name).values.map { |same| same.max_by(&:id) }.first
    end

    # Has Generate documents already run for this date? (a fill without a document then failed - X30)
    def generation_ran?(dealing_date)
      @generation_ran.fetch(dealing_date.id) do
        @generation_ran[dealing_date.id] = dealing_date.dealing_fills.where.not(document_id: nil).exists?
      end
    end

    private

    # Per tag, loaded once: the fund's templates, every commitment override of those names (one
    # query for all commitments), and - only if some commitment overrides - the fund's tagged documents
    def tag_data(tag)
      @by_tag[tag] ||= begin
        # 1) fund.documents.templates.where(owner_tag:) - the fund's templates of this tag
        # .order(:id) on all three: the originals have no ORDER BY and come back in id order through
        # the per-owner index; pinning it keeps .first identical even under a different query plan
        fund_templates = @fund.documents.templates.where(owner_tag: tag).order(:id).to_a
        names = fund_templates.map(&:name)
        # 2) documents.templates.where(name: fund_template_names) for every commitment of the fund at once
        overrides = if names.empty?
                      {}
                    else
                      Document.templates.where(owner_type: "CapitalCommitment", owner_id: @fund.capital_commitments.select(:id), name: names)
                              .order(:id).to_a.group_by(&:owner_id)
                    end
        # 3) fund.documents.where(owner_tag:) - needed only for a commitment with overrides, so lazy
        fund_tagged = nil
        { fund_templates:, overrides:, fund_tagged: -> { fund_tagged ||= @fund.documents.where(owner_tag: tag).order(:id).to_a } }
      end
    end
  end

  class << self
    def kind(fill) = fill.subscription? ? :contract_note : :redemption_advice

    # The folio's template for this fill (a folio-level template overrides the fund's), or nil.
    # Pass a TemplateResolver when asking for many fills (a page, a job) - same answer, few queries.
    def template_for(fill, resolver = nil)
      return resolver.template_for(fill) if resolver

      fill.dealing_order.capital_commitment&.templates(TAGS[kind(fill)])&.first
    end

    # One resolver for a dealing date's fund (see TemplateResolver)
    def resolver(dealing_date) = TemplateResolver.new(dealing_date.fund)

    # Does the fund use any document template? (drives the journey's optional document steps)
    def templates?(fund)
      fund.documents.templates.exists?(owner_tag: TAGS.values)
    end

    # Called once units are allotted / cancelled for a fill (also on a retried allotment)
    def settled(fill)
      send_email(fill) unless fill.document_sent_at || template_for(fill)
      fill.dealing_order.journey_progress!
      fill.dealing_date.journey_progress!
    end

    # Settled fills of the dealing date that need a document generated (one resolver for all of them)
    def to_generate(dealing_date, resolver = self.resolver(dealing_date))
      dealing_date.dealing_fills.where.not(fund_unit_id: nil).where(document_id: nil, document_sent_at: nil)
                  .includes(dealing_order: :capital_commitment).select { |f| template_for(f, resolver) }
    end

    # Generated documents not yet sent — waiting for approval, or approved but the send failed midway
    # (Approve & send picks both up, so a failure can be retried)
    def awaiting_approval(dealing_date)
      dealing_date.dealing_fills.where(document_sent_at: nil).where.not(document_id: nil).includes(:document)
                  .select(&:document)
    end

    # Settled, unsent fills with neither a document nor a template (the template was removed after
    # settlement): they get the plain email so the date can still close
    def orphaned(dealing_date, resolver = self.resolver(dealing_date))
      dealing_date.dealing_fills.where.not(fund_unit_id: nil).where(document_id: nil, document_sent_at: nil)
                  .includes(dealing_order: :capital_commitment).reject { |f| template_for(f, resolver) }
    end

    # ① Generate every missing document (idempotent: only fills without one); then tell approvers
    def generate(dealing_date, user_id)
      made = 0
      errors = []
      # One resolver for the whole run: orphaned, to_generate and each fill's template below
      resolver = self.resolver(dealing_date)
      orphaned(dealing_date, resolver).each { |fill| send_email(fill) }
      to_generate(dealing_date, resolver).each do |fill|
        # Lock and re-check, so a double click or a parallel Regenerate can't make two documents
        fill.with_lock do
          next if fill.document_id

          fill.update!(document: EvergreenDocTemplateGenerator.new(fill, template_for(fill, resolver), user_id).generated_document)
          made += 1
        end
      rescue StandardError => e
        errors << "#{fill.dealing_order.investor.investor_name}: #{e.message}"
        Rails.logger.error("[EvergreenDealingDocuments] fill #{fill.id}: #{e.class}: #{e.message}")
      end
      EvergreenAlerts.documents_generated(dealing_date) if made.positive?
      dealing_date.journey_progress!
      [made, errors]
    end

    # ② Approve every generated document of the date and email each investor with the PDF attached
    def approve_and_send(dealing_date, user)
      sent = 0
      awaiting_approval(dealing_date).each do |fill|
        # Approve under the fill's lock and re-check, so two approvers can't send twice
        approved = fill.with_lock do
          next false if fill.document_sent_at

          fill.document.update!(approved: true, approved_by_id: user.id) unless fill.document.approved
          true
        end
        next unless approved

        send_email(fill)
        sent += 1
      end
      dealing_date.journey_progress!(actor: user)
      sent
    end

    # Regenerate one document, only while it is not approved
    def regenerate(fill, user_id)
      return "Approved documents can't be regenerated" if fill.document&.approved
      # X92: only settled orders (units allotted / cancelled) have a document
      return "Documents are generated once the order is settled" unless fill.fund_unit_id
      return "No template for this document" unless (template = template_for(fill))

      old = fill.document
      fill.update!(document: nil)
      old&.destroy
      fill.update!(document: EvergreenDocTemplateGenerator.new(fill, template, user_id).generated_document)
      nil
    end

    # The investor email (the mailer attaches the fill's document when it is approved)
    def send_email(fill)
      EvergreenNotifier.public_send(kind(fill), fill)
      fill.update!(document_sent_at: Time.current)
      fill.dealing_order.journey_progress!
    end
  end
end
