# Business events for integrations are attached to the business models from outside, so funds code
# never references integrations (openspec/changes/integration-connections D5).
Rails.application.config.to_prepare do
  IntegrationEventObserver.attach!
  IntegrationDocumentEvents.attach! # document-storage-sync ③
end
