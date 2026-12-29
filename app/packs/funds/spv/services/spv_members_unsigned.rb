# The members of an SPV whose agreement is not fully signed, shown when a capital call is created. A warning only: the
# call goes ahead. Signed means a document on their commitment that every signer has e-signed, or a signed copy filed on
# it (tagged "Signed", e.g. one signed on paper). A fixed number of queries, whatever the size; none for another fund.
# Worked examples H18, E29, E30, E31 — openspec/changes/us-spv-vehicle-and-conversion/business-rules.md
class SpvMembersUnsigned
  # progress: [signed, signers] of the agreement out for signature, nil when none was sent
  Row = Struct.new(:commitment, :progress)

  # commitments: only these members, e.g. those a call goes to
  def self.for(fund, commitments: nil)
    return [] unless fund&.spv?

    commitments ||= fund.capital_commitments
    members = commitments.where.not(signed_documents.arel.exists).includes(:investor_kyc).reorder(:investor_name, :id).to_a
    return [] if members.empty?

    progress = progress_of(members.map(&:id))
    members.map { |commitment| Row.new(commitment:, progress: progress[commitment.id]) }
  end

  # The signed documents of the commitment on the outer row
  def self.signed_documents
    documents = Document.where(owner_type: "CapitalCommitment").where("documents.owner_id = capital_commitments.id")
    documents.where(esign_status: Document::ESIGN_COMPLETED_STATUSES).or(documents.where(owner_tag: "Signed"))
  end

  # { commitment id => [signed, signers] } of the newest document sent for signature
  def self.progress_of(commitment_ids)
    sent = Document.where(owner_type: "CapitalCommitment", owner_id: commitment_ids, sent_for_esign: true)
                   .reorder(:id).pluck(:owner_id, :id).to_h
    return {} if sent.empty?

    statuses = ESignature.where(document_id: sent.values).pluck(:document_id, :status).group_by(&:first)
    sent.transform_values do |document_id|
      signers = statuses.fetch(document_id, []).map(&:last)
      [signers.count { |status| %w[signed completed].include?(status) }, signers.size]
    end
  end
  private_class_method :signed_documents, :progress_of
end
