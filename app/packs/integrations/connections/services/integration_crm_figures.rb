# Figures out, for any CRM connector (crm-connectors-hubspot-dynamics ③; the same rules as SalesforceProvider#
# deliver_event, which Salesforce keeps): the commitments an event touches, only those whose figures changed since
# they were last accepted by this object (links are per object, FM D9), sent in batches by the connector's block,
# and the accepted rows remembered in one statement per batch. Counts go to Activity; any failed row makes the
# delivery Failed with its reason, keeping the counts. Worked examples HS H3–H5, E2, E3; DY H9, H10, E9.
module IntegrationCrmFigures
  module_function

  # @yield [batch, mapping] sends one batch; returns [accepted rows, failure messages]
  # @return [Hash] {written:, skipped:, failed:, detail:}
  def deliver(connection, payload, batch_size:, &)
    mapping = IntegrationFieldMapping.effective(connection, :outbound)
    rows, not_matched = IntegrationCrmRows.for(connection, commitments_for(connection, payload), mapping)
    links = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "CapitalCommitment", external_type: mapping.object,
                                        local_id: rows.map(&:commitment_id)).index_by(&:local_id)
    # salesforce-two-way-sync H4 — Resend all figures ignores what was sent before
    changed = payload["force"] ? rows : rows.select { |row| links[row.commitment_id].nil? || links[row.commitment_id].changed?(row.fingerprint) }
    failures = send_rows(connection, changed, mapping, batch_size:, &)
    counts = { written: changed.size - failures.size, skipped: rows.size - changed.size, failed: failures.size,
               detail: ("#{not_matched} not matched" if not_matched.positive?) }
    raise IntegrationProvider::Rejected.new(failures.first, plain: "#{failures.size} of #{changed.size} failed: #{failures.first}", counts:) if failures.any?

    counts
  end

  # Rows sent in batches by the connector's block, the accepted ones remembered per batch (deliveries and the read
  # back's corrections, crm-two-way-read-back). @yield [batch, mapping] → [accepted rows, failure messages]
  # @return [Array<String>] the failure messages
  def send_rows(connection, rows, mapping, batch_size:)
    rows.each_slice(batch_size).flat_map do |batch|
      accepted, failed = yield(batch, mapping)
      remember(connection, accepted, mapping.object)
      failed
    end
  end

  def commitments_for(connection, payload)
    firm = CapitalCommitment.where(entity_id: connection.entity_id)
    case payload["event"]
    when "capital_remittance.paid"
      firm.where(id: CapitalRemittance.where(id: payload.dig("trigger", "id"), entity_id: connection.entity_id).select(:capital_commitment_id))
    when "figures.all" then firm
    else firm.where(fund_id: payload.dig("fund", "id"))
    end
  end

  # The fingerprint of what was sent, so unchanged figures aren't sent again
  def remember(connection, rows, object)
    return if rows.empty?

    now = Time.current
    attrs = rows.map do |row|
      { entity_id: connection.entity_id, integration_connection_id: connection.id, local_type: "CapitalCommitment", local_id: row.commitment_id,
        external_type: object, external_id: row.external_id, origin: "caphive", fingerprint: row.fingerprint,
        last_synced_at: now, created_at: now, updated_at: now }
    end
    unique = IntegrationRecordLink.connection.adapter_name.match?(/mysql/i) ? {} : { unique_by: :idx_integration_links_on_local }
    IntegrationRecordLink.upsert_all(attrs, update_only: %i[fingerprint last_synced_at], **unique)
  end
end
