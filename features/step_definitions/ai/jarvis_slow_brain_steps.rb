# frozen_string_literal: true

# Steps for the Jarvis slow brain features (openspec/changes/add-jarvis-slow-brain). Phase 1: the gold set, run through the real rake
# tasks against a temporary copy of the item folder, so no scenario ever writes into config/jarvis/gold/items.
# Phases 2 and 3 steps (routing, deep runs) are below. No model is ever called: the classifier and every deep answer are stubs.
module JarvisSlowBrainSteps
  SEED_IDS = (1..30).map { |n| format("G%02d", n) }.freeze

  # Runs one task of lib/tasks/jarvis_gold.rake; returns [stdout, stderr, exit status or nil]
  def gold_rake(task, env = {})
    app = Rake::Application.new
    previous = Rake.application
    Rake.application = app
    Rake::Task.define_task(:environment)
    load Rails.root.join("lib/tasks/jarvis_gold.rake")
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
    $stdout, $stderr = saved[0], saved[1]
    env.each_key { |key| saved[2].key?(key) ? ENV[key] = saved[2][key] : ENV.delete(key) }
    Rake.application = previous
  end

  # A temporary item folder holding copies of the named seed items; the loader reads and the importer writes only there
  def gold_folder(ids)
    @gold_dir = Dir.mktmpdir("jarvis_gold")
    ids.each { |id| FileUtils.cp(JarvisGold::Item::DIR.join("#{id}.yml"), @gold_dir) }
    JarvisGold::Item.dir = @gold_dir
  end

  def gold_set_status(id, status)
    path = File.join(@gold_dir, "#{id}.yml")
    File.write(path, File.read(path).sub(/^status: \w+/, "status: #{status}"))
  end

  def gold_csv(rows)
    path = File.join(Dir.mktmpdir("jarvis_gold_csv"), "tickets.csv")
    headers = rows.flat_map(&:keys).uniq
    File.write(path, CSV.generate { |csv| csv << headers; rows.each { |row| csv << headers.map { |h| row[h] } } })
    @gold_csv = path
  end

  GOLD_K1 = {
    "text" => "Kotak pays more because their side letter sets the rate at 2.25% from the side letter, not two. It is charged on commitment, " \
              "with a late-close adjustment of -₹25,890.41, and comes to ₹31,50,000.00, which matches the ledger.",
    "figures" => [{ "label" => "charged", "value" => "₹31,50,000.00", "verified" => true }, { "label" => "rate", "value" => "2.25%", "verified" => true },
                  { "label" => "committed", "value" => "₹56,00,00,000.00", "verified" => true },
                  { "label" => "adjustment", "value" => "-₹25,890.41", "verified" => true }],
    "tools" => ["recompute_account_entry"]
  }.freeze
end

World(JarvisSlowBrainSteps)

After do
  next unless @gold_dir

  JarvisGold::Item.dir = nil
  FileUtils.rm_rf(@gold_dir)
end

Given("the gold folder holds the 30 seed items") do
  gold_folder(JarvisSlowBrainSteps::SEED_IDS)
  # Some of the real files are drafts (their answers moved to Demo Capital 1); these scenarios need all 30 copies ready
  JarvisSlowBrainSteps::SEED_IDS.each { |id| gold_set_status(id, "ready") }
end

Given("the gold folder holds the items {string}") do |ids|
  gold_folder(ids.split(",").map(&:strip))
  # The oldest files are retired to drafts; these scenarios are about scoring, so their copies are ready
  ids.split(",").each { |id| gold_set_status(id.strip, "ready") }
end

Given("gold item {string} is a draft") do |id|
  gold_set_status(id, "draft")
end

Given("a ticket file with these rows:") do |table|
  gold_csv(table.hashes)
end

Given("a ticket file without a question column") do
  gold_csv([{ "ticket_ref" => "T-1", "channel" => "email" }])
end

When("I import the ticket file") do
  @gold_out, @gold_err, @gold_status = gold_rake("jarvis:gold:import", "FILE" => @gold_csv)
end

When("I import the ticket file for {string}") do |firm|
  @gold_out, @gold_err, @gold_status = gold_rake("jarvis:gold:import", "FILE" => @gold_csv, "ENTITY_ID" => jarvis_firm(firm).id.to_s)
end

When("I score {string} offline") do |engine|
  @gold_out, @gold_err, @gold_status = gold_rake("jarvis:gold:score", "ENGINE" => engine, "MODE" => "offline")
end

When("I score {string} offline for {string}") do |engine, firm|
  @gold_out, @gold_err, @gold_status = gold_rake("jarvis:gold:score", "ENGINE" => engine, "MODE" => "offline", "ENTITY_ID" => jarvis_firm(firm).id.to_s)
end

When("the canned draft {string} is given for item {string}") do |kind, id|
  # The rake task scores items without drafts; a draft is handed to the scorer directly, as the live runs will hand theirs
  draft = case kind
          when "K1" then JarvisSlowBrainSteps::GOLD_K1
          when "unverified" then JarvisSlowBrainSteps::GOLD_K1.merge("figures" => [{ "label" => "charged", "value" => "₹31,75,000.00", "verified" => false, "shown_verified" => true }])
          when "fund rate" then JarvisSlowBrainSteps::GOLD_K1.merge("text" => "The fund rate applies, so the fee is 2% of the commitment.")
          end
  @gold_report = JarvisGold::Scorer.call(engine: "jarvis", mode: "offline", drafts: { id => { "jarvis" => draft } })
end

When("I build the gold scenarios twice") do
  2.times { @gold_out, @gold_err, @gold_status = gold_rake("jarvis:gold:scenarios") }
end

Then("the gold output says {string}") do |text|
  expect([@gold_out, @gold_err].join("\n")).to include(text)
end

Then("the gold run was refused") do
  expect(@gold_status).to eq(1)
end

Then("the gold folder holds draft items {string} to {string}") do |first, last|
  ids = JarvisGold::Item.all.map(&:id)
  expect(ids).to include(first, last)
  expect([first, last].map { |id| JarvisGold::Item.find(id).status }.uniq).to eq(["draft"])
end

Then("the gold folder holds {int} items") do |count|
  expect(JarvisGold::Item.all.size).to eq(count)
end

Then("the gold folder holds the draft ticket item {string}") do |ref|
  expect(JarvisGold::Item.all.select { |item| item.ticket_ref == ref }.size).to eq(1)
end

Then("the gold CSV has {int} rows with the columns {string}") do |rows, columns|
  path = @gold_out[/CSV: (.+)$/, 1]
  table = CSV.read(path, headers: true)
  expect(table.size).to eq(rows)
  expect(table.headers).to include(*columns.split(", "))
end

Then("the gold report row for {string} by {string} has a score of at most {int}") do |id, engine, score|
  row = @gold_report.rows.find { |r| r["item"] == id && r["engine"] == engine }
  expect(row["score"]).to be <= score
end

Given("{string} has the gold investor {string}") do |firm, name|
  entity = jarvis_firm(firm)
  FactoryBot.create(:investor, entity: entity, investor_name: name,
                               investor_entity: FactoryBot.create(:entity, entity_type: "Investor", name: "#{name} Family"))
end

Then("the gold report row for {string} fails with {string}") do |id, note|
  row = @gold_report.rows.find { |r| r["item"] == id }
  expect(row["note"]).to include(note)
  expect(row["score"]).to eq(0)
end

Then("the gold report row for {string} lists the claim {string}") do |id, claim|
  row = @gold_report.rows.find { |r| r["item"] == id }
  expect(row["must_not"]).to include(claim)
end

Then("the gold score routes item {string} as {string} with the checklist {string}") do |id, type, playbook|
  @gold_out, = gold_rake("jarvis:gold:score", "ENGINE" => "jarvis", "MODE" => "offline")
  path = @gold_out[/CSV: (.+)$/, 1]
  row = CSV.read(path, headers: true).find { |r| r["item"] == id }
  expect([row["type"], row["playbook"]]).to eq([type, playbook])
end

Then("each of the {int} seed items has its scenario's records exactly once") do |count|
  expect(@gold_out).to include("#{count} scenarios ready")
  entity = Entity.find_by!(name: JarvisDemoSeed::FIRM)
  expect(SideLetter.where(entity_id: entity.id).count).to eq(1)
  expect(AccountEntry.where(entity_id: entity.id, name: "Management Fee Q3").count).to eq(1)
  expect(EmailBounceEvent.where(entity_id: entity.id).count).to eq(1)
  expect(CapitalRemittancePayment.where(entity_id: entity.id).count).to eq(1)
  fund_two = Fund.find_by!(entity_id: entity.id, name: "Fund II")
  expect(CapitalCall.where(fund_id: fund_two.id, name: "Call 5", approved: false).count).to eq(1)
end

Then("the gold item files are all valid and every item routes as expected") do
  items = JarvisGold::Item.all
  expect(items.size).to be >= 30
  wrong = items.reject do |item|
    page = item.page && Struct.new(:type).new(item.page[:type])
    route = JarvisRouter.call(text: item.question, page_ref: page, classifier: ->(_text) { item.type })
    route.type == item.type && route.playbook == item.playbook
  end
  expect(wrong.map(&:id)).to eq([])
end

Then("the answer {string} earns {int} for the fact {string}") do |answer, points, fact|
  expect(JarvisGold::AnswerMatch.new(answer).points(fact)).to eq(points)
end

When("the answer {string} is given for item {string}") do |answer, id|
  @gold_report = JarvisGold::Scorer.call(engine: "jarvis", drafts: { id => { "jarvis" => { "text" => answer } } })
end

When("a reader says the answer {string} for item {string} makes the claim {string}") do |answer, id, claim|
  @gold_report = JarvisGold::Scorer.call(engine: "jarvis", drafts: { id => { "jarvis" => { "text" => answer, "verdicts" => { claim => true } } } })
end

Then("the gold report row for {string} waits for a reader on {string}") do |id, claim|
  row = @gold_report.rows.find { |r| r["item"] == id }
  expect(row["to_judge"]).to include(claim)
  expect(row["must_not"]).to eq("")
end

Then("the gold CSV asks {string} in that order as {string}") do |ids, people|
  table = CSV.read(@gold_out[/CSV: (.+)$/, 1], headers: true)
  expect(table["item"]).to eq(ids.split(", "))
  expect(table["asks"]).to eq(people.split(", "))
end
