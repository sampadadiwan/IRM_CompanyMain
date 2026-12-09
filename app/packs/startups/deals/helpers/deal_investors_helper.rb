module DealInvestorsHelper
  STATUS_BADGE_MAP = { "Active" => "bg-success", "Pending" => "bg-warning", "Declined" => "bg-danger" }.freeze
  def status_badge(deal_investor)
    STATUS_BADGE_MAP[deal_investor.status]
  end

  def message_badge(message_count)
    message_count.positive? ? "bg-success" : "bg-info"
  end

  def severity_color(_deal_investor)
    "#ADD8E6"
  end

  # Status badge colours for the stakeholder page's Deals tab: the same grouping the deals grid uses
  # (deals_list_ag_grid_controller.js status cellRenderer), in the subtle badge style. A firm's own
  # statuses that are not listed fall back to secondary.
  STAKEHOLDER_DEAL_STATUS_BADGES = {
    "Active" => %w[success ti-circle-check], "Committed" => %w[success ti-circle-check],
    "Complete" => %w[success ti-circle-check],
    "Pending" => %w[warning ti-progress], "Interested" => %w[warning ti-progress],
    "In Progress" => %w[warning ti-progress],
    "Declined" => %w[danger ti-circle-x]
  }.freeze

  def stakeholder_deal_status_badge(deal_investor)
    return "" if deal_investor.status.blank?

    # Look up the colour + icon, defaulting to grey for statuses the grid does not colour either
    colour, icon = STAKEHOLDER_DEAL_STATUS_BADGES.fetch(deal_investor.status, %w[secondary ti-point])
    tag.span(class: "badge bg-#{colour}-subtle text-#{colour} ms-2") do
      safe_join([tag.i(class: "ti #{icon} me-1", 'aria-hidden': true), deal_investor.status])
    end
  end

  # The deal investor's steps as step-rail entries ({ activity:, status: }), status being a
  # JourneyHelper::JOURNEY_STEP_VIEWS key so the capital-call journey's rail styles draw them.
  #
  # The current step is the investor's Incomplete copy of the template deal_investor.deal_activity_id
  # points at (CompleteDealActivity matches the same way). An investor whose steps are all done is
  # parked on the last, Complete, step (ImportDealInvestor#assign_current_step), so it gets no current
  # step and every pill reads done or skipped.
  #
  # Reads the preloaded deal_activities (ordered by sequence), so it issues no query.
  def stakeholder_deal_steps(deal_investor)
    activities = deal_investor.deal_activities.to_a
    current = activities.find { |a| a.Incomplete? && a.template_id == deal_investor.deal_activity_id }

    activities.map do |activity|
      # Complete → tick, Skip → struck-through slash, the pointer → blue dot, the rest → empty ring
      status = if activity.Complete? then "passed"
               elsif activity.Skip? then "na"
               elsif activity.equal?(current) then "current"
               else "not_yet"
               end
      { activity:, status: }
    end
  end

  # Tooltip for one pill: the step's title and what state it is in, with its due date while open
  def stakeholder_deal_step_tooltip(step)
    activity = step[:activity]
    due = activity.by_date.present? ? ", due by #{l(activity.by_date)}" : ""
    state = case step[:status]
            when "passed" then "Done"
            when "na" then "Skipped"
            when "current" then "Current step#{due}"
            else "Not started#{due}"
            end
    "#{activity.title}: #{state}"
  end
end
