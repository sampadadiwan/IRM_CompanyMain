# Prepares a firm's showcase in the background (integration-showcase, card ①): seeding 20 commitments
# through the normal services takes a few seconds, too long for a request.
class IntegrationShowcasePrepareJob < ApplicationJob
  queue_as :default

  def perform(entity_id, user_id = nil)
    entity = Entity.find(entity_id)
    # One Prepare per firm at a time (a double click, or a retry while one is still running)
    key = "integrations:showcase_prepare:#{entity_id}"
    claimed = Sidekiq.redis { |r| r.call("SET", key, "1", "NX", "EX", 900) } == "OK"
    return unless claimed

    prepare(entity, user_id)
  ensure
    Sidekiq.redis { |r| r.call("DEL", key) } if claimed # only the run that holds the claim releases it
  end

  private

  def prepare(entity, user_id)
    # The seed creates funds, investors and commitments, which update search indexes; background
    # work has no request strategy, so it needs its own (as BulkActionJob does)
    Chewy.strategy(:sidekiq) do
      IntegrationShowcaseSeed.new(entity:, actor: User.find_by(id: user_id)).call
    end
  end
end
