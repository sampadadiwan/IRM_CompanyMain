# The IR Dashboard rework (2026-12-09) renamed four of its widgets and removed Stuck Workflows. Saved layouts find a
# widget's partial by its name in DashboardWidget::OPS_WIDGETS and silently skip a name that is not there, so without
# this a firm's saved "My Tasks" etc. would just disappear from its IR Dashboard.
#
# Only rows of the "Ops Dashboard" (the IR Dashboard's stored name) change: the Investor and Portfolio Company
# dashboards keep their own "My Tasks", "Upcoming Events" and "Notes" widgets.
class RenameIrDashboardWidgets < ActiveRecord::Migration[8.1]
  # A bare model: no acts_as_list, validations or callbacks run on these updates
  class Widget < ActiveRecord::Base
    self.table_name = "dashboard_widgets"
  end

  DASHBOARD = "Ops Dashboard".freeze
  RENAMES = {
    "My Tasks" => "My LP Follow-ups",
    "Upcoming Events" => "Coming Up",
    "Investors No Interaction" => "Who to Contact Next",
    "Notes" => "Recent Interactions"
  }.freeze

  def up
    RENAMES.each { |from, to| rename(from, to) }
    # Stuck Workflows no longer exists on this dashboard; its saved rows would only linger in the widget list
    Widget.where(dashboard_name: DASHBOARD, widget_name: "Stuck Workflows").delete_all
  end

  # The renames are undone; deleted Stuck Workflows rows are not restored (the widget no longer exists)
  def down
    RENAMES.each { |from, to| rename(to, from) }
  end

  private

  def rename(from, to)
    rows = Widget.where(dashboard_name: DASHBOARD, widget_name: from)
    # The menu label (tags) follows the name when it was the name, in any letter case ("My tasks"); a label the firm
    # chose itself is kept
    rows.where("LOWER(tags) = ?", from.downcase).update_all(tags: to)
    # The new widgets are compact lists with no heading of their own (the old ones embedded whole pages that had
    # one), so the card title must show; display_name defaults to false
    rows.update_all(widget_name: to, display_name: true)
  end
end
