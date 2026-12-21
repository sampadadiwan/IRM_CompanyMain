# frozen_string_literal: true

# When a KPI report was sent back to the company for correction (KpiReport.owed): the figures it holds from before are not an answer
class AddReopenedAtToKpiReports < ActiveRecord::Migration[8.1]
  def change
    # Blank: never sent back, or sent back before this was recorded. Those reports behave as they did
    add_column :kpi_reports, :reopened_at, :datetime
  end
end
