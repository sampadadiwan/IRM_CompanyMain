# frozen_string_literal: true

# What the actions on a capital call share: finding it in the user's own scope (or as what an earlier step makes), and the words around it
class JarvisCallAction < JarvisAction
  include WorkflowChecks::CapitalCall::Support

  CALL = Field.new(name: "capital_call_id", type: "id", label: "Capital call", about: "the call's id from list_capital_calls, or \"step 1\" when that step creates it", required: true)
  READ_FIRST = "The notices must be read and approved on screen first, so this belongs in a second plan, once that is done."
  KEYS_THAT_MAKE_NOTICES = %w[generate_call_notices].freeze

  def subject = "CapitalCall:#{inputs['capital_call_id']}"

  private

  def call = defined?(@call) ? @call : (@call = find_record("capital_call_id", CapitalCall))

  def promised_call? = promised?("capital_call_id")

  def call_problem
    return "That capital call was not found, or you can't open it." unless call
    # Open-ended funds: made, approved and priced by the dealing date
    return "That call was made by a dealing date, so it is managed on the dealing date's page." if call.skip_journey?

    "You don't have edit access to #{call.fund.name}." unless policy_allows?(call, :update?)
  end

  def name = "#{call.name} (#{call.fund.name})"

  def call_source = source(call.name, promised_call? ? "made by step #{self.class.step_number(inputs['capital_call_id'])}" : LOOKED_UP)

  # The card would show the call as it was, and a new call date also makes this person its preparer
  def changed_in_plan
    step = earlier_change("update_capital_call") { |action| action.inputs["capital_call_id"] == inputs["capital_call_id"] }
    "Step #{step} changes #{call.name}, so this belongs in a second plan, once the change is made." if step
  end

  # Its journey can email colleagues when a step is done or undone. A call this plan makes has none yet
  def on_journey? = !promised_call? && call.workflow_instances.exists?

  # What every card about the call says of it
  def details = { "name" => call.name, "due" => call.due_date.to_s, "dated" => call.call_date.to_s, "notices" => call.send_call_notice_flag }

  # Amounts are worked out in the background after a call is made
  def amounts_missing? = !promised_call? && call.call_basis != "Upload" && call.missing_remittance_commitments.exists?

  def unread_notices = promised_call? ? 0 : generated_notices(call).where(approved: false).count

  # Notices are read by a person between being made and the call being approved, so one approval can't cover both (the stop point, E5)
  def notices_made_in_plan? = earlier_step?("capital_call_id", *KEYS_THAT_MAKE_NOTICES)
end
