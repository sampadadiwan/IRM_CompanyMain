# frozen_string_literal: true

# Asks the REAL Jarvis model questions as a user of a demo firm and compares each answer with figures worked out here,
# straight from the models, not through Jarvis's lookups. Same instruction, tools and tool runner as the browser; only the
# socket is Ruby and the questions are typed. Development only, demo firms only (the dev database holds real firms' data).
#
#   rvm 4.0.6 do bin/rails runner script/jarvis_check_answers.rb [USER_ID] [ONLY=late,holdings]
require "websocket/driver"
require "openssl"

abort "development only" unless Rails.env.development?

class LiveText
  HOST = "generativelanguage.googleapis.com"
  PATH = "/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
  attr_reader :url

  def initialize(session, key)
    @session = session
    setup = JarvisTokenService.setup_for(session)
    @url = "wss://#{HOST}#{PATH}?key=#{key}"
    tcp = TCPSocket.new(HOST, 443)
    @io = OpenSSL::SSL::SSLSocket.new(tcp, OpenSSL::SSL::SSLContext.new.tap { _1.set_params })
    @io.hostname = HOST
    @io.sync_close = true
    @io.connect
    @queue = []
    @driver = WebSocket::Driver.client(self)
    @driver.on(:message) { |e| @queue << JSON.parse(e.data.is_a?(Array) ? e.data.pack("C*").force_encoding("UTF-8") : e.data) }
    @driver.on(:close) { |e| @queue << { "closed" => "#{e.code} #{e.reason}" } }
    @driver.start
    model = session.live_model.start_with?("models/") ? session.live_model : "models/#{session.live_model}"
    send_json(setup: { model:, generationConfig: { responseModalities: ["AUDIO"] }, systemInstruction: { parts: [{ text: setup[:system_instruction] }] },
                       tools: [{ functionDeclarations: setup[:tools] }], realtimeInputConfig: { automaticActivityDetection: { disabled: true } },
                       outputAudioTranscription: {} })
    wait_for { _1["setupComplete"] }
  end

  def write(data) = @io.write(data)

  def ask(question, turn)
    send_json(realtimeInput: { activityStart: {} })
    send_json(realtimeInput: { text: question })
    send_json(realtimeInput: { activityEnd: {} })
    spoken = +""
    tables = []
    calls = []
    deadline = Time.current + 90
    called = false
    quiet = nil
    loop do
      # Jarvis may speak first and draw the table afterwards (the browser stays connected), so a finished turn ends the
      # answer only after a few quiet seconds
      message = read(quiet || deadline) or break
      raise "socket closed: #{message['closed']}" if message["closed"]

      if (functions = message.dig("toolCall", "functionCalls"))
        called = true
        responses = functions.map do |f|
          result = JarvisToolRunner.call(session: @session.reload, call_ref: f["id"].to_s[0, 64], name: f["name"], args: f["args"] || {}, turn_seq: turn)
          calls << "#{f['name']}(#{f['args'].to_json[0, 160]})"
          tables << result.screen_html if result.screen_html
          { id: f["id"], name: f["name"], response: { output: result.for_model } }
        end
        send_json(toolResponse: { functionResponses: responses })
      end
      quiet = nil
      content = message["serverContent"] or next
      spoken << content.dig("outputTranscription", "text").to_s
      # The model closes its turn after a tool call and then speaks: wait until something was said
      quiet = Time.current + 8 if content["turnComplete"] && (spoken.present? || !called)
    end
    { spoken: spoken.squish, tables:, calls: }
  end

  def close = @io.close

  private

  def send_json(payload) = @driver.text(payload.to_json)

  def wait_for
    deadline = Time.current + 30
    while (message = read(deadline))
      raise "setup refused: #{message['closed']}" if message["closed"]
      return message if yield(message)
    end
    raise "no setupComplete"
  end

  def read(deadline)
    while @queue.empty?
      return nil if Time.current > deadline
      next unless @io.pending.positive? || @io.to_io.wait_readable(1)

      @driver.parse(@io.readpartial(65_536))
    end
    @queue.shift
  end
end

user = User.find((ARGV.grep(/\A\d+\z/).first || 445).to_i)
abort "demo firms only: #{user.entity.name}" unless user.entity.name.match?(/demo/i)
Current.user = user
key = user.entity.entity_setting&.gemini_api_key.presence or abort("this firm has no Gemini key")

# ---- the truth, worked out from the models -------------------------------------------------------------------------
scoped = ->(model) { Pundit.policy_scope(user, model) }
late_call = scoped.(CapitalCall).where(approved: true, due_date: ...Time.zone.today).order(due_date: :desc).first
fund = late_call.fund
remittances = scoped.(CapitalRemittance).where(fund_id: fund.id).includes(:capital_call)
late = remittances.select { _1.due_amount.cents > 1000 && _1.capital_call.approved && _1.capital_call.due_date < Time.zone.today }
on_call = late.select { _1.capital_call_id == late_call.id }
commitments = scoped.(CapitalCommitment).where(fund_id: fund.id)
investor = commitments.order(:id).first.investor_name
unverified = scoped.(InvestorKyc).where(id: commitments.select(:investor_kyc_id), verified: false).map(&:full_name)
# held today: units still owned
companies = AggregatePortfolioInvestment.where(fund_id: fund.id).where("quantity > 0").map(&:portfolio_company_name).uniq

money = ->(rows, &block) { rows.sum(0.to_d, &block) }
due = ->(rows) { money.(rows) { _1.due_amount.to_d } }
names = ->(rows) { rows.map(&:investor_name).uniq }

# names: must be on screen or said. rows: table rows. amounts: must be said (1%). count: investors said.
checks = [
  { id: "late", ask: "Who is late on #{late_call.name} of #{fund.name}?", names: names.(on_call), amounts: [] },
  { id: "late_total", ask: "How much is outstanding on #{fund.name}, and how many investors are late?", amounts: [due.(late)], count: names.(late).size },
  { id: "late_table", ask: "show me in a table", names: names.(late), rows: late.size },
  { id: "not_paid", ask: "Who hasn't paid in #{fund.name}?", names: names.(late), rows: late.size },
  { id: "late2", ask: "Which investors are overdue in #{fund.name}?", names: names.(late), rows: late.size },
  { id: "late3", ask: "Who owes us money past the due date in #{fund.name}?", names: names.(late), rows: late.size },
  { id: "kyc2", ask: "Whose KYC is still not verified in #{fund.name}?", names: unverified, rows: unverified.size },
  { id: "companies2", ask: "What companies has #{fund.name} still got money in?", names: companies },
  { id: "overdue", ask: "What is the total overdue amount in #{fund.name}?", amounts: [due.(late)] },
  { id: "committed", ask: "How much is committed and how much is called in #{fund.name}?",
    amounts: [money.(commitments) { _1.committed_amount.to_d }, money.(commitments) { _1.call_amount.to_d }] },
  { id: "investor", ask: "Show me the commitments for #{investor}", names: [investor] },
  { id: "investors", ask: "Who are the investors in #{fund.name}?", names: commitments.map(&:investor_name).uniq, rows: commitments.size },
  { id: "kyc", ask: "Show unverified KYCs of #{fund.name}", names: unverified, rows: unverified.size },
  { id: "companies", ask: "Which portfolio companies are held by #{fund.name}?", names: companies, rows: companies.size }
]
only = ARGV.grep(/\AONLY=/).first&.delete_prefix("ONLY=")&.split(",")

# ---- compare ---------------------------------------------------------------------------------------------------------
UNITS = { "crore" => 1e7, "lakh" => 1e5, "million" => 1e6, "billion" => 1e9 }.freeze
WORDS = %w[zero one two three four five six seven eight nine ten eleven twelve].freeze

def said_amounts(text)
  # "five point zero crore" -> "5.0 crore"
  digit = WORDS.first(10).join("|")
  text = text.gsub(/\b(#{digit}) point (#{digit})\b/i) { "#{WORDS.index(Regexp.last_match(1).downcase)}.#{WORDS.index(Regexp.last_match(2).downcase)}" }
  text.scan(/(\d[\d,]*(?:\.\d+)?)\s*(crore|lakh|million|billion)/i).map { |n, u| n.delete(",").to_f * UNITS[u.downcase] } +
    text.scan(/₹\s?(\d[\d,]*(?:\.\d+)?)(?!\s*(?:crore|lakh))/).map { _1.first.delete(",").to_f }
end

def table_of(html)
  doc = Nokogiri::HTML(html.to_s)
  rows = doc.css("[data-jarvis-table] tbody tr").map { |tr| tr.css("td").map { _1.text.squish }.join(" | ") }
  more = doc.text[/and (\d+) more/, 1].to_i
  [rows, more]
end

session_for = lambda do
  JarvisSession.where(user_id: user.id, status: "open").find_each(&:end!)
  allowance = JarvisLimits.for(user.entity)
  JarvisSession.create!(entity: user.entity, user:, expires_at: JarvisSession::DURATION.from_now, live_model: JarvisTokenService.live_model,
                        lookup_limit: allowance.lookups_per_session, minute_limit: 120, surface: "inline")
end

session = session_for.()
client = LiveText.new(session, key)

# HOWTO: every example of the panel's How to use guide, printed in full to be read and judged by a person
if ARGV.include?("HOWTO")
  from = ARGV.grep(/\AFROM=/).first.to_s.delete_prefix("FROM=").to_i
  JarvisHowTo.for(user, reviews: true).flat_map { _1[:questions] }.drop(from).each_with_index do |question, index|
    if index.positive?
      client.close
      session = session_for.()
      client = LiveText.new(session, key)
    end
    before = JarvisDeepRun.maximum(:id).to_i
    answer = client.ask(question, 1)
    puts "\n=== #{question}\n   said: #{answer[:spoken]}"
    answer[:calls].each { puts "   call #{_1}" }
    answer[:tables].each do |html|
      doc = Nokogiri::HTML(html)
      head = doc.css("thead th").map { _1.text.squish }.join(" | ")
      rows, more = table_of(html)
      puts "   screen: #{head.presence || doc.text.squish[0, 600]}"
      rows.first(4).each { puts "     #{_1}" }
      puts "     (#{rows.size + more} rows)" if rows.any?
    end
    JarvisDeepRun.where(id: (before + 1).., user_id: user.id).find_each do |run|
      JarvisDeepRunJob.perform_now(run.id)
      run.reload
      puts "   review/deep run #{run.status}: #{run.key_figures.to_json[0, 1500]}"
    end
  end
  client.close
  session.end!
  exit
end
results = checks.each_with_index.map do |check, index|
  next if only && !only.include?(check[:id])

  answer = client.ask(check[:ask], index + 1)
  rows, more = table_of(answer[:tables].grep(/data-jarvis-table/).last)
  problems = []
  everything = "#{answer[:spoken]} #{rows.join(' ')}".downcase
  missing = Array(check[:names]).reject { everything.include?(_1.downcase) }
  problems << "missing: #{missing.join(', ')}" if missing.any? && more.zero?
  problems << "table has #{rows.size + more} rows, expected #{check[:rows]}" if check[:rows] && rows.size + more != check[:rows]
  Array(check[:amounts]).each do |amount|
    next if said_amounts(answer[:spoken]).any? { (_1 - amount.to_f).abs <= amount.to_f * 0.01 }

    problems << "did not say #{(amount / 1e7).round(2)} crore"
  end
  if (n = check[:count]) && !answer[:spoken].match?(/\b(#{n}|#{WORDS[n]})\s+(?:\w+\s+)?investors?\b/i)
    problems << "did not say #{n} investors"
  end
  problems << "said nothing" if answer[:spoken].blank?
  puts "#{problems.empty? ? 'PASS' : 'FAIL'} #{check[:id]}: #{check[:ask]}"
  puts "   said: #{answer[:spoken]}"
  problems.each { puts "   ! #{_1}" }
  if problems.any?
    answer[:calls].each { puts "   call #{_1}" }
    rows.first(6).each { puts "   row #{_1}" }
  end
  problems.empty?
end
results.compact!
client.close
session.end!
puts "\n#{results.count(true)}/#{results.size} passed"
