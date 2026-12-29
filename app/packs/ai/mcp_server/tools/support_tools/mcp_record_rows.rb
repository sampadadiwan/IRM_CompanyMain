# frozen_string_literal: true

# What list_notes, list_tasks and list_fund_events share: rows about one record and everything under it (RecordFamily), found by the words in their
# text (RichTextWords) or by a person's name (PersonNamed), and a sentence instead of an empty list when a record has none.
module McpRecordRows
  # @return [Array(RecordFamily, String)] [family, nil], [nil, nil] when no record is named, or [nil, message]
  def family_for(user, record_type, record_id, include_related)
    # One without the other was ignored, and every row came back as if it were that record's
    return [nil, "record_type and record_id go together: give both or neither."] if record_type.present? != record_id.present?
    return [nil, nil] if record_type.blank?

    record, message = McpRecordLookup.find(user, record_type, record_id)
    record ? [RecordFamily.new(user, record, related: include_related != false), nil] : [nil, message]
  end

  # @param relation [ActiveRecord::Relation] the rows in the user's scope, narrowed by everything but the client's query
  # @param query [Hash] already checked against the ontology
  # @return [Array(ActiveRecord::Relation, String)] [relation, nil] or [nil, message]
  def holding_words(relation, words, query)
    return [relation, nil] if words.blank?

    # The other filters first: the bound is on what is left to read, not on everything the firm has
    search = RichTextWords.new(relation.ransack(ransack_query(query)).result, words)
    problem = search.problem
    problem ? [nil, problem] : [relation.where(id: search.ids), nil]
  end

  # @return [Array(ActiveRecord::Relation, String)] the rows of one person, or [nil, message]
  def of_person(user, relation, name, column)
    return [relation, nil] if name.blank?

    ids, message = PersonNamed.find(user, name, relation, column)
    ids ? [relation.where(column => ids), nil] : [nil, message]
  end

  # An empty list about a record reads as "nothing to do" or "nobody spoke to them": say what was looked at instead
  def with_none_said(response, message)
    message && response.content.one? && response.content.first[:text] == "[]" ? json(rows: [], message:) : response
  end

  # What a list, a count or a total leaves out, said beside it: on the first row of a list, or as `limited_to`. A cut list keeps its notice
  def with_note(response, *notes)
    note = notes.compact.join(" ").presence
    return response unless note

    first, *rest = response.content
    data = JSON.parse(first[:text])
    return response if data.blank? || (data.is_a?(Hash) && data.key?("error"))

    data.is_a?(Array) ? data.first["note"] = note : data["limited_to"] = note
    MCP::Tool::Response.new([{ type: "text", text: data.to_json }, *rest])
  end
end
