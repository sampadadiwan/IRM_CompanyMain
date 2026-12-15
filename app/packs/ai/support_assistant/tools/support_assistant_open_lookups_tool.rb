# frozen_string_literal: true

# Chat tool: opens topics of lookups for the rest of the question (SupportAssistantLookups). It reads no data.
# The topics it lists are only those this user has lookups in.
class SupportAssistantOpenLookupsTool < RubyLLM::Tool
  TOOL_NAME = "open_lookups"

  parameter :topics,
            type: :string,
            description: "One or more topic names, separated by spaces, e.g. \"calls investors\"",
            required: true

  # @param lookups [SupportAssistantLookups] this question's
  def initialize(lookups:)
    super()
    @lookups = lookups
  end

  def name = TOOL_NAME

  def description
    <<~TEXT.strip
      Open the lookups for a topic. Only open lookups are in your tool list; the rest of the firm's data is
      behind these topics. Call this once, with every topic the question needs, before you say that something
      cannot be looked up. Do not open a topic the question does not need.
      Topics:
      #{@lookups.topic_lines.map { |line| "- #{line}" }.join("\n")}
    TEXT
  end

  # @param topics [String]
  # @return [String] the lookups now open, or the topics there are
  def execute(topics:)
    asked = topics.to_s.downcase.scan(/[a-z]+/).uniq
    known = asked & @lookups.topic_keys
    unknown = asked - known
    # Named with the topics there are, so the model can ask again; the ones it got right are opened all the same
    missing = "No topic called #{unknown.join(', ')}. Topics: #{@lookups.topic_keys.join(', ')}." if unknown.any? || known.empty?
    opened = "Open now: #{@lookups.open_topics(known).join(', ')}. Call the one you need." if known.any?
    [opened, missing].compact.join(" ")
  end
end
