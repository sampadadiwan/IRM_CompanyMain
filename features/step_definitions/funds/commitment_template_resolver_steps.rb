# Steps for features/funds/commitments/commitment_template_resolver.feature and capital_call_entity_touch.feature.

# Template rows are inserted directly (no callbacks / file upload): these scenarios are about which rows
# CommitmentTemplateResolver picks, not about uploading templates
def resolver_check_document(attrs)
  now = Time.current
  row = { entity_id: @fund.entity_id, folder_id: @fund.document_folder_id || Folder.where(entity_id: @fund.entity_id).pick(:id),
          user_id: @user.id, created_at: now, updated_at: now }.merge(attrs)
  # Any other NOT NULL column without a default gets a type-appropriate filler
  Document.columns.each do |col|
    next if col.null || !col.default.nil? || row.key?(col.name.to_sym) || col.name == "id"

    row[col.name.to_sym] = case col.type
                           when :boolean then false
                           when :integer, :decimal, :float then 0
                           when :datetime, :date then now
                           else ""
                           end
  end
  Document.insert_all!([row])
  Document.where(owner_type: attrs[:owner_type], owner_id: attrs[:owner_id]).order(:id).last
end

Given('the fund and its commitments have template documents for the resolver check') do
  c1, c2, c3, c4 = @fund.capital_commitments.order(:id).first(4)
  fund = { owner_type: "Fund", owner_id: @fund.id }
  commitment = ->(c) { { owner_type: "CapitalCommitment", owner_id: c.id } }
  # Fund side: two call templates, a tagged non-template, a tagged NULL-named document, statement templates
  resolver_check_document(fund.merge(name: "Notice A", owner_tag: "Call Template", template: true))
  resolver_check_document(fund.merge(name: "Notice B", owner_tag: "Call Template", template: true))
  resolver_check_document(fund.merge(name: "Notice C", owner_tag: "Call Template", template: false))
  resolver_check_document(fund.merge(name: nil, owner_tag: "Call Template", template: false))
  resolver_check_document(fund.merge(name: "Statement", owner_tag: "SOA Template", template: true))
  resolver_check_document(fund.merge(name: "Stmt Two", owner_tag: "Investor Statement Template", template: true))
  # Commitment side: an override by name (any tag), duplicates, a non-fund name, a statement override
  @overriding_template = resolver_check_document(commitment.call(c1).merge(name: "Notice A", owner_tag: nil, template: true))
  resolver_check_document(commitment.call(c2).merge(name: "Statement", owner_tag: "SOA Template", template: true))
  resolver_check_document(commitment.call(c3).merge(name: "Notice B", owner_tag: "Call Template", template: true))
  resolver_check_document(commitment.call(c3).merge(name: "Notice B", owner_tag: "Call Template", template: true))
  resolver_check_document(commitment.call(c4).merge(name: "Notice X", owner_tag: "Call Template", template: true))
end

# "A, B" is a list of tags; one tag stays a string, as callers pass it
def resolver_check_tag(tags)
  tags.include?(",") ? tags.split(",").map(&:strip) : tags
end

def expect_resolver_matches(owner_tag, **)
  resolver = CommitmentTemplateResolver.new(@fund)
  @fund.capital_commitments.order(:id).each do |c|
    expected = c.templates(owner_tag, **).map(&:id)
    expect(resolver.templates(c, owner_tag, **).map(&:id)).to eq(expected), "commitment #{c.id}: expected #{expected}"
  end
end

Then('the template resolver returns the same templates as each commitment for {string}') do |tags|
  expect_resolver_matches(resolver_check_tag(tags))
end

Then('the template resolver returns the same templates as each commitment for {string} with name {string}') do |tags, name|
  expect_resolver_matches(resolver_check_tag(tags), name:)
end

Then('the template resolver returns the same templates as each commitment for {string} with the id of fund template {string}') do |tags, name|
  id = Document.find_by!(owner_type: "Fund", owner_id: @fund.id, name:).id
  expect_resolver_matches(resolver_check_tag(tags), id:)
end

# Guards the check itself: the override path really ran (not only the plain fund-templates path)
Then('the template resolver gives commitment {int} its own {string} template') do |position, name|
  commitment = @fund.capital_commitments.order(:id).to_a[position - 1]
  picked = CommitmentTemplateResolver.new(@fund).templates(commitment, "Call Template").find { |d| d.name == name }
  expect(picked.id).to eq(@overriding_template.id)
end

# "Notice A (own), Notice B (fund)": what #templates gives commitment N, each labelled by whose template it is.
# The resolver must give the same (checked too), so this pins the rule itself, not just parity
def expect_resolved_labels(position, owner_tag, expected, **)
  commitment = @fund.capital_commitments.order(:id).to_a[position - 1]
  label = ->(d) { "#{d.name} (#{d.owner_type == 'CapitalCommitment' ? 'own' : 'fund'})" }
  expect(commitment.templates(owner_tag, **).map(&label)).to eq(expected.split(",").map(&:strip))
  expect(CommitmentTemplateResolver.new(@fund).templates(commitment, owner_tag, **).map(&label)).to eq(expected.split(",").map(&:strip))
end

Then('commitment {int} resolves {string} to {string}') do |position, owner_tag, expected|
  expect_resolved_labels(position, owner_tag, expected)
end

Then('commitment {int} resolves {string} with the id of fund template {string} to {string}') do |position, owner_tag, name, expected|
  id = Document.find_by!(owner_type: "Fund", owner_id: @fund.id, name:).id
  expect_resolved_labels(position, owner_tag, expected, id:)
end

# ── capital_call_entity_touch.feature ──────────────────────────────────────────────────────────────

Given('the fund manager and investor entities were last updated a day ago') do
  @investor_entity_ids = @fund.capital_commitments.filter_map { |c| c.investor.investor_entity_id }.uniq
  Entity.where(id: [@fund.entity_id, *@investor_entity_ids]).update_all(updated_at: 1.day.ago)
end

When('a capital call {string} is created while counting touches of the fund manager entity') do |arg|
  @manager_entity_touches = 0
  # A touch is an UPDATE of updated_at alone
  counter = lambda do |*, payload|
    sql = payload[:sql].to_s
    next unless sql.match?(/\AUPDATE "entities" SET "updated_at" = \? WHERE "entities"."id" = \?/)

    @manager_entity_touches += 1 if Array(payload[:type_casted_binds]).last == @fund.entity_id
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
    step %(there is a capital call "#{arg}")
  end
end

Then('the fund manager entity should have been touched at most {int} times for {int} remittances') do |max, count|
  expect(@capital_call.reload.capital_remittances.count).to eq(count)
  expect(@manager_entity_touches).to be <= max
  expect(Entity.find(@fund.entity_id).updated_at).to be > 1.hour.ago
end

Then('every investor entity of the call should have been touched') do
  expect(@investor_entity_ids).not_to be_empty
  Entity.where(id: @investor_entity_ids).find_each { |e| expect(e.updated_at).to be > 1.hour.ago }
end
