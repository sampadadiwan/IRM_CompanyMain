# Prepares a firm's showcase in the background (integration-showcase, card ①): seeding 20 commitments
# through the normal services takes a few seconds, too long for a request.
class IntegrationShowcasePrepareJob < ApplicationJob
  queue_as :default

  def perform(entity_id, user_id = nil)
    entity = Entity.find(entity_id)
    IntegrationShowcaseSeed.new(entity:, actor: User.find_by(id: user_id)).call
  end
end
