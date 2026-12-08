# Steps for features/misc/ckyc_key_vault.feature: CkycKeyVault in a throwaway repo root with its own key
require Rails.root.join("lib/tasks/support/ckyc_key_vault").to_s

module CkycKeyVaultSteps
  def vault_root = @vault_root ||= Dir.mktmpdir("ckyc-vault")
  def vault(fund) = CkycKeyVault.new(env_name: "staging.in", fund:, root: vault_root)

  def host_tar(files)
    io = StringIO.new("".b)
    Gem::Package::TarWriter.new(io) do |tar|
      files.each { |name, content| tar.add_file_simple(name, 0o644, content.bytesize) { |f| f.write(content) } }
    end
    io.rewind
    io
  end

  def fake_host_files
    %w[encryption signing mtls].to_h { |k| ["ckyc2-keys/#{k}_private_key.pem", "-----BEGIN PRIVATE KEY-----\n#{k}-#{SecureRandom.hex(8)}\n-----END PRIVATE KEY-----\n"] }
                               .merge("ckyc2-keys/mtls_certificate.crt" => "-----BEGIN CERTIFICATE-----\nmtls\n-----END CERTIFICATE-----\n",
                                      "jwt-keys/private.pem" => "jwt-#{SecureRandom.hex(4)}\n",
                                      "ckyc-properties.yml" => "ckyc-v2-config:\n  default-credential:\n    consumer-secret: s3cr3t-#{SecureRandom.hex(4)}\n")
  end
end
World(CkycKeyVaultSteps)

Before("@ckyc-http") do
  @vault_root = nil
end

After("@ckyc-http") do
  FileUtils.rm_rf(@vault_root) if @vault_root
end

Given("a fund's CKYC files from the host for {string}") do |_fund|
  FileUtils.mkdir_p(File.join(vault_root, "config/credentials"))
  File.write(File.join(vault_root, "config/credentials/staging.in.key"), ActiveSupport::EncryptedConfiguration.generate_key)
  @host_files = fake_host_files
end

Given("a fund's CKYC files from the host for {string} without {string}") do |fund, name|
  step %(a fund's CKYC files from the host for "#{fund}")
  @host_files.delete(name)
end

Given("a fund's CKYC files from the host for {string} plus {string}") do |fund, name|
  step %(a fund's CKYC files from the host for "#{fund}")
  @host_files[name] = "data\n"
end

When("the keys of {string} are backed up for {string}") do |fund, _env|
  @backup_error = nil
  vault(fund).backup(host_tar(@host_files))
rescue CkycKeyVault::Error => e
  @backup_error = e.message
end

Then("the backup file of {string} is encrypted") do |fund|
  raw = File.binread(vault(fund).path)
  secrets = @host_files.values.flat_map { |content| content.lines.map(&:strip).grep(/\h{8}/) }
  expect(secrets.size).to be >= 5
  secrets.each { |secret| expect(raw).not_to include(secret) }
  expect(raw).not_to include("consumer-secret")
end

Then("restoring {string} gives back the same files, readable by the owner only") do |fund|
  out = StringIO.new("".b)
  vault(fund).restore(out)
  out.rewind
  restored = {}
  Gem::Package::TarReader.new(out) do |tar|
    tar.each do |entry|
      next unless entry.file?

      expect(entry.header.mode & 0o077).to eq(0)
      restored[entry.full_name] = entry.read
    end
  end
  expect(restored).to eq(@host_files.sort.to_h)
end

Then("the backup is refused with {string}") do |text|
  expect(@backup_error).to include(text)
  expect(File).not_to exist(vault("testbank").path)
end

When("the staging.in key is replaced by another key") do
  File.write(File.join(vault_root, "config/credentials/staging.in.key"), ActiveSupport::EncryptedConfiguration.generate_key)
end

Then("showing the backup of {string} fails") do |fund|
  expect { vault(fund).show }.to raise_error(ActiveSupport::MessageEncryptor::InvalidMessage)
end

Given("a fund's CKYC 1.0 keystore from the host for {string}") do |fund|
  step %(a fund's CKYC files from the host for "#{fund}")
  @host_files = { "ckyc-keys/private_key.jks" => ("\xFE\xED\xFE\xED".b + SecureRandom.random_bytes(2048)),
                  "ckyc-keys/#{fund}_public_key.cer" => "-----BEGIN CERTIFICATE-----\n#{fund}\n-----END CERTIFICATE-----\n" }
end

Given("a fund's CKYC 1.0 keystore from the host for {string} without {string}") do |fund, name|
  step %(a fund's CKYC 1.0 keystore from the host for "#{fund}")
  @host_files.delete(name)
end

Then("the backup of {string} does not hold the keystore in the clear") do |fund|
  raw = File.binread(vault(fund).path)
  keystore = @host_files["ckyc-keys/private_key.jks"]
  expect(raw).not_to include(keystore[4, 32])
  expect(raw).not_to include(Base64.strict_encode64(keystore)[0, 40])
end
