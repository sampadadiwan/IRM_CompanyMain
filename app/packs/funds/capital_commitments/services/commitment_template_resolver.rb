# CapitalCommitment#templates (CommitmentDocuments) for many commitments of one fund, from a few
# queries instead of ~2 per commitment. Bulk paths ask it once per commitment - notice generation
# (CapitalRemittanceDocJob, CapitalDistributionPaymentDocJob, CapitalCommitmentSoaJob, the fund-wide
# CapitalCommitmentDocJob) and the evergreen dealing date page - so a 500-investor call issued ~2,000
# template queries for the same few templates.
#
# Build one per job / page and pass it along; never cached globally, so a template uploaded between two
# runs is always seen. Same answer as commitment.templates(owner_tag, name:, id:), rule for rule
# (docs/commitment_template_overrides.md):
#  - the fund's templates of the tag (narrowed by name: / id: when given)
#  - a commitment template with the SAME NAME as one of those overrides it (any tag - by name only)
#  - the fund templates it did not override stay, from the SAME narrowed set (CO-H2)
#  - one document per name, the highest id, in order of first appearance (#dedupe_templates_by_name)
# Rows are read in id order: the original queries have no ORDER BY and come back in id order through
# the per-owner index; pinning it keeps .first identical under any query plan.
#
# Sharing the returned Documents across commitments is safe for doc generation: the generator only
# reads a template, and copies its e-signatures / stamp papers per document (e_signatures_for dups).
class CommitmentTemplateResolver
  # The fund's own templates of the tag, one per name (the newest upload), in upload order - what a
  # fund-wide "pick a template" list offers (the allocate screen, AllocationRun#statement_template_id).
  # Never a commitment's override: a fund-wide run given one commitment's override id would render that
  # commitment's custom template for every other investor.
  def self.fund_templates(fund, owner_tag)
    fund.documents.templates.where(owner_tag:).order(:id).to_a
        .group_by(&:name).values.map { |same| same.max_by(&:id) }
  end

  def initialize(fund)
    @fund = fund
    @by_query = {}
  end

  # The templates commitment.templates(owner_tag, name:, id:) would return
  def templates(commitment, owner_tag, name: nil, id: nil)
    # A commitment of another fund (never expected) takes the original per-commitment path
    return commitment.templates(owner_tag, name:, id:) if commitment.fund_id != @fund.id

    data = query_data(owner_tag, name, id)
    # This commitment's overrides of the narrowed fund templates (same name)
    overrides = data[:overrides][commitment.id] || []
    overridden = overrides.map(&:name)
    # Override wins: the narrowed fund templates minus the names this commitment replaced
    fund_side = data[:fund_templates].reject { |d| overridden.include?(d.name) }
    # CommitmentDocuments#dedupe_templates_by_name
    (overrides + fund_side).group_by(&:name).values.map { |same| same.max_by(&:id) }
  end

  private

  # Per (tag, name, id), loaded once: the fund's templates, and every commitment override of those names
  # (one query for all the fund's commitments)
  def query_data(owner_tag, name, id)
    @by_query[[owner_tag, name, id]] ||= begin
      # 1) fund.documents.templates.where(owner_tag:)[.where(name:)][.where(id:)]
      fund_templates = @fund.documents.templates.where(owner_tag:)
      fund_templates = fund_templates.where(name:) if name
      fund_templates = fund_templates.where(id:) if id
      fund_templates = fund_templates.order(:id).to_a
      names = fund_templates.map(&:name)
      # 2) documents.templates.where(name: fund_template_names), for all of the fund's commitments at once
      overrides = if names.empty?
                    {}
                  else
                    Document.templates.where(owner_type: "CapitalCommitment", owner_id: @fund.capital_commitments.select(:id), name: names)
                            .order(:id).to_a.group_by(&:owner_id)
                  end
      { fund_templates:, overrides: }
    end
  end
end
