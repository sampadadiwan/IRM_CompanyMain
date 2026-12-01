# CapitalCommitment#templates (CommitmentDocuments) for many commitments of one fund, from a few
# queries instead of ~4 per commitment. Bulk paths ask it once per commitment - notice generation
# (CapitalRemittanceDocJob, CapitalDistributionPaymentDocJob, CapitalCommitmentSoaJob) and the evergreen
# dealing date page - so a 500-investor call issued ~2,000 template queries for the same few templates.
#
# Build one per job / page and pass it along; never cached globally, so a template uploaded between two
# runs is always seen. Same answer as commitment.templates(owner_tag, name:, id:), rule for rule:
#  - the fund's templates of the tag (narrowed by name: / id: when given)
#  - a commitment template with the SAME NAME as one of those overrides it (any tag - by name only)
#  - when the commitment overrides any: with name: given, no fund templates; otherwise every fund
#    document of the tag (templates or not, NOT narrowed by id:) whose name it did not override
#  - one document per name, the highest id, in order of first appearance (#dedupe_templates_by_name)
# Rows are read in id order: the original queries have no ORDER BY and come back in id order through
# the per-owner index; pinning it keeps .first identical under any query plan.
#
# Sharing the returned Documents across commitments is safe for doc generation: the generator only
# reads a template, and copies its e-signatures / stamp papers per document (e_signatures_for dups).
class CommitmentTemplateResolver
  def initialize(fund)
    @fund = fund
    @by_query = {}
  end

  # The templates commitment.templates(owner_tag, name:, id:) would return
  def templates(commitment, owner_tag, name: nil, id: nil)
    # A commitment of another fund (never expected) takes the original per-commitment path
    return commitment.templates(owner_tag, name:, id:) if commitment.fund_id != @fund.id

    data = query_data(owner_tag, name, id)
    overrides = data[:overrides][commitment.id] || []
    fund_side = if overrides.empty?
                  data[:fund_templates]
                elsif name
                  []
                else
                  # where.not(name: ...) in SQL also drops NULL names, so this does too
                  overridden = overrides.map(&:name)
                  data[:fund_tagged].call.reject { |d| d.name.nil? || overridden.include?(d.name) }
                end
    # CommitmentDocuments#dedupe_templates_by_name
    (overrides + fund_side).group_by(&:name).values.map { |same| same.max_by(&:id) }
  end

  private

  # Per (tag, name, id), loaded once: the fund's templates, every commitment override of those names
  # (one query for all the fund's commitments), and - only when some commitment overrides - the fund's
  # documents of the tag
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
      # 3) fund.documents.where(owner_tag:) - only read when a commitment overrides, so lazy
      fund_tagged = nil
      { fund_templates:, overrides:, fund_tagged: -> { fund_tagged ||= @fund.documents.where(owner_tag:).order(:id).to_a } }
    end
  end
end
