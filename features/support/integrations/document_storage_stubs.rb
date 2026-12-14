# frozen_string_literal: true

# document-storage-sync: region app credentials for the storage connectors in @integration_stubs scenarios (real sign-in
# hosts are stubbed by the steps), and the upload thresholds a scenario may lower to exercise resumable uploads.
module DocumentStorageStubs
  CREDENTIALS = { client_id: "test-storage-client", client_secret: "test-storage-secret" }.freeze
  PROVIDERS = [SharepointProvider, GoogleDriveProvider, BoxProvider].freeze
  THRESHOLDS = { SharepointClient => [4.megabytes, 10 * 320.kilobytes], GoogleDriveClient => [5.megabytes, 16 * 256.kilobytes],
                 BoxClient => [50.megabytes, 8.megabytes] }.freeze

  def self.reset!
    THRESHOLDS.each do |client, (simple, chunk)|
      client.simple_upload_max = simple
      client.chunk_size = chunk
    end
  end
end

Around("@integration_stubs") do |_scenario, block|
  DocumentStorageStubs::PROVIDERS.each { |provider| provider.test_credentials = DocumentStorageStubs::CREDENTIALS }
  block.call
ensure
  DocumentStorageStubs::PROVIDERS.each { |provider| provider.test_credentials = nil }
  DocumentStorageStubs.reset!
end
