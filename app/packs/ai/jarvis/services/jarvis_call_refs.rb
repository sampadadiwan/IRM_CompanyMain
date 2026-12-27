# frozen_string_literal: true

# Makes every read of a deep run citable (add-jarvis-slow-brain D41, ⑥): a lookup's result reaches the model as
# "[c3] list_capital_remittances → ..." so the answer can cite c3, and the read log (SupportAssistantRead) carries "c3" too.
# The result itself is kept in Redis for an hour (jarvis:deep:<run>:<cN>, 64 KB at most, trimmed with a note) so the checks of phase 5
# can read it; it never goes to the database (large-table and retention rules). The job deletes the keys when it ends.
#
# Tools whose results are app-written text (skills, guides, escalation, opening topics, past messages) are not citable: they are
# not wrapped and take no reference.
class JarvisCallRefs
  MAX_REFS = 99
  MAX_RESULT_BYTES = 65_536
  TTL = 1.hour
  UNCITED = %w[load_skill open_lookups search_user_guides search_past_messages escalate_to_human].freeze

  attr_reader :run

  # @param run [JarvisDeepRun]
  def initialize(run)
    @run = run
    @count = 0
    @current = nil
  end

  # @return [String, nil] the reference of the call in progress (the read log asks for it while the tool records itself)
  attr_reader :current

  # @return [Array<String>] the references handed out so far, c1 first
  def refs = (1..@count).map { |n| "c#{n}" }

  # @param tool [RubyLLM::Tool]
  # @return [RubyLLM::Tool] the same tool; its execute now hands out a reference first and prefixes the result
  def wrap(tool)
    return without_addresses(tool) if UNCITED.include?(tool.name.to_s)

    registry = self
    tool.singleton_class.prepend(Module.new do
      define_method(:execute) do |**args|
        ref = registry.next_ref!
        registry.cite(ref, name.to_s, super(**args))
      end
    end)
    tool
  end

  # A past answer of the Support Assistant (search_past_messages) may hold addresses it was allowed to write: no reference, but cleaned as well
  def without_addresses(tool)
    tool.singleton_class.prepend(Module.new do
      define_method(:execute) { |**args| JarvisPrivateText.without_addresses(super(**args)) }
    end)
    tool
  end

  # @return [String, nil] "c4"; nil past MAX_REFS (the result then goes back uncited)
  def next_ref!
    return @current = nil if @count >= MAX_REFS

    @count += 1
    @current = "c#{@count}"
  end

  # One read Rails made itself (the context pack, a checklist step): a reference first, the tool run while it is the current one so the
  # read log carries it, the result kept like any other. A result that is an error still took its reference: the read was logged.
  Entry = Struct.new(:ref, :tool, :label, :text, keyword_init: true) do
    def failed? = text.to_s.start_with?('{"error"')
  end

  # @param tool_name [String]
  # @param label [String, nil] the plain-words name of the step (the progress card)
  # @yield runs the read and returns its result (a tool's text, or a hash)
  # @return [Entry]
  def record(tool_name, label: nil)
    ref = next_ref!
    result = yield
    # As in the conversation (JarvisToolRunner#call): no email address reaches the model, nor the copy kept for the checks
    text = JarvisPrivateText.without_addresses(result.is_a?(String) ? result : result.to_json)
    store(ref, text) if ref
    Entry.new(ref: ref, tool: tool_name.to_s, label: label, text: text)
  ensure
    @current = nil
  end

  # @param tool [McpToolBridge::Tool]
  # @return [Entry]
  def read(tool, label: nil, **args) = record(tool.name, label: label) { tool.execute(**args) }

  # @return [String] what the model is given
  def cite(ref, tool_name, result)
    text = JarvisPrivateText.without_addresses(result.is_a?(String) ? result : result.to_json)
    return text unless ref

    store(ref, text)
    "[#{ref}] #{tool_name} → #{text}"
  ensure
    @current = nil
  end

  # @param ref [String]
  # @return [String, nil] the stored result text; nil when it expired or Redis is down
  def self.result(run, ref)
    JarvisLimits.redis.get(key(run, ref))
  rescue Redis::BaseError
    nil
  end

  def self.key(run, ref) = "jarvis:deep:#{run.id}:#{ref}"

  # Deletes this run's results (the job's ensure block)
  def self.clear(run)
    redis = JarvisLimits.redis
    keys = redis.lrange(refs_key(run), 0, -1).map { |ref| key(run, ref) } + [refs_key(run)]
    redis.del(*keys)
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisCallRefs] could not clear run=#{run.id}: #{e.class}")
  end

  def self.refs_key(run) = "jarvis:deep:#{run.id}:refs"

  private

  def store(ref, text)
    body = text.bytesize > MAX_RESULT_BYTES ? "#{text.byteslice(0, MAX_RESULT_BYTES).scrub}…[cut]" : text
    redis = JarvisLimits.redis
    redis.multi do |tx|
      tx.set(self.class.key(run, ref), body, ex: TTL.to_i)
      tx.rpush(self.class.refs_key(run), ref)
      tx.expire(self.class.refs_key(run), TTL.to_i)
    end
  rescue Redis::BaseError => e
    Rails.logger.warn("[JarvisCallRefs] could not keep #{ref} for run=#{run.id}: #{e.class}")
  end
end
