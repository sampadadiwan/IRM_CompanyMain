# A custom field whose value is posted with the form but never shown on it (e.g. a default or a value
# set by code/import that the person filling the form should not see or touch).
class AddHiddenToFormCustomFields < ActiveRecord::Migration[8.1]
  def change
    add_column :form_custom_fields, :hidden, :boolean, default: false, null: false
  end
end
