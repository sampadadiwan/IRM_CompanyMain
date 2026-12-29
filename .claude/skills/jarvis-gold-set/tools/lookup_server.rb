# frozen_string_literal: true

# Jarvis's own lookups, served on this machine to Claude Code (ask.rb starts it): the gold set can be tried without any call to Gemini.
#
#   OUT=dir PORT=38917 [MODEL=sonnet] [AS_OF=2026-12-27] bin/rails runner …/lookup_server.rb
#
# - Every call goes through JarvisToolRunner as the person the question belongs to: the same access, limits on fields and wording as Jarvis.
# - The sittings, questions, answers and lookups are KEPT, as Jarvis keeps them: Settings > Jarvis activity shows them (owner, 27 December 2026).
#   They count towards the person's sessions of the day on this machine. Nothing else is written.
# - AS_OF holds the clock at noon of that day: the right answers were worked out for one day, and "days late" moves with the date.
# - No model is asked: any connection to another host than the app's own file store is refused, and the tools that ask a model are not offered.
require "puma"
require "puma/server"
require "rack"
require "active_support/testing/time_helpers"

abort "development only" unless Rails.env.development?

module LocalOnly
  LOCAL = %w[localhost 127.0.0.1 ::1 0.0.0.0].freeze
  # The firm's own papers are kept in the app's file store: without it "find in documents" says a paper could not be read
  FILES = /\As3[.-][a-z0-9-]+\.amazonaws\.com\z|\.s3[.-][a-z0-9-]+\.amazonaws\.com\z/
  def self.check!(host) = LOCAL.include?(host.to_s) || host.to_s.match?(FILES) || raise(SocketError, "the trial makes no outside call (#{host})")

  module Tcp
    def open(host, ...) = LocalOnly.check!(host) && super
    def new(host, ...) = LocalOnly.check!(host) && super
  end

  module Sock
    def tcp(host, ...) = LocalOnly.check!(host) && super
  end
end
TCPSocket.singleton_class.prepend(LocalOnly::Tcp)
Socket.singleton_class.prepend(LocalOnly::Sock)

class LookupServer
  include ActiveSupport::Testing::TimeHelpers

  # These ask a model, change something, or move the person's screen
  NOT_OFFERED = %w[deep_answer approve_deep_dive cancel_deep_dive start_review write_note build_deck navigate_to highlight current_page].freeze
  # Claude Code cuts a tool's description here: the rest goes into the instruction, so the whole text is on trial
  CUT = 2000
  TRIAL = <<~TEXT

    # This trial
    The person typed the question. Write what you would say to them, as plain text; anything you draw on screen is described in brackets.
    Deep dives, reviews, opening pages and making changes are not available here: answer from the lookups yourself, and never say a deep dive is coming.
    There is nobody to answer a question back: if you would ask one, ask it, and give what you can as well.
  TEXT

  def initialize
    @jobs = Queue.new
    @sessions = {}
    @out = ENV.fetch("OUT")
    @log = File.open(File.join(@out, "lookups.jsonl"), "a").tap { |file| file.sync = true } # rubocop:disable Style/FileOpen -- open for as long as the server runs
  end

  def run
    ActiveRecord::Base.logger = nil
    # Everything is read now, so an edit made while the run goes on changes nothing in it
    Rails.application.eager_load!
    # In development the descriptions are read again on every call: held here as they are now
    entities = McpOntology.entities
    McpOntology.define_singleton_method(:entities) { entities }
    hold_the_clock(ENV.fetch("AS_OF", nil))
    # No job started by a lookup may reach the real queue
    ActiveJob::Base.queue_adapter = :test
    # The per-minute count is in Redis and shared with the person's own Jarvis: left alone here
    JarvisLimits.define_singleton_method(:minute_slot_taken?) { |_session| true }
    puma = Puma::Server.new(method(:http), nil, min_threads: 1, max_threads: 24)
    write_plan
    puma.add_tcp_listener("127.0.0.1", ENV.fetch("PORT").to_i)
    puma.run
    File.write(File.join(@out, "ready"), "ok")
    # One thread does all the work, so a sitting's lookups are numbered in the order they came
    while (job = @jobs.pop) != :stop
      body, reply = job
      reply << begin
        body.call
      rescue StandardError => e
        { error: { code: -32_000, message: "#{e.class}: #{e.message.to_s[0, 300]}" } }
      end
    end
    @sessions.each_value { |sitting| sitting[:session].update_columns(status: "ended", ended_at: Time.current) }
    puma.stop(true)
  end

  private

  # Only when the day is another one
  def hold_the_clock(day)
    travel_to(Time.zone.parse("#{day} 12:00")) if day && Date.iso8601(day) != Time.zone.today
  end

  # What ask.rb needs: each person's instruction and the names of the tools
  def write_plan
    people = User.joins(:entity).where(entities: { name: ENV.fetch("FIRMS", "Demo Capital 1,Banyan Ridge Capital").split(",") })
    @tools = {}
    people.each do |user|
      setup = JarvisTokenService.setup_for(JarvisSession.new(user:, entity: user.entity, live_model: "trial", surface: "inline", created_at: Time.current))
      tools = setup[:tools].map(&:deep_stringify_keys).reject { |tool| NOT_OFFERED.include?(tool["name"]) }
      rest = tools.select { |tool| tool["description"].size > CUT }.map { |tool| "## #{tool['name']}, continued\n…#{tool['description'][CUT..]}" }
      @tools[user.id] = tools.map { |tool| { name: tool["name"], description: tool["description"][0, CUT], inputSchema: tool["parameters"] || { type: "object", properties: {} } } }
      text = [setup[:system_instruction], TRIAL, ("# The rest of the longer tool descriptions\n#{rest.join("\n\n")}" if rest.any?)].compact.join("\n")
      File.write(File.join(@out, "instruction_#{user.id}.md"), text)
      # What Jarvis is told before it begins, for the marker of "backed": last month's copy did not hold a caveat added since
      File.write(File.join(@out, "told.txt"), [setup[:system_instruction], *tools.map { |tool| "## #{tool['name']}\n#{tool['description']}" }].join("\n\n"))
    end
    File.write(File.join(@out, "people.json"), people.to_h { |user| ["#{user.entity.name}|#{user.first_name} #{user.last_name}", user.id] }.to_json)
  end

  def http(env)
    request = Rack::Request.new(env)
    if request.path == "/stop"
      @jobs << :stop
      return [200, {}, ["stopping"]]
    end
    return [405, {}, []] unless request.post?

    message = JSON.parse(request.body.read)
    if request.path == "/turn"
      reply = Queue.new
      @jobs << [-> { keep_turn(message) }, reply]
      return [200, { "content-type" => "application/json" }, [reply.pop.to_json]]
    end
    return [202, {}, []] unless message.key?("id")

    _, sitting, user_id = request.path.split("/")
    reply = Queue.new
    @jobs << [-> { answer(message, sitting, user_id.to_i) }, reply]
    [200, { "content-type" => "application/json" }, [{ jsonrpc: "2.0", id: message["id"] }.merge(reply.pop).to_json]]
  end

  def answer(message, sitting, user_id)
    case message["method"]
    when "initialize"
      { result: { protocolVersion: message.dig("params", "protocolVersion"), capabilities: { tools: {} }, serverInfo: { name: "jarvis", version: "1" } } }
    when "tools/list" then { result: { tools: @tools.fetch(user_id) } }
    when "tools/call" then lookup(message["params"], sitting, user_id)
    else { result: {} }
    end
  end

  def lookup(params, sitting, user_id)
    name = params["name"]
    return text("That lookup is not allowed.") unless @tools.fetch(user_id).any? { |tool| tool[:name] == name }

    kept = sitting_of(sitting, user_id)
    ref = "c#{kept[:calls] += 1}"
    result = JarvisToolRunner.call(session: kept[:session], call_ref: ref, name:, args: params["arguments"] || {}, turn_seq: kept[:turn])
    body = result.for_model.is_a?(String) ? result.for_model : result.for_model.to_json
    @log.puts({ sitting:, turn: kept[:turn], ref:, name:, args: params["arguments"], drew: result.screen_html.present?, answer: body[0, 40_000], size: body.size }.to_json)
    # Gemini gets the call_ref beside each answer: show_table and show_chart need it
    text("call_ref: #{ref}\n#{body}#{"\n(drawn on screen)" if result.screen_html.present?}")
  end

  def sitting_of(sitting, user_id)
    @sessions[sitting] ||= { session: open_session(User.find(user_id)), calls: 0, turn: 1 }
  end

  # The question and the answer, stored as JarvisTurnsController stores the browser's report: with the server's own figure check
  def keep_turn(told)
    kept = sitting_of(told["sitting"], told["user_id"])
    session = kept[:session]
    turn = JarvisTurn.new(jarvis_session: session, entity_id: session.entity_id, user_id: session.user_id, turn_seq: kept[:turn], input_mode: "text",
                          heard_text: told["question"].to_s[0, 2000], spoken_text: told["answer"].to_s[0, 4000], total_ms: told["ms"].to_i.clamp(0, 120_000))
    turn.screen_snapshot = JarvisScreenSnapshot.for_turn(session, turn.turn_seq)
    # A typed answer has tables: without a stop between two cells "20.5 lakh | 42.3 lakh" is read as one amount. Speech has no cells
    said = turn.spoken_text
    turn.spoken_text = said.gsub("|", " ; ")
    verdict = JarvisFigureCheck.call(turn)
    turn.spoken_text = said
    turn.assign_attributes(figure_check: verdict.check, figure_notes: verdict.notes)
    turn.save!
    kept[:turn] += 1
    { turn_id: turn.id, turn: turn.turn_seq, figure_check: turn.figure_check, figure_notes: turn.figure_notes }
  end

  def open_session(user)
    JarvisSession.new(user:, entity: user.entity, expires_at: 1.day.from_now, live_model: "claude-#{ENV.fetch('MODEL', 'sonnet')}", lookup_limit: JarvisLimits::DEFAULTS[:lookups_per_session],
                      minute_limit: 30, status: "open", surface: "inline").tap { |session| session.save!(validate: false) }
  end

  def text(words) = { result: { content: [{ type: "text", text: words }] } }
end

LookupServer.new.run
