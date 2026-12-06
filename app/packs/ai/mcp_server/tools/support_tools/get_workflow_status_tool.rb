# frozen_string_literal: true

# MCP tool: the workflow (journey) one record is going through and the step it is on
# (add-support-assistant, new tool 10).
class GetWorkflowStatusTool < ApplicationMcpTool
  ontology "get_workflow_status"

  def self.call(server_context:, record_type:, record_id:)
    # X44 — the record must be one the user may open
    record, message = McpRecordLookup.find(server_context[:user], record_type, record_id)
    return error(message) unless record

    instance = Pundit.policy_scope(server_context[:user], WorkflowInstance)
                     .where(workflowable_type: record.class.polymorphic_name, workflowable_id: record.id)
                     .order(created_at: :desc).first
    return json(workflow: nil, message: "No workflow is running for this #{record_type}.") unless instance

    json(workflow: instance.template_name, status: instance.status, current_step: instance.current_step_data&.dig(:name),
         current_step_since: instance.current_step_since, steps: steps(instance))
  end

  # Steps from the snapshot the instance runs on, with their last evaluated state
  def self.steps(instance)
    instance.snapshot_steps.map do |step|
      result = instance.step_result(step[:position]).to_h
      { position: step[:position].to_i, name: step[:name], state: result["status"],
        message: result["message"].to_s.truncate(200).presence }
    end
  end
end
