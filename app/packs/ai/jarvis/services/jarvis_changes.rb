# frozen_string_literal: true

# May Jarvis make changes at this firm? CapHive's switch (Admin > Entities, "Jarvis changes allowed"), under the one for all of Jarvis.
# Off, Jarvis still answers questions, but it can't suggest a plan, propose a distribution change or draft an Outbox reminder, and a card
# already on screen can't be approved. The one place this is decided: the policies, the tool list and the instruction all ask here.
module JarvisChanges
  module_function

  # @param entity [Entity, nil]
  def on?(entity)
    return false unless entity&.permissions&.enable_jarvis?

    # A firm with no settings row has the column's default: on
    entity.entity_setting.nil? || entity.entity_setting.jarvis_changes_allowed?
  end
end
