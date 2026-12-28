# Regulatory fields were created read only, which used to mean "hidden from investors" and left fund staff able to fill
# them in. Read only now locks the input for everyone, so nobody could fill a SEBI (etc) field: unlock the saved rows.
class UnlockRegulatoryCustomFields < ActiveRecord::Migration[8.1]
  def up
    # reg_env marks a regulatory field (FormCustomField.regulatory); other read only fields stay locked
    execute <<~SQL.squish
      UPDATE form_custom_fields SET read_only = FALSE
      WHERE read_only = TRUE AND reg_env IS NOT NULL AND reg_env <> ''
    SQL
  end

  # The old flag only meant something under the old behaviour: nothing to restore
  def down; end
end
