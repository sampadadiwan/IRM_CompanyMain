# frozen_string_literal: true

# Steps for features/ops/document_store.feature. The committed .env files and config/regions.yml are read as they are.

Given("the settings of {string}") do |environment|
  @store_env = Dotenv.parse(Rails.root.join(".env.#{environment}"), overwrite: true)
  @store_rails_env = environment.split(".").first
  @store_config = YAML.safe_load_file(AppRegion::CONFIG)
  @store_entry = @store_config.fetch(environment)
  @store_site = ->(region) { AppRegion.site(env: @store_env, rails_env: @store_rails_env, region: region, config: @store_config) }
  @store_choose = ->(region) { DocumentStore.choose(site: @store_site.call(region), env: @store_env) }
end

Given("the recovery region is {string}") do |state|
  recovery = @store_entry["regions"].keys.without(@store_entry["home"]).sole
  @store_entry["regions"][recovery]["ready"] = state == "ready"
end

When("a server starts in its live region") { @store_choice = @store_choose.call(@store_entry["home"]) }

When("a server starts in {string}") { |region| @store_choice = @store_choose.call(region) }

When("a production process without RAILS_ENV starts in {string}") do |region|
  # Only inside this block: clean-up after the scenario must see the real test environment
  RSpec::Mocks.with_temporary_scope do
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("RAILS_ENV", nil).and_return(nil)
    allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
    @store_choice = DocumentStore.choose(site: AppRegion.site(env: @store_env, region: region, config: @store_config), env: @store_env)
  end
end

Then("its documents and uploads use the bucket and region from .env") do
  today = DocumentStore::Bucket.new(name: @store_env.fetch("AWS_S3_BUCKET"), region: @store_env.fetch("AWS_S3_REGION"))
  expect([@store_choice.documents, @store_choice.uploads]).to eq([today, today])
end

Then("documents are in {string} and uploads go to {string}") do |documents, uploads|
  expect([@store_choice.documents.name, @store_choice.uploads.name]).to eq([documents, uploads])
end

Then("the region check is {string}") { |status| expect(DocumentStore.grade(@store_choice).status.to_s).to eq(status) }

Then("starting a server in {string} fails with {string}") do |region, text|
  expect { @store_choose.call(region) }.to raise_error(AppRegion::Unknown, /#{text}/)
end

Given("a machine made by {string} whose region file is {string}") do |maker, file|
  @store_box = Pathname(Dir.mktmpdir("document_store"))
  @store_box.join("vendor").write("#{maker}\n")
  @store_box.join("region.json").write(file == "damaged" ? "{" : { v1: { region: file } }.to_json) unless file == "missing"
  # No AWS service answers in a test
  allow(AppRegion).to receive(:region_from_metadata).and_return(nil)
end

Then("its region is {string}") do |expected|
  read = -> { AppRegion.server_region(vendor_file: @store_box.join("vendor").to_s, region_file: @store_box.join("region.json").to_s) }
  expected == "an error" ? expect(&read).to(raise_error(AppRegion::Unknown)) : expect(read.call || "none").to(eq(expected))
end

Then("this test run uses the bucket from .env") do
  expect(DocumentStore.current.documents.name).to eq(ENV.fetch("AWS_S3_BUCKET"))
end

After { @store_box&.rmtree }
