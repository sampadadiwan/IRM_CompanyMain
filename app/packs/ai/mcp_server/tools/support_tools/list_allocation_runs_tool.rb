# frozen_string_literal: true

# MCP tool: a fund's allocation runs (add-support-assistant, new tool 5).
class ListAllocationRunsTool < ApplicationMcpTool
  extend McpListToolSupport

  ontology "list_allocation_runs"

  # Runs of the funds the user may allocate (the screen's own rule); see McpRecordLookup.allocation_runs_for
  RUNS_THE_USER_MAY_SEE = ->(user) { McpRecordLookup.allocation_runs_for(user) }

  def self.call(server_context:, fund_ids: nil, saved_templates: false, query: {}, sort: nil, limit: nil, aggregate: nil, aggregate_field: nil,
                group_by_field: nil)
    return json(templates(server_context[:user])) if saved_templates

    same = {}
    list_response(server_context:, model: AllocationRun, fund_ids:, query:, sort:, limit:, aggregate:, aggregate_field:,
                  group_by_field:, includes: %i[fund user], base: RUNS_THE_USER_MAY_SEE, prepare: ->(runs) { same.merge!(finished_like(runs)) }) do |run|
      { id: run.id, fund: run.fund&.name, what_it_did: what_it_did(run), run_by: run.user&.full_name, start_date: run.start_date, end_date: run.end_date, status: AllocationReview::StopReason.new(run.status).words(300),
        locked: run.locked, template_name: run.template_name, tag_list: run.tag_list, created_at: run.created_at,
        finished_runs_like_this: same[like(run)].to_i, view_link: "/allocation_runs/#{run.id}" }
    end
  end

  # What is saved to be run again: names only, each list through its own policy scope
  TEMPLATES = { run_templates: AllocationRunTemplate, run_template_groups: AllocationRunTemplateGroup, fund_ratio_templates: FundRatioRunTemplate }.freeze
  MAX_TEMPLATES = 100

  def self.templates(user)
    lists = TEMPLATES.transform_values { |model| Pundit.policy_scope(user, model).unscope(:order).order(:name, :id).limit(MAX_TEMPLATES).pluck(:name) }
    { **lists, note: ("No template of any kind is saved" if lists.values.all?(&:empty?)) }.compact
  end

  STATEMENTS = "wrote the lines of the financial statements only: it changed no figure of the accounts"
  ACCOUNTS = "worked out the accounts"
  NO_FORMULAS = "ran no formulas"

  # Making the financial statements stores a run too, dated on the last day: "the quarter was run twice" is often one run and its statements
  def self.what_it_did(run)
    return NO_FORMULAS unless run.run_allocations

    run.tag_list == FundFormula::FINANCIAL_STATEMENTS_TAG ? STATEMENTS : ACCOUNTS
  end

  # Two runs do the same work only when they have the same dates, the same tags and the same kind of formulas
  LIKE = %i[fund_id start_date end_date rule_for tag_list run_allocations].freeze
  def self.like(run) = LIKE.map { |column| run.public_send(column).presence }

  # What `like` gives => how many runs like it finished, whichever of them are listed. A run that stopped is not counted
  def self.finished_like(runs)
    return {} if runs.empty?

    AllocationRun.where(fund_id: runs.map(&:fund_id).uniq, end_date: runs.map(&:end_date).uniq, status: "Success").unscope(:order).group(*LIKE).count
                 .each_with_object(Hash.new(0)) { |(key, count), sums| sums[key.map(&:presence)] += count }
  end
  private_class_method :templates, :what_it_did, :finished_like, :like
end
