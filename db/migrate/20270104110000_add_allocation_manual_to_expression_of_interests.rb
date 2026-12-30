# An allocation a person set by hand, which re-running the allocation keeps
# (openspec/changes/us-spv-vehicle-and-conversion, H11). Existing rows are false, so nothing changes for them.
class AddAllocationManualToExpressionOfInterests < ActiveRecord::Migration[8.1]
  def change
    add_column :expression_of_interests, :allocation_manual, :boolean, null: false, default: false
  end
end
