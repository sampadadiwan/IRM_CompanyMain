# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_spike.feature: the demo firm seed and the score report, run through the real rake tasks
# (in a private Rake application, so the suite's own is untouched). No model is called.
module JarvisSpikeSteps
  def jarvis_spec = @jarvis_spec ||= YAML.load_file(JarvisSpikeScore::QUESTIONS_FILE)

  # Runs one task of lib/tasks/jarvis.rake; returns [stdout, stderr, exit status or nil]
  def jarvis_rake(task, env = {})
    app = Rake::Application.new
    previous = Rake.application
    Rake.application = app
    Rake::Task.define_task(:environment)
    load Rails.root.join("lib/tasks/jarvis.rake")
    out = StringIO.new
    err = StringIO.new
    saved = [$stdout, $stderr, ENV.to_h.slice(*env.keys)]
    $stdout = out
    $stderr = err
    env.each { |key, value| ENV[key] = value }
    status = nil
    begin
      Rake::Task[task].invoke
    rescue SystemExit => e
      status = e.status
    end
    [out.string, err.string, status]
  ensure
    $stdout = saved[0]
    $stderr = saved[1]
    env.each_key { |key| saved[2].key?(key) ? ENV[key] = saved[2][key] : ENV.delete(key) }
    Rake.application = previous
  end

  def jarvis_turn_of(question_id)
    index = question_id - 1
    JarvisTurn.find_by!(jarvis_session_id: @jarvis_fixture_sessions[index / 10].id, turn_seq: (index % 10) + 1)
  end
end

World(JarvisSpikeSteps)

After("@jarvis") { Rails.root.glob("tmp/jarvis_score_*.csv").each { |file| FileUtils.rm_f(file) } }

Given("Meera has {int} recorded sessions answering all 30 spike questions") do |count|
  meera = jarvis_user_named("Meera")
  @jarvis_fixture_sessions = Array.new(count) do
    JarvisSession.create!(entity: meera.entity, user: meera, expires_at: 15.minutes.from_now, live_model: "gemini-live-1", lookup_limit: 150, minute_limit: 30)
  end
  jarvis_spec["questions"].each_with_index do |question, index|
    session = @jarvis_fixture_sessions[index / 10]
    seq = (index % 10) + 1
    JarvisTurn.create!(entity: meera.entity, user: meera, jarvis_session: session, turn_seq: seq, heard_text: question["text"], spoken_text: "Done.",
                       first_word_ms: question["id"] == 30 ? 3400 : 2000, total_ms: 5000, figure_check: "ok")
    JarvisLookup.create!(entity: meera.entity, user: meera, jarvis_session: session, turn_seq: seq, call_ref: "q#{question['id']}",
                         tool_name: question["tool"], args_summary: "query: #{question['filters'].join(' ')}", outcome: "ok", row_count: 1,
                         figures: [1, question["figure"]].compact)
  end
end

Given("question {int} was answered with the wrong lookup") do |id|
  turn = jarvis_turn_of(id)
  turn.lookups.update_all(tool_name: "list_funds")
end

Given("question {int}'s spoken figure did not match") do |id|
  jarvis_turn_of(id).update!(figure_check: "mismatch")
end

Given("question {int} spoke no figure") do |id|
  jarvis_turn_of(id).update!(figure_check: "none")
end

Given("question {int} was not asked") do |id|
  turn = jarvis_turn_of(id)
  turn.lookups.delete_all
  turn.destroy!
end

When("the score is run for those sessions") do
  @jarvis_out, @jarvis_err, = jarvis_rake("jarvis:score", "SESSION_IDS" => @jarvis_fixture_sessions.map(&:id).join(","))
end

Then("the score report lists 30 questions") do
  expect(@jarvis_out.scan(/^Q\d\d /).size).to eq(30)
end

Then("the score report line for question {int} says {string}") do |id, text|
  line = @jarvis_out.lines.find { |l| l.start_with?(format("Q%02d ", id)) }
  expect(line).to include(text)
end

Then("the score report line for question {int} says {string} and names the expected tool {string}") do |id, text, tool|
  line = @jarvis_out.lines.find { |l| l.start_with?(format("Q%02d ", id)) }
  expect(line).to include(text, "expected #{tool}")
end

Then("the score report says {string}") do |text|
  expect(@jarvis_out.squeeze(' ')).to include(text.squeeze(' '))
end

Then("a score CSV with 30 question rows was written to tmp") do
  path = @jarvis_out[/CSV: (\S+)/, 1]
  expect(File.exist?(path)).to be(true)
  expect(CSV.read(path).size).to eq(31)
end

Given("the app thinks it is running in production") do
  allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new("production"))
  @jarvis_production_stub = true
end

Given("the database is the production-data copy on port 33066") do
  config = ActiveRecord::Base.connection_db_config
  allow(ActiveRecord::Base).to receive(:connection_db_config).and_return(instance_double(ActiveRecord::DatabaseConfigurations::HashConfig,
                                                                                         configuration_hash: config.configuration_hash.merge(port: 33_066)))
end

When("the demo firm seed is run") do
  out, err, status = jarvis_rake("jarvis:seed_demo")
  # Rails.env goes back to normal right after the seed, so the suite's own After hooks do not run "in production"
  RSpec::Mocks.space.proxy_for(Rails).reset if @jarvis_production_stub
  (@jarvis_seed_outputs ||= []) << out
  @jarvis_seed_err = err
  @jarvis_seed_status = status
end

Then("the seed stops with {string}") do |message|
  expect(@jarvis_seed_status).to eq(1)
  expect(@jarvis_seed_err).to include(message)
end

Then("nothing was created: no funds and no investor for Demo Capital") do
  expect(Fund.where(entity_id: jarvis_firm("Demo Capital").id)).to be_none
  expect(Investor.where(entity_id: jarvis_firm("Demo Capital").id)).to be_none
  expect(User.where(first_name: "Arjun")).to be_none
end

Then("the seed printed {string} twice") do |text|
  expect(@jarvis_seed_outputs.map { |out| out.strip.split(" (").first }).to eq([text, text])
end

Then("the first run showed a one-time password and the second did not") do
  first, second = @jarvis_seed_outputs.map(&:strip)
  expect(first).to match(/\ADemo Capital ready \(password for the new demo users, shown once: \w{24}\)\z/)
  expect(second).to eq("Demo Capital ready")
  password = first[/: (\w{24})\)/, 1]
  expect(User.find_by(first_name: "Arjun", entity_id: jarvis_firm("Demo Capital").id).valid_password?(password)).to be(true)
end

Then("the demo firm has {int} funds, {int} investors, {int} capital calls and {int} remittances") do |funds, investors, calls, remittances|
  id = jarvis_firm("Demo Capital").id
  expect([Fund.where(entity_id: id).count, Investor.where(entity_id: id).count, CapitalCall.where(entity_id: id).count,
          CapitalRemittance.where(entity_id: id).count]).to eq([funds, investors, calls, remittances])
end

Then("Call 4 has {int} pending remittances adding up to {int} rupees") do |count, rupees|
  call = CapitalCall.find_by!(name: "Call 4", entity_id: jarvis_firm("Demo Capital").id)
  pending = CapitalRemittance.where(capital_call_id: call.id, status: "Pending")
  expect(pending.count).to eq(count)
  expect(pending.sum(:call_amount_cents)).to eq(rupees * 100)
end

Then("the demo firm has the users Meera and Arjun") do
  id = jarvis_firm("Demo Capital").id
  expect(User.where(entity_id: id, first_name: %w[Meera Arjun]).count).to eq(2)
end
