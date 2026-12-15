# frozen_string_literal: true

# MCP tool: why a feeder fund's figure differs from the same figure over its folios in the master fund
# (AllocationReview::LinkedFunds). Both funds must be ones whose allocations the user may run.
class CompareFeederWithMasterTool < ApplicationMcpTool
  extend AllocationRunLookup

  ontology "compare_feeder_with_master"

  NOT_LINKED = "This fund is neither a feeder fund nor a master fund with a feeder fund"
  NO_COMMON_PERIOD = "The two funds have no finished allocation run that ends on the same day"

  def self.call(server_context:, fund_id:, name:, feeder_fund_id: nil, period_end: nil)
    user = server_context[:user]
    fund = find_fund(user, fund_id)
    return error("Fund #{fund_id} #{McpRecordLookup::NOT_FOUND}") unless fund

    feeder, choices = feeder_of(user, fund, feeder_fund_id)
    return json({ message: "This master fund has several feeder funds: call again with feeder_fund_id", which_feeder: choices }) if choices
    return error(NOT_LINKED) unless feeder

    feeder_run, master_run = runs_of_same_day(user, feeder, period_end)
    return error(NO_COMMON_PERIOD) unless feeder_run && master_run

    json(AllocationReview::LinkedFunds.new(user, feeder_run, master_run, name:).call)
  rescue Date::Error
    error("period_end must be a date as YYYY-MM-DD")
  end

  # @return [Array(Fund, nil), Array(nil, Array<Hash>), nil] the feeder, or the feeders to choose from
  def self.feeder_of(user, fund, feeder_fund_id)
    return [fund, nil] if fund.master_fund_id

    feeders = fund.feeder_funds.to_a.select { |feeder| find_fund(user, feeder.id) }
    feeders = feeders.select { |feeder| feeder.id == feeder_fund_id.to_i } if feeder_fund_id.present?
    feeders.many? ? [nil, feeders.map { |feeder| { feeder_fund_id: feeder.id, name: feeder.name } }] : [feeders.first, nil]
  end

  # The latest day on which a finished run of both funds ended, or the day asked for. allocation_runs_for leaves out
  # a fund whose allocations the user may not see.
  # @return [Array(AllocationRun, AllocationRun), nil]
  def self.runs_of_same_day(user, feeder, period_end)
    runs = AllocationReview::RunFacts.without_statements(McpRecordLookup.allocation_runs_for(user).successful.where(run_allocations: true))
    of_feeder = runs.where(fund_id: feeder.id)
    of_master = runs.where(fund_id: feeder.master_fund_id)
    day = period_end.present? ? Date.iso8601(period_end.to_s) : (of_feeder.distinct.pluck(:end_date) & of_master.distinct.pluck(:end_date)).max
    return unless day

    feeders = of_feeder.where(end_date: day).order(id: :desc).to_a
    masters = of_master.where(end_date: day).order(id: :desc).to_a
    # Two runs of the same period when there are any; a longer one otherwise
    feeder_run = feeders.find { |run| masters.any? { |other| other.start_date == run.start_date } } || feeders.first
    [feeder_run, masters.find { |run| run.start_date == feeder_run&.start_date } || masters.first]
  end
end
