# frozen_string_literal: true

# Steps for add-jarvis-slow-brain phases 2 and 3: routing, guide search, the deep-dive offer, the deep run and its limits.
#
# Everything runs in-process (@rack_test), as the panel's fetch would post it. The model is ScriptedLlm (features/support/scripted_llm.rb,
# the Support Assistant's script): it runs the scenario's lookups through the real tools and then answers. No generation call is ever made.
# Jobs run inline; a scenario that needs a run to wait ("queued") switches the adapter to :test and performs the job itself.
module JarvisDeepSteps
  # The Support Assistant's own gate, a Support Assistant agent and a code copy, on top of the voice gate (jarvis_enable!)
  def jv_prepare_firm(firm_name, front_door: "both")
    jarvis_enable!(firm_name)
    entity = jarvis_firm(firm_name)
    enable_support_assistant!(entity)
    entity.entity_setting.update!(jarvis_front_door: front_door)
    @jv_agents ||= {}
    @jv_agents[firm_name] ||= FactoryBot.create(:support_agent, entity: entity, agent_type: "CustomerSupportAgent", name: "Customer Support",
                                                                enabled: true, json_fields: { "chat_config" => { "enabled" => true } })
    sa_build_copy
  end

  def jv_session(user = @user) = jarvis_session_of(user)

  def jv_agent = JarvisDeepRun.support_agent_for(@user)

  # Posts one question to the router, the way the panel does after the transcript is final
  def jv_route(text, turn: nil, extra: {}, user: @user)
    @jv_turn = turn || (@jv_turn.to_i + 1)
    jarvis_json_post("/jarvis_sessions/#{jv_session(user).id}/routes", { text: text, turn_seq: @jv_turn }.merge(extra))
  end

  def jv_run(user = @user) = JarvisDeepRun.where(user_id: user.id).order(:id).last

  def jv_offer(user = @user) = JarvisDeepOffer.where(user_id: user.id).order(:id).last

  def jv_questions_today = SupportAssistantLimits.questions_today(@user, jv_agent)

  # The Kotak commitment page the user is looking at (a record page the router can pick a checklist for)
  def jv_kotak_page
    @jv_commitment ||= begin
      firm = jarvis_firm("Demo Capital")
      fund = jarvis_fund("Fund II")
      investor_entity = FactoryBot.create(:entity, entity_type: "Investor", name: "Kotak Family")
      investor = FactoryBot.create(:investor, entity: firm, investor_entity: investor_entity, investor_name: "Kotak Mahindra")
      FactoryBot.create(:capital_commitment, fund: fund, entity: firm, investor: investor, folio_id: "KOT-1")
    end
    { page_type: "CapitalCommitment", page_id: @jv_commitment.id, page_path: "/capital_commitments/#{@jv_commitment.id}", page_label: "Kotak Mahindra commitment" }
  end

  # Fund II's November allocation run, as the page Meera is on (owner, Dec 19, 2026: allocation runs in the deep dive)
  def jv_allocation_run_page
    @jv_allocation_run ||= begin
      fund = jarvis_fund("Fund II")
      WithValidationRules.skip do
        AllocationRun.create!(entity_id: fund.entity_id, fund: fund, user: jarvis_user_named("Meera"), start_date: Date.new(2026, 11, 1),
                              end_date: Date.new(2026, 11, 30), status: "Success", run_allocations: true)
      end
    end
    { page_type: "AllocationRun", page_id: @jv_allocation_run.id, page_path: "/allocation_runs/#{@jv_allocation_run.id}", page_label: "Fund II allocation run" }
  end

  def jv_arora_remittance_page
    @jv_remittance ||= begin
      @fund2 ||= jarvis_fund("Fund II")
      @call4 ||= jarvis_call(@fund2, "Call 4")
      jarvis_remittance(@fund2, @call4, "Arora Holdings", 4_500_000)
    end
    { page_type: "CapitalRemittance", page_id: @jv_remittance.id, page_path: "/capital_remittances/#{@jv_remittance.id}", page_label: "Arora Holdings remittance" }
  end

  def jv_words(count) = Array.new(count) { |i| "word#{i}" }.join(" ")

  # The tool path of the Live model: one tool call relayed by the browser
  def jv_tool(name, args = {}, turn: nil)
    @jv_turn = turn || @jv_turn.to_i
    @jv_call_seq = @jv_call_seq.to_i + 1
    jarvis_tool_call(jv_session, "dv#{@jv_call_seq}", name, args, turn: @jv_turn)
  end

  def jv_card = @jarvis_json["card_html"].to_s

  # Runs a deep run that waits in the queue (the :test adapter keeps every job until a step performs it)
  def jv_queue_only!
    ActiveJob::Base.queue_adapter = :test
  end

  def jv_perform(run = jv_run)
    JarvisDeepRunJob.perform_now(run.id)
    run.reload
  end

  def jv_approve_by_click
    jarvis_json_post("/jarvis_deep_offers/#{jv_offer.id}/approve", {})
  end

  # The models the engine was asked for, in order (the Support Assistant's script records the chats; this records the model argument)
  def jv_models = (@jv_models ||= [])
end

World(JarvisDeepSteps)

Before("@jarvis") do
  @jv_models = []
  allow(LlmService).to receive(:ruby_llm_chat) do |**args|
    @jv_models << args[:model]
    @scripted_llm ? @scripted_llm.new_chat : raise("no scripted model")
  end
end

# ── Setup ──

Given("{string} is a GP user at {string} with Jarvis and deep answers on") do |full_name, firm|
  jv_prepare_firm(firm)
  @user = jarvis_user(full_name, firm)
  @entity = @user.entity
  log_in(@user)
end

# The old way: the firm's front door is still the Support Assistant (Phase 1 behaviour)
Given("{string} is a GP user at {string} whose front door is the Support Assistant") do |full_name, firm|
  jv_prepare_firm(firm, front_door: "support_assistant")
  @user = jarvis_user(full_name, firm)
  @entity = @user.entity
  log_in(@user)
end

Given("Demo Capital also has an Anthropic key") do
  jarvis_setting("Demo Capital").update!(anthropic_api_key: "test-anthropic-key")
end

Given("Demo Capital also has an OpenAI key") do
  jarvis_setting("Demo Capital").update!(openai_api_key: "test-openai-key")
end

Given("Demo Capital has only an Anthropic key for text models") do
  jarvis_setting("Demo Capital").update!(gemini_api_key: "test-gemini-key-123", anthropic_api_key: "test-anthropic-key")
  # The voice needs the Gemini key; the deep model ranking skips Gemini when the firm pins Claude
  jarvis_setting("Demo Capital").update!(jarvis_slow_brain_model: "claude-opus-5-5")
end

Given("Demo Capital pins the deep model {string}") do |model|
  jarvis_setting("Demo Capital").update!(jarvis_slow_brain_model: model)
end

Given("Demo Capital's OpenAI key is removed") do
  jarvis_setting("Demo Capital").update_columns(openai_api_key: nil)
end

Given("Demo Capital has only an OpenRouter key and no Gemini key") do
  setting = jarvis_setting("Demo Capital")
  setting.update_columns(gemini_api_key: nil, openrouter_api_key: "test-openrouter-key")
end

Given("Demo Capital has no AI key of its own") do
  setting = jarvis_setting("Demo Capital")
  setting.update_columns(gemini_api_key: nil, anthropic_api_key: nil, openai_api_key: nil, openrouter_api_key: nil)
end

Given("Demo Capital allows {int} deep answers a day") do |count|
  jarvis_setting("Demo Capital").update!(jarvis_deep_runs_per_day: count)
end

Given("Demo Capital allows {int} lookups per deep answer") do |count|
  jarvis_setting("Demo Capital").update!(jarvis_deep_lookups_per_run: count)
end

Given("deep runs wait in the queue until a step performs them") { jv_queue_only! }

Given("Meera has {int} deep runs today") do |count|
  count.times { jv_make_run(created_at: Time.current) }
end

Given("Meera had {int} deep runs on the day before") do |count|
  count.times { jv_make_run(created_at: 1.day.ago) }
end

Given("Meera has {int} Support Assistant questions today") do |count|
  count.times { SupportAssistantLimits.count_question(@user, jv_agent) }
end

Given("Meera's deep run is already running") do
  jv_make_run(status: "running", started_at: Time.current)
end

Given("the classifier would answer {string}") do |letter|
  @jv_classifier_calls = 0
  allow(JarvisRouteClassifier).to receive(:ask) {
    @jv_classifier_calls += 1
    %({"type":"#{letter}"})
  }
end

Given("the classifier takes {int} seconds") do |seconds|
  @jv_classifier_calls = 0
  allow(JarvisRouteClassifier).to receive(:ask) {
    @jv_classifier_calls += 1
    sleep(seconds)
    '{"type":"C"}'
  }
end

Given("the classifier answers {string}") do |text|
  @jv_classifier_calls = 0
  allow(JarvisRouteClassifier).to receive(:ask) {
    @jv_classifier_calls += 1
    text
  }
end

# A refusal is the model's last message finishing with "refusal": the stub chat reports it on its last message
Given("the first model will decline and the next will answer") do
  declined = [true]
  allow_any_instance_of(JarvisSlowBrainProvider).to receive(:declined?) { declined.shift || false }
end

Given("every model will decline") do
  allow_any_instance_of(JarvisSlowBrainProvider).to receive(:declined?).and_return(true)
end

Given("the deep run will time out") do
  allow(GenericChatAgent).to receive(:call).and_raise(Timeout::Error)
end

Given("the deep run's model will fail with a server error") do
  @scripted_llm.error = RubyLLM::ServerError.new("upstream down")
end

Given("saving the finished answer will crash") do
  allow(SupportAssistantRead).to receive(:attach_to_message!).and_raise(RuntimeError, "disk gone")
end

Given("the Support Assistant is switched off for Demo Capital") do
  entity = jarvis_firm("Demo Capital")
  entity.permissions.unset(:enable_support_assistant)
  entity.save!(validate: false)
end

Given("the model will cancel Meera's deep run while looking up {string}") do |tool|
  @scripted_llm.calls << [tool, lambda {
    jv_run.request_cancel!
    {}
  }]
end

# ── Actions: routing ──

When("Meera routes {string}") { |text| jv_route(text) }

When("Meera routes {string} as turn {int}") { |text, turn| jv_route(text, turn: turn) }

When("Meera routes {string} on Kotak's commitment page") { |text| jv_route(text, extra: jv_kotak_page) }

When("Meera routes {string} on Fund II's allocation run page") { |text| jv_route(text, extra: jv_allocation_run_page) }

When("Meera routes {string} on Arora's remittance page") { |text| jv_route(text, extra: jv_arora_remittance_page) }

When("Meera routes a question of {int} words with no cue") { |count| jv_route(jv_words(count)) }

When("Meera routes a question of {int} characters") { |count| jv_route("a" * count) }

When("Meera routes {string} claiming the type {string}") { |text, type| jv_route(text, extra: { type: type, question_type: type }) }

When("Meera clicks Dig deeper on {string}") { |text| jv_route(text, extra: { dig: true }) }

When("Meera ends her Jarvis session and routes {string}") do |text|
  jv_session.update_columns(status: "ended", ended_at: Time.current)
  jv_route(text)
end

When("Olly routes {string} in his session") do |text|
  jarvis_sign_in_as(jarvis_user_named("Olly"))
  jv_route(text, user: jarvis_user_named("Olly"))
end

When("Meera's browser reports turn {int} heard {string} spoken {string} claiming the type {string}") do |turn, heard, spoken, type|
  jarvis_json_post("/jarvis_sessions/#{jv_session.id}/turns",
                   { turn_seq: turn, heard_text: heard, spoken_text: spoken, question_type: type, route_source: "user", jarvis_deep_run_id: 0 })
end

When("Meera asks Jarvis to dig into {string}") do |question|
  jv_tool("deep_answer", { "question" => question })
end

When("the model calls {string} with keywords {string}") do |name, keywords|
  jv_tool(name, { "keywords" => keywords }, turn: 1)
end

When("Meera says yes and the model relays approve_deep_dive for the open offer") do
  jv_tool("approve_deep_dive", { "offer_id" => jv_offer.id })
end

When("Meera says yes and the model relays approve_deep_dive for offer {int}") do |id|
  jv_tool("approve_deep_dive", { "offer_id" => id })
end

When("Meera says yes and the model relays approve_deep_dive with no offer open") do
  jv_tool("approve_deep_dive", { "offer_id" => 999_999 })
end

When("Meera says stop and the model relays cancel_deep_dive") { jv_tool("cancel_deep_dive") }

When("the offer lapses after {int} minutes") do |minutes|
  travel(minutes.minutes + 1.second)
end

When("Meera clicks Dig deeper on the offer") { jv_approve_by_click }

When("Meera clicks Not now on the offer") do
  jarvis_json_post("/jarvis_deep_offers/#{jv_offer.id}/decline", {})
end

When("Meera clicks Cancel on the run") do
  jarvis_json_post("/jarvis_deep_runs/#{jv_run.id}/cancel", {})
end

When("Omar clicks Cancel on Meera's run") do
  run = jv_run
  jarvis_sign_in_as(jarvis_user_named("Omar"))
  jarvis_json_post("/jarvis_deep_runs/#{run.id}/cancel", {})
end

When("Omar clicks Dig deeper on Meera's offer") do
  offer = jv_offer
  jarvis_sign_in_as(jarvis_user_named("Omar"))
  jarvis_json_post("/jarvis_deep_offers/#{offer.id}/approve", {})
end

When("the deep run performs") { jv_perform }

When("the deep run performs again") { jv_perform }

When("the deep run performs and crashes") do
  @jv_crash = nil
  begin
    jv_perform
  rescue StandardError => e
    @jv_crash = e
  end
end

When("the 30 second timer fires") { JarvisDeepRunTimerJob.perform_now(jv_run.id) }

When("the deep run has been going for {int} seconds") do |seconds|
  jv_run.update_columns(started_at: seconds.seconds.ago)
end

When("the lost-run sweep runs") { JarvisDeepRunSweepJob.perform_now }

When("the day turns to the next morning") { travel_to(Time.zone.now.tomorrow.beginning_of_day + 1.minute) }

# ── Facts about runs ──

def jv_make_run(status: "done", created_at: Time.current, started_at: nil, model_started_at: Time.current, model: "gemini-4-carbon", question: "Why is the fee different?")
  JarvisDeepRun.create!(entity_id: @user.entity_id, user_id: @user.id, jarvis_session: jv_session, turn_seq: 1, question: question,
                        question_type: "C", route_source: "rules", model: model, request_id: SecureRandom.uuid, status: status,
                        created_at: created_at, started_at: started_at, model_started_at: model_started_at,
                        finished_at: (Time.current if %w[done failed cancelled].include?(status)))
end

# ── Outcomes: routing ──

Then("the route is type {string} from {string}") do |type, source|
  expect(@jarvis_status).to eq(200), @jarvis_json.inspect
  expect(@jarvis_json.slice("type", "source")).to eq("type" => type, "source" => source)
end

Then("the route names the checklist {string}") { |name| expect(@jarvis_json["playbook"]).to eq(name) }

Then("the route names no checklist") { expect(@jarvis_json["playbook"]).to be_nil }

Then("no deep run exists") { expect(JarvisDeepRun.where(user_id: @user.id)).to be_none }

Then("no deep dive offer exists") { expect(JarvisDeepOffer.where(user_id: @user.id)).to be_none }

Then("the classifier was not asked") { expect(@jv_classifier_calls.to_i).to eq(0) }

Then("the classifier was asked once") { expect(@jv_classifier_calls).to eq(1) }

Then("the route came back within {int} seconds") { |seconds| expect(@jv_elapsed).to be <= seconds }

When("Meera routes {string} and I time it") do |text|
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  jv_route(text)
  @jv_elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
end

When("Meera routes a question of {int} words with no cue and I time it") do |count|
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  jv_route(jv_words(count))
  @jv_elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
end

Then("the answer is refused with {int} {string}") do |status, message|
  expect(@jarvis_status).to eq(status), @jarvis_json.inspect
  expect(@jarvis_json["error"].to_s).to include(message)
end

Then("the answer is refused with {int}") do |status|
  expect(@jarvis_status).to eq(status), @jarvis_json.inspect
end

Then("the offer card shows the question, {string} and the buttons {string} and {string}") do |look, dig, later|
  html = Nokogiri::HTML5.fragment(jv_card)
  expect(html.text).to include("Deep dive", look, dig, later)
  expect(html.at_css("button[data-jarvis-url*='/approve']")).to be_present
end

Then("the route message says {string}") { |text| expect(@jarvis_json["message"].to_s).to include(text) }

Then("the card says {string}") { |text| expect(Nokogiri::HTML5.fragment(jv_card).text.squish).to include(text) }

Then("there is one deep dive offer and no run") do
  expect(JarvisDeepOffer.where(user_id: @user.id).count).to eq(1)
  expect(JarvisDeepRun.where(user_id: @user.id)).to be_none
end

Then("there is one deep dive offer and one run") do
  expect(JarvisDeepOffer.where(user_id: @user.id).count).to eq(1)
  expect(JarvisDeepRun.where(user_id: @user.id).count).to eq(1)
end

Then("the run is for the question {string} as type {string} from {string}") do |text, type, source|
  run = jv_run
  expect(run.question).to eq(text)
  expect([run.question_type, run.route_source]).to eq([type, source])
end

Then("the offer is open for the question {string}") do |text|
  offer = jv_offer
  expect([offer.status, offer.question]).to eq(["offered", text])
  expect(offer).to be_open
end

Then("the offer is {string}") { |status| expect(jv_offer.reload.status).to eq(status) }

Then("the started session instruction contains {string}") do |text|
  expect(@jarvis_first_json["system_instruction"]).to include(text)
end

Given("Olly has started Jarvis") do
  jarvis_sign_in_as(@user)
  jarvis_start!
  expect(@jarvis_status).to eq(201), @jarvis_json.inspect
end

Then("Meera's turn {int} is stored as type {string} from {string}") do |turn, type, source|
  stored = JarvisTurn.find_by!(user_id: @user.id, turn_seq: turn)
  expect([stored.question_type, stored.route_source]).to eq([type, source])
end

Then("the route was kept for the session until it ends") do
  ttl = JarvisLimits.redis.ttl(JarvisRoute.key(jv_session, @jv_turn))
  expect(ttl).to be_between(1, 15.minutes.to_i)
end

# ── Outcomes: guides ──

Then("the model gets at most {int} passages") do |count|
  passages = @jarvis_json.dig("for_model", "data", "passages")
  expect(passages.size).to be_between(1, count)
  expect(passages.map { |p| p["text"].length }.max).to be <= JarvisGuideSearch::MAX_CHARS
end

Then("the guide card shows {string}") do |text|
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).text).to include(text)
end

Then("the guide card links to an app path starting {string}") do |prefix|
  links = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).css("a[href]").pluck("href")
  expect(links).to include(a_string_starting_with(prefix))
  expect(links.all? { |link| link.start_with?("/") }).to be(true)
end

Then("the guide card has a step") do
  expect(Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).css("ol li, p.small").size).to be >= 1
end

Then("the passage links include {string}") do |text|
  links = @jarvis_json.dig("for_model", "data", "passages").pluck("link")
  expect(links.compact.join(" ")).to include(text)
end

Then("the model hears {string}") do |text|
  expect(@jarvis_json["for_model"].to_s).to include(text)
end

# ── Outcomes: runs ──

Then("a deep run is queued for the question {string}") do |text|
  run = jv_run
  expect([run.status, run.question]).to eq(["queued", text])
end

Then("the deep run is {string}") { |status| expect(jv_run.reload.status).to eq(status) }

Then("the deep run failed with {string}") do |key|
  run = jv_run.reload
  expect([run.status, run.failure]).to eq(["failed", key])
end

Then("the deep run used the model {string}") { |model| expect(jv_run.model).to eq(model) }

Then("the engine was asked for the model {string}") { |model| expect(@jv_models).to include(model) }

Then("the engine was never asked for a model") { expect(@jv_models).to be_empty }

Then("no model call was made for the deep run") { expect(@scripted_llm.chats.select { |chat| chat.tools.any? }).to be_empty }

Then("the deep run is quick") { expect(jv_run.reload.quick).to be(true) }

Then("the deep run is not quick") { expect(jv_run.reload.quick).to be(false) }

Then("Meera's Support Assistant conversation holds the question and the answer from Jarvis") do
  run = jv_run.reload
  answer = AgentChatMessage.find(run.agent_chat_message_id)
  question = AgentChatMessage.where(agent_chat_session_id: answer.agent_chat_session_id, role: "user").order(:id).last
  expect(question.content).to eq(run.question)
  expect(answer.content).to include("Answered")
  expect(answer.metadata).to include("via" => "jarvis", "jarvis_deep_run_id" => run.id)
  expect(question.metadata).to include("via" => "jarvis")
end

Then("the deep run's reads carry the references {string}") do |refs|
  reads = SupportAssistantRead.where(request_id: jv_run.request_id).order(:id)
  expect(reads.pluck(:call_ref).compact).to eq(refs.split(", "))
  expect(reads.pluck(:agent_chat_message_id).uniq).to eq([jv_run.agent_chat_message_id])
end

Then("the card steps read {string}") do |labels|
  expect(jv_run.reload.steps).to eq(labels.split(" › "))
end

Then("the card for the run shows the steps {string}") do |labels|
  text = Nokogiri::HTML5.fragment(JarvisDeepBroadcast.html_for(jv_run.reload)).css(".jv-deep-steps li").map(&:text)
  expect(text).to eq(labels.split(" › "))
end

Then("the card for the run says {string}") do |text|
  expect(Nokogiri::HTML5.fragment(JarvisDeepBroadcast.html_for(jv_run.reload)).text.squish).to include(text)
end

Then("the card for the offer says {string}") do |text|
  expect(Nokogiri::HTML5.fragment(JarvisDeepBroadcast.html_for(jv_offer.reload)).text.squish).to include(text)
end

Then("the card for the run has a progress bar and a Cancel button") do
  html = Nokogiri::HTML5.fragment(JarvisDeepBroadcast.html_for(jv_run.reload))
  expect(html.at_css(".progress-bar")).to be_present
  expect(html.css("button").map { |button| button.text.squish }).to include("Cancel")
end

Then("the Cancel button posts to the run's own address") do
  html = Nokogiri::HTML5.fragment(JarvisDeepBroadcast.html_for(jv_run.reload))
  expect(html.css("button[data-jarvis-url]").pluck("data-jarvis-url")).to include("/jarvis_deep_runs/#{jv_run.id}/cancel")
end

Then("the run counts against today's limit") do
  expect(JarvisDeepLimits.runs_today(@user)).to eq(1)
end

Then("the run does not count against today's limit") do
  expect(JarvisDeepLimits.runs_today(@user)).to eq(0)
end

Then("Meera's question count today is {int}") { |count| expect(jv_questions_today).to eq(count) }

Then("the card shows {string}") do |text|
  expect(@jarvis_json["message"].to_s + Nokogiri::HTML5.fragment(jv_card).text.squish).to include(text)
end

Then("no card is shown") { expect(@jarvis_json).not_to include("card_html", "offer_id") }

Then("the model is told {string}") { |text| expect(@jarvis_json["for_model"].to_s).to include(text) }

Then("the timer broadcast the long-run line") { expect(jv_run.reload.long_announced).to be(true) }

Then("the timer broadcast nothing") { expect(jv_run.reload.long_announced).to be(false) }

Then("the developers were told about the crash") do
  expect(ErrorReport).to have_received(:notify).with(an_instance_of(RuntimeError), hash_including(source: "JarvisDeepRunJob"))
  expect(@jv_crash).to be_a(RuntimeError)
end

Then("the deep run's lookups passed the firm's {int} and the model was asked for its answer") do |count|
  expect(SupportAssistantRead.where(request_id: jv_run.request_id).count).to be >= count
  expect(@scripted_llm.question_chat.instance_variable_get(:@answer_now)).to be(true)
end

Then("the conversation has no message from the cancelled run") do
  expect(AgentChatMessage.where("metadata LIKE ?", "%jarvis_deep_run_id%")).to be_none
end

Given("the broadcasts are recorded") do
  @jv_broadcasts = []
  allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to) { |*, **kw| @jv_broadcasts << kw }
end

Then("the recorded broadcasts include a card saying {string}") do |text|
  expect(@jv_broadcasts.map { |kw| Nokogiri::HTML5.fragment(kw[:html]).text.squish }).to include(a_string_including(text))
end

Then("no recorded broadcast says {string}") do |text|
  expect(@jv_broadcasts.map { |kw| Nokogiri::HTML5.fragment(kw[:html]).text.squish }).not_to include(a_string_including(text))
end

Then("the database ran at most {int} queries for that route") do |max|
  # Re-route the same shape of question with the counter on (a new turn, so a new offer is made)
  @jv_sql = []
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*, payload|
    @jv_sql << payload[:sql] if payload[:sql].to_s.match?(/\A\s*SELECT/i) && payload[:name] != "SCHEMA"
  end
  jv_route("Why is the fee different here?", turn: 99)
  ActiveSupport::Notifications.unsubscribe(subscriber)
  expect(@jv_sql.size).to be <= max, "ran #{@jv_sql.size} SELECTs:\n#{@jv_sql.map { |sql| sql[0, 160] }.join("\n")}"
end

Then("the question text is filtered from the request log") do
  filtered = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters).filter("text" => "Why is Kotak's fee different?", "page_label" => "Kotak")
  expect(filtered["text"]).to eq("[FILTERED]")
end

Then("the lookup is recorded as an error and the session counts no lookup") do
  expect(JarvisLookup.where(jarvis_session_id: jv_session.id).pluck(:outcome)).to eq(["error"])
  expect(jv_session.reload.lookups_count).to eq(0)
end

Then("there is a withdrawn offer for {string}") do |question|
  expect(JarvisDeepOffer.where(user_id: @user.id, question: question, status: "expired")).to exist
end

Then("the conversation holds one question from the run") do
  expect(AgentChatMessage.where(role: "user").count).to eq(1)
  expect(AgentChatMessage.where(role: "assistant").count).to eq(1)
end

Then("Meera has {int} deep runs in all") { |count| expect(JarvisDeepRun.where(user_id: @user.id).count).to eq(count) }

Then("the Support Assistant's daily limit is reached for Meera") do
  expect(SupportAssistantLimits.daily_limit_reached?(@user, jv_agent)).to be(true)
end

# ── Claude: the request body, proved under WebMock (task 3.2); no call leaves the machine ──

When("a deep run on {string} asks the model its question") do |model|
  @jv_anthropic_body = nil
  WebMock::API.stub_request(:post, "https://api.anthropic.com/v1/messages").to_return do |request|
    @jv_anthropic_body = JSON.parse(request.body)
    @jv_anthropic_key = request.headers["X-Api-Key"]
    { status: 200, headers: { "Content-Type" => "application/json" },
      body: { id: "msg_test", type: "message", role: "assistant", model: model, content: [{ type: "text", text: "Done." }],
              stop_reason: "end_turn", usage: { input_tokens: 10, output_tokens: 2 } }.to_json }
  end
  allow(LlmService).to receive(:ruby_llm_chat).and_call_original
  run = jv_make_run(status: "running", model: model, started_at: Time.current, model_started_at: nil)
  agent = jv_agent
  provider = JarvisSlowBrainProvider.new(support_agent: agent, target: agent, analyst: @user, run: run)
  chat = LlmService.ruby_llm_chat(entity: @entity, model: model)
  provider.apply_model_settings(chat)
  chat.ask("Why is Kotak's fee different?")
end

Then("the request went to Anthropic with the key of Demo Capital") do
  expect(@jv_anthropic_key).to eq("test-anthropic-key")
end

Then("the request asked for high effort and thinking") do
  body = @jv_anthropic_body
  expect(body).to be_present
  expect(body.dig("output_config", "effort")).to eq("high")
  expect(body.dig("thinking", "type")).to eq("adaptive")
end

Then("the request carried no temperature") { expect(@jv_anthropic_body).not_to have_key("temperature") }

Then("the request for the model {string} carried no effort and no thinking") do |_model|
  expect(@jv_anthropic_body.to_json).not_to match(/"effort"|"thinking"/)
end

# ── The panel in a browser ──

Then("the panel shows a Deep dive card in the state {string}") do |state|
  expect(page).to have_css("#{JARVIS_PANEL} .jv-deep[data-state='#{state}']", wait: 15)
end

When("Meera clicks Dig deeper in the panel") do
  within("#{JARVIS_PANEL} .jv-deep") { click_button("Dig deeper") }
end

When("Meera clicks Cancel in the panel") do
  within("#{JARVIS_PANEL} .jv-deep") { click_button("Cancel") }
end

Then("the panel card says {string}") do |text|
  expect(find("#{JARVIS_PANEL} .jv-deep")).to have_text(text)
end

Then("the panel shows a guide card with the link {string}") do |label|
  expect(page).to have_css("#{JARVIS_PANEL} .jv-guide", wait: 15)
  expect(find("#{JARVIS_PANEL} .jv-guide")).to have_link(label)
end

# Review (2026-12-18): the model is told whether the card shows numbered steps or a paragraph, so it never claims steps it can't see
Then("the model is told what the guide card shows") do
  on_screen = @jarvis_json.dig("for_model", "data", "on_screen")
  card_has_steps = Nokogiri::HTML5.fragment(@jarvis_json["screen_html"].to_s).css("ol li").any?
  expect(on_screen).to eq(card_has_steps ? "numbered steps from the first passage" : "a paragraph from the first passage, no steps")
end

# ── The deep answers page (H331, X335) ──

Given("Meera has a finished deep answer {string} on {string}") do |question, model|
  @dp_page_run = jv_make_run(status: "done", question: question, model: model, started_at: 40.seconds.ago)
  @dp_page_run.update!(spoken_text: "The call is not collected because no remittances were issued.",
                       key_points: [{ "text" => "No remittances were issued for the call.", "calls" => [] }])
end

Given("Meera has a deep answer {string} still running") do |question|
  jv_make_run(status: "running", question: question, model: "gemini-3.8-flash", started_at: 5.seconds.ago)
end

Given("{string} of Demo Capital has a finished deep answer {string}") do |full_name, question|
  other = jarvis_user(full_name, "Demo Capital")
  session = begin
    JarvisSession.create!(user: other, entity_id: other.entity_id, status: "ended", expires_at: 1.minute.ago)
  rescue StandardError
    jv_session
  end
  @dp_other_run = JarvisDeepRun.create!(entity_id: other.entity_id, user_id: other.id, jarvis_session: session, turn_seq: 1, question: question,
                                        question_type: "C", route_source: "rules", model: "gemini-3.8-flash", request_id: SecureRandom.uuid,
                                        status: "done", finished_at: Time.current)
end

# A browser visit: earlier steps leave the driver asking for JSON (jarvis_request)
When("Meera opens the deep answers page") do
  page.driver.header("Accept", "text/html")
  visit(jarvis_deep_runs_path)
end

Then("the deep answers page lists {string} as {string} on {string}") do |question, status, model|
  row = find("#jarvis_deep_runs tr", text: question)
  expect(row).to have_text(status)
  expect(row).to have_text(model)
end

Then("the deep answers page does not list {string}") { |question| expect(page).to have_no_text(question) }

When("Meera opens the deep answer {string} from the page") { |question| click_link(question) }

Then("the page shows the deep answer's card") do
  expect(page).to have_css("#jarvis_deep_run_page")
  expect(page).to have_text("No remittances were issued for the call.")
end

Then("the panel still asks for the ready answers as JSON") do
  page.driver.header("Accept", "application/json")
  visit(jarvis_deep_runs_path)
  expect(JSON.parse(page.body)).to include("count", "html")
ensure
  page.driver.header("Accept", "text/html")
end

Then("Meera cannot open Arjun's deep answer page") do
  page.driver.header("Accept", "text/html")
  visit(jarvis_deep_run_path(@dp_other_run))
  expect(page).to have_no_text("Why did Arjun's call slip?")
  expect(page.status_code).to eq(404)
end

# For H331: the card is drawn, not printed as escaped markup
Then("the deep answer's card is drawn as HTML") do
  expect(page).to have_css("#jarvis_deep_run_page .card")
  expect(page.body).not_to include("&lt;div")
end
