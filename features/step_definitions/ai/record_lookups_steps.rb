# frozen_string_literal: true

# Steps for features/ai/mcp_server/record_lookups.feature. The firms, investors and deals are made by the helpers of
# features/step_definitions/api/mcp_domain_tools_steps.rb.
module RecordLookupsSteps
  def record_lookup_owner(type, name)
    return cov_fund_one if type == "Fund"

    name == "Ravi Menon" && type == "Investor" ? cov_ravi : cov_record(type, name)
  end

  # Written straight to the table: only the row is read, never a file
  def record_lookup_document(name, type, owner, signed)
    entity = owner&.entity || @entity
    folder = Folder.find_by(entity:) || Folder.create!(entity:, name: "/", folder_type: :system)
    now = Time.current
    Document.insert!({ name:, owner_type: type, owner_id: owner&.id || 1, entity_id: entity.id, folder_id: folder.id, user_id: @user.id, send_email: false,
                       owner_tag: ("Signed" if signed), created_at: now, updated_at: now })
  end
end
World(RecordLookupsSteps)

Given("these are written on records:") do |table|
  table.hashes.each do |row|
    owner = record_lookup_owner(row["on"], row["name"])
    if row["kind"] == "note"
      Note.create!(entity: @entity, user: @user, owner:, details: row["text"], on: Date.current)
    else
      Task.create!(entity: @entity, for_entity: @entity, owner:, details: row["text"], due_date: Date.current + 5, user: @user, assigned_to: @user)
    end
  end
end

Given("these documents are filed:") do |table|
  table.hashes.each do |row|
    owner = record_lookup_owner(row["on"], row["record"]) unless row["on"] == "SupportAgent"
    record_lookup_document(row["name"], row["on"], owner, row["signed"] == "yes")
  end
end

When("the MCP client looks up {string} on the {word} {string} with {string}") do |tool, type, name, json|
  mcp_call_tool(tool, { "record_type" => type, "record_id" => record_lookup_owner(type, name).id }.merge(JSON.parse(json)))
end

Then("an investor is refused {string}") do |names|
  user = FactoryBot.build(:user, entity: cov_ravi.investor_entity, curr_role: "investor")
  names.split(", ").each do |name|
    tool = McpToolRegistry.find(name)
    expect(tool.accessible_by?(user)).to be(false)
    reply = tool.call(server_context: { user:, entity: user.entity }, record_type: "Investor", record_id: cov_ravi.id)
    expect(reply.content.first[:text]).to include("for the firm's own team")
  end
end

# Written past the model, as an old run left it
Given("the note {string} is on the engine's copy {string} {int}") do |text, type, id|
  note = Note.where(entity: @entity).find { |found| found.details.to_plain_text == text }
  # owner_type is read-only on a loaded note, so the row is changed in the table
  Note.where(id: note.id).update_all(owner_type: type, owner_id: id)
end

Given("{string} has filed {int} public documents") do |first_name, count|
  count.times { |n| record_lookup_document("Paper #{n + 1}", "Investor", cov_ravi, false) }
  Document.where(entity: @entity, owner: cov_ravi).update_all(user_id: cov_user(first_name).id, public_visibility: true)
end
