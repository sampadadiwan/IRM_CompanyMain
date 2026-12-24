# Backs up each fund's CKYC 2.0 secrets from the CKYC host into an encrypted file in this repo, and restores
# them: config/ckyc_keys/<env>/<fund>.yml.enc, encrypted with config/credentials/<env>.key (the same key as
# that environment's credentials file). Without a backup, losing the host's data disk means new keys and a
# fresh CERSAI approval for every fund.
#
# What is kept, as a tar stream in and out:
# - CKYC 2.0: the fund's private keys and their certificates (api-server/ckyc2-keys/), its JWT keys
#   (api-server/jwt-keys/) and Digio's api-server/ckyc-properties.yml
# - CKYC 1.0 (restore-ckyc-1-0, docs/operations/ckyc_1_3_setup.md): the fund's keystore and certificate
#   (api-server/ckyc-keys/private_key.jks and its .cer)
#
#   ssh … 'tar -C /opt/ckyc/<fund>/api-server -cf - ckyc2-keys jwt-keys ckyc-properties.yml' \
#     | bin/rails ckyc:keys:backup ENV_NAME=staging.in FUND=<fund>
#   bin/rails ckyc:keys:restore ENV_NAME=staging.in FUND=<fund> | ssh … 'tar -C /opt/ckyc/<fund>/api-server -xpf -'
#
# Nothing is printed except file names, sizes and fingerprints. openspec/changes/archive/2026-12-24-ckyc-2-0-digio (task 9.9).
require "active_support"
require "active_support/encrypted_configuration"
require "digest"
require "rubygems/package"
require "stringio"
require "time"
require "yaml"

class CkycKeyVault
  ALLOWED = %r{\A(ckyc2-keys/[\w.-]+\.(pem|crt|cer)|ckyc-keys/[\w.-]+\.(jks|cer|pem)|jwt-keys/[\w.-]+\.pem|ckyc-properties\.yml)\z}
  REQUIRED = %w[ckyc2-keys/encryption_private_key.pem ckyc2-keys/signing_private_key.pem
                ckyc2-keys/mtls_private_key.pem ckyc-properties.yml].freeze
  REQUIRED_V1 = %w[ckyc-keys/private_key.jks].freeze
  # Keystores are binary: kept byte for byte (YAML stores them base64-encoded)
  BINARY = /\.jks\z/
  MAX_FILE_BYTES = 64 * 1024
  MAX_TAR_BYTES = 1024 * 1024

  class Error < StandardError; end

  attr_reader :env_name, :fund

  def initialize(env_name:, fund:, root: Dir.pwd)
    raise Error, "ENV_NAME must look like staging.in or production.in" unless env_name.to_s.match?(/\A[a-z]+\.[a-z]+\z/)
    raise Error, "FUND must be the fund code (lowercase letters, digits, _)" unless fund.to_s.match?(/\A[a-z0-9_]{2,20}\z/)

    @env_name = env_name
    @fund = fund
    @root = root
  end

  def path = File.join(@root, "config", "ckyc_keys", env_name, "#{fund}.yml.enc")
  def key_path = File.join(@root, "config", "credentials", "#{env_name}.key")

  # Reads a tar stream and writes the encrypted backup. Returns a summary (names, sizes, fingerprints).
  def backup(tar_io, source: nil)
    files = read_tar(tar_io)
    required = files.keys.any? { |name| name.start_with?("ckyc-keys/") } ? REQUIRED_V1 : REQUIRED
    missing = required - files.keys
    raise Error, "Not saved: the tar is missing #{missing.join(', ')}" if missing.any?

    FileUtils.mkdir_p(File.dirname(path))
    payload = { "fund" => fund, "env" => env_name, "saved_at" => Time.now.utc.iso8601, "source" => source, "files" => files }
    config.write(payload.to_yaml)
    summary(files)
  end

  # Writes the saved files to a tar stream (mode 600). Returns the summary.
  def restore(out_io)
    files = load_files
    Gem::Package::TarWriter.new(out_io) do |tar|
      files.keys.map { |name| File.dirname(name) }.uniq.reject { |dir| dir == "." }.each { |dir| tar.mkdir(dir, 0o700) }
      files.each { |name, content| tar.add_file_simple(name, 0o600, content.bytesize) { |f| f.write(content) } }
    end
    summary(files)
  end

  def show = summary(load_files)

  private

  def config
    raise Error, "No key at #{key_path}: the #{env_name} credentials key is needed" unless File.exist?(key_path)

    ActiveSupport::EncryptedConfiguration.new(config_path: path, key_path:, env_key: "CKYC_KEYS_UNUSED",
                                              raise_if_missing_key: true)
  end

  def load_files
    raise Error, "No backup at #{path}" unless File.exist?(path)

    data = YAML.safe_load(config.read)
    raise Error, "Backup is for #{data['fund']}/#{data['env']}, not #{fund}/#{env_name}" unless data["fund"] == fund && data["env"] == env_name

    data.fetch("files")
  end

  def read_tar(io)
    # TarReader seeks, and stdin from a pipe can't: read it into memory (a fund's keys are a few KB)
    data = io.read(MAX_TAR_BYTES + 1).to_s.b
    raise Error, "Not saved: the tar stream is larger than #{MAX_TAR_BYTES / 1024} KB" if data.bytesize > MAX_TAR_BYTES

    files = {}
    Gem::Package::TarReader.new(StringIO.new(data)) do |tar|
      tar.each do |entry|
        next unless entry.file?

        name = entry.full_name.delete_prefix("./")
        raise Error, "Not saved: unexpected file #{name}" unless name.match?(ALLOWED)
        raise Error, "Not saved: #{name} is larger than #{MAX_FILE_BYTES / 1024} KB" if entry.header.size > MAX_FILE_BYTES

        content = entry.read.to_s
        files[name] = name.match?(BINARY) ? content.b : content.force_encoding("UTF-8")
      end
    end
    raise Error, "Not saved: the tar stream was empty" if files.empty?

    files.sort.to_h
  end

  # Names, sizes and a short SHA-256 of each file: enough to compare with the host, nothing secret
  def summary(files)
    files.map { |name, content| format("%-45<n>s %6<s>d bytes  sha256:%<d>s", n: name, s: content.bytesize, d: Digest::SHA256.hexdigest(content)[0, 16]) }
  end
end
