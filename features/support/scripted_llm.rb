# frozen_string_literal: true

# A stand-in for the model in Support Assistant features (openspec/changes/add-support-assistant):
# it never calls an AI provider, but runs the scenario's lookups through the REAL tools the provider
# built (MCP bridge, code tools, guides), firing the same before_tool_call hook RubyLLM fires, and then
# answers with the scenario's text. So a scenario exercises the gate, the tools, the read log, the
# progress labels, the answer check and the version line — everything but the model's choices.
#
#   Given the model will look up "list_funds" with {}
#   And the model will look up "read_code" with {"path": "app/…"}
#   And the model will answer:
#     """
#     ## Summary …
#     """
class ScriptedLlm
  # One fake RubyLLM::Chat per question
  class Chat
    attr_reader :instructions, :tools, :results, :history

    def initialize(script)
      @script = script
      @tools = []
      @results = []
      @history = []
      @hooks = []
    end

    def with_instructions(text)
      @instructions = text
      self
    end

    def with_tools(*tools)
      @tools.concat(tools)
      self
    end

    def add_message(role:, content:)
      @history << { role:, content: }
      self
    end

    def before_tool_call(&block)
      @hooks << block
      self
    end

    def before_message(*) = self
    def messages = []

    # Runs the scripted lookups, then answers (or fails, for E7).
    def ask(_question)
      raise @script.error if @script.error
      # Only the question's chat runs the lookups; another chat (the answer judge) has no tools
      return Struct.new(:content).new(@script.answer) if @tools.empty?

      @script.calls.each do |name, args|
        # Arguments known only when the call is made (a fix reference a preview returned, even in this turn)
        args = args.call if args.respond_to?(:call)
        call = Struct.new(:name, :arguments).new(name, args)
        @hooks.each { |hook| hook.call(call) }
        tool = @tools.find { |candidate| candidate.name == name }
        # X16 — as RubyLLM::Chat#execute_tool (2.1): an unknown name is answered with an error, never looked up
        unless tool
          @results << [name, { error: "Model tried to call unavailable tool `#{name}`. Available tools: #{@tools.map(&:name).to_json}." }]
          next
        end

        # As RubyLLM::Chat calls a tool: keyword arguments plus the tool_call
        @results << [name, tool.call(**args.transform_keys(&:to_sym), tool_call: call)]
      end
      Struct.new(:content).new(@script.answer)
    end
  end

  attr_accessor :answer, :error
  attr_reader :calls, :chats

  def initialize
    @calls = []
    @answer = "## Summary\nAnswered."
    @chats = []
  end

  # @return [Chat] a fresh chat that follows this script
  def new_chat
    Chat.new(self).tap { |chat| @chats << chat }
  end

  # The chat the engine asked the question in (other chats — the answer judge, titles — have no tools)
  def question_chat
    @chats.rfind { |chat| chat.tools.any? }
  end

  # @return [Array<Array(String, Object)>] what each tool returned in the last question, in order
  def last_results
    question_chat&.results.to_a
  end
end

Before("@support_assistant") do
  @scripted_llm = ScriptedLlm.new
  allow(LlmService).to receive(:ruby_llm_chat) { @scripted_llm.new_chat }
end
