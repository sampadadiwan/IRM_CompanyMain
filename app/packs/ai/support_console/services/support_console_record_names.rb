# frozen_string_literal: true

# The people behind the records an answer links to, shown beside each link on the support user's screen
# when personal data is hidden from the AI. Looked up once, when the answer is complete, and stored with
# it; never sent to the AI.
#
# @see openspec/changes/support-console-no-pii/design.md (card ⑧ Answer screen)
class SupportConsoleRecordNames
  # Linkable record pages (AiChatHelper::RECORD_LINK_RESOURCES) that are about a person → [model, name column]
  SOURCES = { "investors" => [Investor, :investor_name], "investor_kycs" => [InvestorKyc, :full_name],
              "capital_commitments" => [CapitalCommitment, :investor_name], "capital_remittances" => [CapitalRemittance, :investor_name],
              "capital_distribution_payments" => [CapitalDistributionPayment, :investor_name] }.freeze
  LINK = %r{/(#{SOURCES.keys.join('|')})/(\d+)\b}

  # @param entity [Entity] the conversation's client; other clients' records get no name (E70)
  # @param text [String] the answer
  # @return [Hash{String => String}] record path → name
  def self.call(entity, text)
    text.scan(LINK).group_by(&:first).each_with_object({}) do |(resource, links), names|
      model, column = SOURCES.fetch(resource)
      # One query per kind of record, not per link.
      model.where(entity_id: entity.id, id: links.map(&:last).uniq).pluck(:id, column).each do |id, name|
        names["/#{resource}/#{id}"] = name if name.present?
      end
    end
  end
end
