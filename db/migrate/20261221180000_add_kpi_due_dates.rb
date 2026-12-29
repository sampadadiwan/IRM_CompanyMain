# frozen_string_literal: true

# When a portfolio company's KPI figures are due (docs/modules/ai/jarvis/kpi_reasons_and_due_dates_design.md, part 2)
class AddKpiDueDates < ActiveRecord::Migration[8.1]
  def change
    # Days after the period ends. Blank: the firm does not use due dates, and nothing is ever called late
    add_column :entity_settings, :kpi_days_to_report, :integer
    # Fixed when the report is asked for, so that changing the setting later does not rewrite the past
    add_column :kpi_reports, :due_on, :date
  end
end
