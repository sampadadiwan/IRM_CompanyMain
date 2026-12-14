# The KRA agency (NDML, CDSL or CAMS) Digio fetches an entity's KRA records through - sent as service_provider on
# every KRA lookup. Required to turn KRA on for an entity.
class AddKraServiceProviderToEntitySettings < ActiveRecord::Migration[8.1]
  def change
    add_column :entity_settings, :kra_service_provider, :string, limit: 10
  end
end
