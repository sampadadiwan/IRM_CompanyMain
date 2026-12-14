# Shared setup for the showcase's Slack event scenarios: subscribe, a call on Showcase Fund I, its
# remittances, and the newest simulated Slack message (integration-showcase M1).
module ShowcaseSlackEvents
  module_function

  def subscribe!(connection, key)
    connection.update!(subscribed_events: (connection.subscribed_events_list | [key]))
  end

  # A call by upload (no generated remittances, no notices); its number keeps names unique per run
  def create_call!(showcase, user, approved: false)
    fund = showcase.fund
    number = CapitalCall.where(fund_id: fund.id).count + 1
    call = CapitalCall.new(entity_id: fund.entity_id, fund:, name: "Showcase Call #{number}", call_basis: "Upload",
                           call_date: Time.zone.today, due_date: Time.zone.today + 3.weeks, fund_closes: ["All"],
                           call_amount_cents: 20 * 1_000_000_00, approved:, approved_by_user: (user if approved),
                           send_call_notice_flag: false, notes: "Showcase")
    call.save!(validate: false)
    call
  end

  # One Pending remittance per showcase commitment, 10% of the commitment. Saved through the model so its
  # totals (called, paid) reach the commitment as in the app (counter_culture); the row checks of the
  # remittance services aren't needed for a demo call.
  def create_remittances!(call)
    commitments = CapitalCommitment.where(fund_id: call.fund_id).includes(:investor).to_a
    commitments.each do |commitment|
      CapitalRemittance.new(entity_id: call.entity_id, fund_id: call.fund_id, capital_call: call, capital_commitment: commitment,
                            investor: commitment.investor, investor_name: commitment.investor.investor_name, status: "Pending",
                            verified: true, call_amount_cents: (commitment.orig_folio_committed_amount_cents.to_d / 10).round,
                            collected_amount_cents: 0).save!(validate: false)
    end
    commitments.size
  end

  # The delivery job normally runs in the background (Sidekiq); the showcase runs that same job now so
  # the result shows in the next step. A background copy that starts later finds the entry finished.
  def deliver!(connection, run_id, scenario)
    run = connection.integration_sync_runs.find(run_id)
    IntegrationDeliveryJob.perform_now(run.id) unless run.terminal?
    run.reload
    scenario.send(:check!, run.status == "succeeded", expected: "Delivered", got: [run.display_status, run.error_message].compact.join(": "))
    IntegrationShowcaseScenario::Result.of(caphive: "IntegrationDeliveryJob: Delivered after #{run.attempts} attempt(s)")
  end

  def new_message(connection, since_id)
    connection.integration_simulated_records.live.of_type("Message").where(id: (since_id.to_i + 1)..).order(:id).last
  end
end
