# frozen_string_literal: true

# Which of the user's lookups the model sees, in one Support Assistant question.
#
# Every lookup the user may call is registered with the chat, as before, so any of them runs when called by
# name. Only the open ones have their definitions sent: all of them together are about 200 KB on every request
# of a question, most of it about records the question is not about.
#
#   Opened before the model is asked   the page the user asked from; lookups used earlier in the conversation
#   Opened while it works              a guide it loads; topics it names in open_lookups; a lookup it calls by name
#
# Nothing here decides access. It is given the lookups McpToolRegistry.for returned for this user and only picks
# among them, so it can neither offer nor name one they do not have.
#
# @see config/lookup_topics.yml beside this pack's services (the topics, as data)
class SupportAssistantLookups
  CONFIG_PATH = Rails.root.join("app/packs/ai/support_assistant/config/lookup_topics.yml")
  # Where most questions start, and the source of the fund ids other lookups take
  ALWAYS_OPEN = %w[list_funds].freeze
  # The topic for a lookup nobody has put in lookup_topics.yml
  OTHER = "other"
  OTHER_ABOUT = "everything not listed above"
  # How many questions back a lookup stays open: a follow-up is usually about the same records
  PAST_QUESTIONS = 2
  # Newest reads looked at to find them (a question makes about 50 at most)
  PAST_READS = 120

  class << self
    # @return [Hash{String => Hash}] the topics file
    def config
      return load_config if Rails.env.development?

      @config ||= load_config
    end

    # A misspelt lookup would quietly sit in "other", so it stops development and the tests. Production only
    # logs it: the lookup still works from there, and a chat that cannot start would be worse.
    def load_config
      topics = YAML.safe_load_file(CONFIG_PATH)
      known = McpToolRegistry.all.map(&:tool_name)
      unknown = topics.flat_map { |_, spec| Array(spec["lookups"]) }.uniq - known
      if unknown.any?
        message = "lookup_topics.yml names lookups that do not exist: #{unknown.join(', ')}"
        raise message if Rails.env.local?

        Rails.logger.error("[SupportAssistantLookups] #{message}")
      end
      topics
    end
  end

  # @param names [Array<String>] the lookups this user may call (McpToolRegistry.for)
  def initialize(names)
    @names = names
    @open = Set.new(names & ALWAYS_OPEN)
    @topics = topics_for(names)
  end

  # Is this tool's definition sent to the model? Tools that are not lookups (guides, escalation…) always are.
  def visible?(tool_name)
    @names.exclude?(tool_name) || @open.include?(tool_name)
  end

  # @return [Array<String>] topic → what it is about, only the topics this user has lookups in
  def topic_lines
    @topics.map { |key, topic| "#{key} — #{topic[:about]}" }
  end

  def topic_keys = @topics.keys

  # @param keys [Array<String>] topic names
  # @return [Array<String>] every lookup in them
  def open_topics(keys)
    open_lookups(@topics.slice(*keys).values.flat_map { |topic| topic[:lookups] })
  end

  # The page the question was asked from: its record's topic, else the topic its address belongs to
  # @param page_ref [SupportAssistantPageRef, nil]
  def open_for_page(page_ref)
    return unless page_ref

    by_type = keys_where("record_types", [page_ref.type]) if page_ref.record?
    # The last word that has a topic is the most exact one: /funds/12/account_entries is about account entries
    by_path = page_ref.path.to_s.split("/").reverse.lazy.map { |word| keys_where("paths", [word]) }
    open_topics(by_type.presence || by_path.find(&:any?) || [])
  end

  # The lookups used in the last few questions of this conversation
  # @param session [AgentChatSession, nil]
  def open_for_conversation(session)
    return unless session&.id

    reads = SupportAssistantRead.where(agent_chat_session_id: session.id).order(id: :desc).limit(PAST_READS).pluck(:request_id, :tool)
    recent = reads.map(&:first).uniq.first(PAST_QUESTIONS)
    open_lookups(reads.filter_map { |request_id, tool| tool if recent.include?(request_id) })
  end

  # A guide opens the topics that list it and every lookup its text names, so its steps can be followed at once
  # @param name [String] the guide's name
  # @param text [String] its Markdown
  def open_for_guide(name, text)
    open_topics(keys_where("guides", [name]))
    open_lookups(text.scan(/`([a-z_]+)`/).flatten)
  end

  # The model called a lookup whose definition it was not sent: the call runs (the lookup is registered), and
  # its topic opens, so a wrong argument can be corrected from the definition on the next request
  def open_for_call(tool_name)
    return if visible?(tool_name)

    home = @topics.keys.find { |key| @topics[key][:lookups].include?(tool_name) }
    open_topics([home].compact)
  end

  # From here on the chat sends the model only what is visible (VisibleTools)
  # @param chat [RubyLLM::Chat]
  def attach_to(chat)
    chat.extend(VisibleTools)
    chat.support_assistant_lookups = self
  end

  private

  # Opens those of the names this user has
  # @return [Array<String>] them
  def open_lookups(names)
    (@names & names).each { |name| @open << name }
  end

  # This user's topics: each with only the lookups they have, the empty ones left out
  def topics_for(names)
    topics = self.class.config.transform_values { |spec| { about: spec["about"], lookups: names & Array(spec["lookups"]) } }
    rest = names - topics.values.flat_map { |topic| topic[:lookups] } - ALWAYS_OPEN
    topics[OTHER] = { about: OTHER_ABOUT, lookups: rest }
    topics.reject { |_, topic| topic[:lookups].empty? }
  end

  # Topics whose list under `attribute` in the file has any of the values
  def keys_where(attribute, values)
    self.class.config.select { |_, spec| Array(spec[attribute]).intersect?(values) }.keys
  end

  # Added to the question's chat: sends the model only the visible tools' definitions.
  #
  # RubyLLM builds the tool list for every request (Chat::ToolSearch#request_tools), so what opens during a
  # question is there on the next request. It finds a called tool in #tools, which still holds all of them. Its
  # own way to hold definitions back, with_tools(defer: true), needs the provider's tool search, which only
  # Anthropic and OpenAI's Responses API have; every other provider would be sent them all. If a RubyLLM
  # upgrade renames request_tools, this stops filtering and every lookup is sent again: dearer, never wrong.
  module VisibleTools
    attr_writer :support_assistant_lookups

    private

    def request_tools
      super.select { |name, _tool| @support_assistant_lookups.visible?(name.to_s) }
    end
  end
end
