# Pairs a firm's investors with the CRM's accounts (salesforce-connector card ②, D3): suggestions come from
# the connection's match keys in order (integration-field-mapping ⑥: external id, tax id, email, exact name;
# exact name only when none are set), are unique on both sides and are never saved by themselves; an admin
# confirms them or picks an account by searching. One investor ↔ one account per connection, both ways.
# Worked examples H3, H4, E9, E10, X5; FM H4, H5, E4–E6, E9.
module IntegrationMatcher
  BATCH = 100
  KEY_LABELS = { "external_id" => "external id", "tax_id" => "tax id", "email" => "email", "name" => "name" }.freeze
  FIELD_KEYS = %w[external_id tax_id].freeze # keys that name a field of Account
  Suggestion = Data.define(:investor_id, :investor_name, :account_id, :account_name, :by)

  module_function

  def links(connection) = IntegrationRecordLink.where(integration_connection_id: connection.id, local_type: "Investor", external_type: "Account")

  # "18 suggested (16 by tax id, 2 by name)"
  def summary(suggestions)
    return "Nothing to suggest." if suggestions.empty?

    "#{suggestions.size} suggested (#{suggestions.group_by(&:by).map { |by, s| "#{s.size} by #{by}" }.join(', ')})"
  end

  # The firm's unmatched investors, tried key by key: an investor is suggested by the first key where its value
  # is its own (no other investor has it) and exactly one Account answers (E9; FM E5). An Account is suggested
  # to one investor at most.
  def suggest(connection)
    matched_ids = links(connection).pluck(:local_id)
    taken = links(connection).pluck(:external_id).to_set
    investors = connection.entity.investors.where.not(id: matched_ids).pluck(:id, :investor_name, :primary_email)
                          .to_h { |id, name, email| [id, { name:, email: }] }
    keys = IntegrationFieldMapping.effective(connection, :outbound).match_keys
    keys.each_with_object([]) do |key_spec, out|
      key = key_spec["key"].to_s
      next unless KEY_LABELS.key?(key)

      values = key_values(connection, key, investors.keys - out.map(&:investor_id), investors)
      unique = values.group_by { |_, v| v }.select { |_, pairs| pairs.size == 1 }.transform_values { |pairs| pairs.first.first }
      unique.keys.each_slice(BATCH) do |batch|
        answers = connection.connector.accounts_by(connection, key, key_spec["field"].presence || "Name", batch)
        batch.each do |value|
          accounts = Array(answers[value])
          next unless accounts.size == 1 && taken.exclude?(accounts.first.first)

          investor_id = unique[value]
          account_id, account_name = accounts.first
          out << Suggestion.new(investor_id:, investor_name: investors[investor_id][:name], account_id:, account_name:, by: KEY_LABELS[key])
          taken << account_id
        end
      end
    end
  end

  # { investor_id => normalised value } for one key; investors without a value drop out of this key (FM E4)
  def key_values(connection, key, ids, investors)
    pairs = case key
            when "name" then ids.index_with { |id| investors[id][:name] }
            when "email" then ids.index_with { |id| investors[id][:email] }
            when "external_id" then ids.index_with(&:to_s)
            when "tax_id"
              # FM D7 — the verified KYC's tax id (PAN in India, EIN or SSN/TIN in the US); the latest per investor
              InvestorKyc.where(entity_id: connection.entity_id, investor_id: ids, verified: true).order(:id).pluck(:investor_id, InvestorKyc.tax_identifier_column).to_h
            end
    pairs.filter_map { |id, v| [id, normalise(key, v)] if v.present? && normalise(key, v).present? }.to_h
  end

  def normalise(key, value)
    case key
    when "tax_id" then value.to_s.upcase.gsub(/[^A-Z0-9]/, "")
    when "email" then value.to_s.strip.downcase
    else value.to_s
    end
  end

  # FM D7 — the common written forms of a tax id: as given, letters-and-digits only, and for 9 digits the US
  # EIN (NN-NNNNNNN) and SSN (NNN-NN-NNNN) forms
  def tax_id_forms(value)
    plain = value.to_s.upcase.gsub(/[^A-Z0-9]/, "")
    forms = [value.to_s.strip, plain]
    forms += ["#{plain[0, 2]}-#{plain[2..]}", "#{plain[0, 3]}-#{plain[3, 2]}-#{plain[5..]}"] if plain.match?(/\A\d{9}\z/)
    forms.uniq.compact_blank
  end

  # @param pairs [[investor_id, account_id]] (≤ 100)
  # @return [count, [messages]] — existing matches are loaded in two queries and new ones inserted in one
  def confirm!(connection, pairs)
    investors = connection.entity.investors.where(id: pairs.map(&:first)).pluck(:id, :investor_name).to_h
    by_account = links(connection).where(external_id: pairs.map(&:last)).pluck(:external_id, :local_id).to_h
    matched = links(connection).where(local_id: investors.keys).pluck(:local_id).to_set
    messages = []
    rows = []
    pairs.each do |investor_id, account_id|
      next unless investors.key?(investor_id.to_i)
      next if matched.include?(investor_id.to_i) # already matched (unmatch first to change it)

      if (other = by_account[account_id])
        messages << "That #{connection.provider_label} #{connection.connector.account_word} is already matched to #{investors[other] || 'another investor'}." unless other == investor_id.to_i
        next
      end
      rows << link_row(connection, investor_id.to_i, account_id)
      by_account[account_id] = investor_id.to_i
      matched << investor_id.to_i
    end
    IntegrationRecordLink.insert_all(rows) if rows.any?
    [rows.size, messages]
  end

  def link_row(connection, investor_id, account_id)
    now = Time.current
    { entity_id: connection.entity_id, integration_connection_id: connection.id, local_type: "Investor", local_id: investor_id,
      external_type: "Account", external_id: account_id.to_s.first(64), origin: "external", last_synced_at: now, created_at: now, updated_at: now }
  end

  # H4, X5 — nil when linked, else the reason in words
  def link!(connection, investor, account_id)
    other = IntegrationRecordLink.find_for_external(connection, "Account", account_id)
    return nil if other && other.local_type == "Investor" && other.local_id == investor.id
    return "That #{connection.provider_label} #{connection.connector.account_word} is already matched to #{other.local&.investor_name || 'another investor'}." if other

    existing = IntegrationRecordLink.find_for_local(connection, investor, "Account")
    existing&.destroy!
    IntegrationRecordLink.link!(connection, investor, external_type: "Account", external_id: account_id.to_s.first(64), origin: "external")
    nil
  rescue IntegrationRecordLink::Conflict
    "That #{connection.provider_label} #{connection.connector.account_word} is already matched to another investor."
  end

  # E10 — no further figures for this investor
  def unmatch!(connection, investor_id)
    links(connection).where(local_id: investor_id).destroy_all
  end
end
