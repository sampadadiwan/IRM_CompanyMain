# integration-field-mapping D1: which CapHive field goes to which field in the other system, per connection
class CreateIntegrationFieldMappings < ActiveRecord::Migration[8.1]
  def change
    create_table :integration_field_mappings do |t|
      t.references :entity, null: false, foreign_key: true
      t.references :integration_connection, null: false, foreign_key: true, index: false
      t.string :direction, limit: 8, null: false
      t.string :caphive_field, limit: 40, null: false
      t.string :external_field, limit: 80
      t.string :transform, limit: 10
      t.string :fixed_value
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :integration_field_mappings, %i[integration_connection_id direction caphive_field], unique: true,
                                                                                                  name: "idx_integration_field_mappings_field"
  end
end
