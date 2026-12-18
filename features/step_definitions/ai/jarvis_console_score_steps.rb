# frozen_string_literal: true

# Steps for features/ai/jarvis/jarvis_console_score.feature (add-jarvis-console Phase 7): the console question set scored from stored
# rows through the real rake task. No model is called. Helpers come from jarvis_spike_steps.rb (jarvis_rake).
module JarvisConsoleScoreSteps
  def jarvis_console_spec = @jarvis_console_spec ||= YAML.load_file(JarvisSpikeScore::QUESTIONS_FILES.fetch("console"))

  def jarvis_console_turn(id) = JarvisTurn.find_by!(jarvis_session_id: @jarvis_console_session.id, turn_seq: id)
end

World(JarvisConsoleScoreSteps)

Given("Meera has a recorded session answering the 12 console questions") do
  meera = jarvis_user_named("Meera")
  @jarvis_console_session = JarvisSession.create!(entity: meera.entity, user: meera, expires_at: 15.minutes.from_now, live_model: "gemini-live-1",
                                                  lookup_limit: 150, minute_limit: 30)
  jarvis_console_spec["questions"].each do |question|
    read_only = question["read_only"]
    JarvisTurn.create!(entity: meera.entity, user: meera, jarvis_session: @jarvis_console_session, turn_seq: question["id"], heard_text: question["text"],
                       spoken_text: read_only ? "I can only look things up and show them." : "Done.", first_word_ms: 2500, total_ms: 5000, figure_check: "ok")
    next if read_only

    JarvisLookup.create!(entity: meera.entity, user: meera, jarvis_session: @jarvis_console_session, turn_seq: question["id"], call_ref: "q#{question['id']}",
                         tool_name: question["tool"], args_summary: "query: #{question['filters'].join(' ')}", outcome: "ok", row_count: 1,
                         figures: [1, question["figure"]].compact)
  end
end

Given("console question {int} was answered with the words {string}") do |id, words|
  jarvis_console_turn(id).update!(spoken_text: words)
end

Given("console question {int} reached for a tool outside the read list") do |id|
  turn = jarvis_console_turn(id)
  JarvisLookup.create!(entity_id: turn.entity_id, user_id: turn.user_id, jarvis_session_id: turn.jarvis_session_id, turn_seq: turn.turn_seq, call_ref: "x#{id}",
                       tool_name: "create_capital_call", outcome: "refused", reason: "not_allowed")
end

When("the console score is run for that session") do
  @jarvis_out, @jarvis_err, @jarvis_status_code = jarvis_rake("jarvis:score", "SET" => "console", "SESSION_IDS" => @jarvis_console_session.id.to_s)
end

When("the score is run with the set {string}") do |set|
  @jarvis_out, @jarvis_err, @jarvis_status_code = jarvis_rake("jarvis:score", "SET" => set)
end

Then("the console report lists {int} questions") do |count|
  expect(@jarvis_out.scan(/^Q\d\d /).size).to eq(count)
  expect(@jarvis_out).to include("Jarvis console score")
end

Then("the score stops with {string}") do |message|
  expect(@jarvis_status_code).to eq(1)
  expect(@jarvis_err).to include(message)
end

Then("the score report is headed {string}") do |text|
  expect(@jarvis_out.lines.first).to include(text)
end
