# frozen_string_literal: true

# Steps for features/ops/dr_backup_source.feature. The buckets are in memory; the listings have the
# same shape as the real ones (numbered pieces, each file closed by an end piece).
class FakeBackupBuckets
  attr_reader :down, :asked

  def initialize
    @buckets = Hash.new { |hash, role| hash[role] = {} }
    @starts = {}
    @down = []
    @asked = Hash.new(0)
  end

  # base: the full an incremental was taken against (its start position)
  def add(role, name, base: nil, damage: nil)
    @starts[name] = base
    @buckets[role][name] = pieces.tap { |objects| hurt(objects, damage) }
  end

  def as_single_objects
    @buckets.each_value { |backups| backups.transform_values! { { "backup.xbstream" => 5_000 } } }
  end

  def folders(site) = read(site).keys
  def objects(site, name) = read(site).fetch(name, {})

  # A position is just the full's name turned into a number
  def checkpoint(site, name)
    return "" if objects(site, name).key?("backup.xbstream")

    base = @starts[name]
    base ? "XBSTCK01 from_lsn = #{base[/\A[\d-]+_\d+/].delete('-_')}\n" : "to_lsn = #{name[/\A[\d-]+_\d+/].delete('-_')}\n"
  end

  private

  def read(site)
    @asked[site.role] += 1
    raise Errno::ETIMEDOUT, "connect timed out" if @down.include?(site.role)

    @buckets[site.role]
  end

  def pieces
    %w[ibdata1.zst xtrabackup_checkpoints xtrabackup_info.zst xtrabackup_logfile.zst].flat_map do |file|
      [["#{file}.#{'0' * 20}", 900], ["#{file}.#{'0' * 19}1", 700], ["#{file}.#{'0' * 19}2", 14 + file.size]]
    end.to_h
  end

  def hurt(objects, damage)
    case damage
    when "has not sent its last files" then objects.delete_if { |key, _| key.start_with?("xtrabackup_") }
    when "has a piece missing" then objects.delete("ibdata1.zst.#{'0' * 19}1")
    when "has a file cut short" then objects.delete("ibdata1.zst.#{'0' * 19}2")
    end
  end
end

DR_SOURCE_ENV = {
  "production" => { "AWS_S3_BUCKET" => "docs.live", "AWS_S3_REGION" => "ap-south-1", "AWS_S3_BUCKET_REPLICA" => "docs.copy",
                    "AWS_S3_BUCKET_REPLICA_XTRA" => "docs.live-backup-xtra-copy", "AWS_S3_REPLICA_REGION" => "ap-south-2" },
  "staging" => { "AWS_S3_BUCKET" => "docs.staging", "AWS_S3_REGION" => "ap-south-1", "AWS_S3_BUCKET_REPLICA" => "docs.staging",
                 "AWS_S3_REPLICA_REGION" => "ap-south-1" }
}.freeze

Given("a full backup {string} in both regions") do |name|
  @backup_buckets = FakeBackupBuckets.new
  @backup_full = name
  %w[primary recovery].each { |role| @backup_buckets.add(role, name) }
end

Given(/^an incremental "([^"]+)" on it in (both regions|the primary region|the recovery region)(?: that (.+))?$/) do |name, where, damage|
  roles = where == "both regions" ? %w[primary recovery] : [where[/primary|recovery/]]
  roles.each { |role| @backup_buckets.add(role, name, base: @backup_full, damage: damage) }
end

Given("the full {string} has a piece missing in both regions") do |name|
  %w[primary recovery].each { |role| @backup_buckets.add(role, name, damage: "has a piece missing") }
end

Given(/^a later full "([^"]+)" that (.+)$/) do |name, state|
  @later_full = name
  %w[primary recovery].each { |role| @backup_buckets.add(role, name, damage: state) } unless state == "is missing altogether"
end

Given("an incremental {string} on the later full in both regions") do |name|
  %w[primary recovery].each { |role| @backup_buckets.add(role, name, base: @later_full) }
end

Given(/^the (primary|recovery) region does not answer$/) { |role| @backup_buckets.down << role }

Given("the backups are stored as one object each") { @backup_buckets.as_single_objects }

Given("SOURCE is {string}") { |value| @backup_source_env = { "SOURCE" => value } }

Given("the documents already point at the recovery region") do
  @backup_source_env = { "AWS_S3_BUCKET" => "docs.copy", "AWS_S3_REGION" => "ap-south-2" }
end

Then("the primary region was asked {int} time") { |times| expect(@backup_buckets.asked["primary"]).to eq(times) }

# The regions a run may read, by the real rules
def dr_source_sites(stack, run)
  env = DR_SOURCE_ENV.fetch(stack).merge(@backup_source_env || {})
  Dr::BackupSource.sites(Dr::BackupSource.mode(stack: stack, drill: run == "drill", env: env), env: env)
end

When(/^a "([^"]+)" (recovery|drill) chooses its backup$/) do |stack, run|
  @backup_choice = Dr::BackupSource.choose(dr_source_sites(stack, run), @backup_buckets)
rescue Dr::BackupSource::NothingUsable => e
  @backup_refusal = e.message
end

Then("it restores {string} on {string} from the {string} region") do |incr, full, role|
  expect(@backup_refusal).to be_nil
  expect([@backup_choice.incr, @backup_choice.full, @backup_choice.site.role]).to eq([incr, full, role])
end

Then("it explains {string}") { |text| expect(@backup_choice.notes.join("\n")).to include(text) }

Then("it stops, saying {string}") do |text|
  expect(@backup_choice).to be_nil
  expect(@backup_refusal).to include(text)
end

Then(/^a "([^"]+)" (recovery|drill) reads "([^"]+)"$/) do |stack, run, roles|
  expect(dr_source_sites(stack, run).map(&:role).join(",")).to eq(roles)
end

Then(/^a "([^"]+)" (recovery|drill) is refused, saying "([^"]+)"$/) do |stack, run, text|
  expect { dr_source_sites(stack, run) }.to raise_error(ArgumentError, /#{Regexp.escape(text)}/)
end
