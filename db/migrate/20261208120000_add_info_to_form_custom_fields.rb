# A custom field's "Additional information" becomes a plain text column instead of ActionText rich text.
#
# Why: the custom form editor started one Trix editor per field, and on large KYC forms (236+ fields) that froze the
# browser for ~50 s on load. Nobody used the formatting — every real value is a plain sentence shown in a tooltip.
#
# The old action_text_rich_texts rows (record_type FormCustomField, name info) are left untouched, so this migration
# is reversible and nothing is lost; deleting them is a separate, later clean-up.
class AddInfoToFormCustomFields < ActiveRecord::Migration[8.1]
  # A bare model on the table, so the copy runs without the app model's callbacks and validations
  class MigrationFormCustomField < ApplicationRecord
    self.table_name = "form_custom_fields"
  end

  def up
    add_column :form_custom_fields, :info, :text,
               comment: "Additional information shown as a tooltip beside the field's label (plain text; was ActionText)"
    MigrationFormCustomField.reset_column_information

    # Copy each stored rich text value across as plain text (lists become "1. …" lines). Blank ones are skipped:
    # most rows are empty, written whenever a form with an empty editor was saved
    ActionText::RichText.where(record_type: "FormCustomField", name: "info").find_each do |rich_text|
      text = rich_text.body&.to_plain_text.to_s.strip
      next if text.empty?

      MigrationFormCustomField.where(id: rich_text.record_id).update_all(info: text)
    end
  end

  def down
    # The ActionText rows were never changed, so dropping the column restores the old state
    remove_column :form_custom_fields, :info
  end
end
