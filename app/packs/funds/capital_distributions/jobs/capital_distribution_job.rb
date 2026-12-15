class CapitalDistributionJob < ApplicationJob
  # This job can generate multiple capital remittances, which cause deadlocks. Hence serial process these jobs
  queue_as :serial
  attr_accessor :payments

  # This job is idempotent and can be run multiple times for the same capital_distribution_id
  def perform(capital_distribution_id, user_id: nil)
    @payments = []
    Chewy.strategy(:sidekiq) do
      @capital_distribution = CapitalDistribution.find(capital_distribution_id)
      generate_payments(user_id:)
      # This is to ensure the gross_amount is computed correctly, after the payments have been computed
      @capital_distribution.reload.save
    end
    # Real-time journey progress: Create payments can pass now (no-op without a journey)
    # Worked examples H2 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
    @capital_distribution.journey_progress!(actor: User.find_by(id: user_id))
  end

  def generate_payments(user_id: nil)
    fund = @capital_distribution.fund
    capital_commitments = fund.capital_commitments.includes(:investor_kyc)
    @error_msg = []

    # Need to distriute the capital based on the percentage holding of the fund by the investor
    capital_commitments.each do |cc|
      # D-G2 — the share (percentage and the three amounts) comes from one method, shared with the assistant preview
      share = @capital_distribution.share_for(cc)
      percentage = share.percentage
      income_cents = share.income_cents
      cost_of_investment_cents = share.cost_of_investment_cents
      reinvestment_cents = share.reinvestment_cents

      Rails.logger.debug { "For #{cc}, Income: #{income_cents}, Cost of Investment: #{cost_of_investment_cents}, Reinvestment: #{reinvestment_cents}" }

      if CapitalDistributionPayment.exists?(capital_distribution_id: @capital_distribution.id, capital_commitment_id: cc.id)
        Rails.logger.debug { "Skipping CapitalDistributionPayment for #{cc}, already exists" }
      else
        payment = CapitalDistributionPayment.new(fund_id: @capital_distribution.fund_id,
                                                 entity_id: @capital_distribution.entity_id,
                                                 capital_distribution_id: @capital_distribution.id,
                                                 capital_commitment_id: cc.id, reinvestment_cents:,
                                                 investor_id: cc.investor_id, cost_of_investment_cents:,
                                                 investor_name: cc.investor_name, income_cents:,
                                                 payment_date: @capital_distribution.distribution_date,
                                                 percentage: percentage.round(2), folio_id: cc.folio_id,
                                                 completed: @capital_distribution.generate_payments_paid,
                                                 # D-G1 — how this share was worked out, stored with the payment
                                                 allocation_breakdown: share.breakdown(@capital_distribution))

        CapitalDistributionPayment.skip_counter_culture_updates do
          result = CapitalDistributionPaymentCreate.call(capital_distribution_payment: payment)
          if result.success?
            @payments << payment
            Rails.logger.debug { "Created Payment of #{payment.net_payable} for #{cc.investor_name} id #{payment.id}" }
          else
            Rails.logger.error { "Error creating Payment for #{cc.investor_name} id #{payment.id}" }
            Rails.logger.error { payment.errors.full_messages }
            @error_msg << { msg: payment.errors.full_messages, id: cc.id, CapitalCommitment: cc }
          end
        end
      end
    end

    post_process(user_id)
  end

  def post_process(user_id)
    # Update the counter caches
    CapitalDistributionPayment.counter_culture_fix_counts where: { entity_id: @capital_distribution.entity_id }
    if @error_msg.present?
      msg = "Capital Distribution Payments creation completed with #{@error_msg.length} errors."
      send_notification("#{msg} Errors will be sent via email", user_id, :danger)
      # Generation after a distribution is saved runs with no user (the model's after_create_commit),
      # so there may be nobody to email: the errors are logged instead of failing a second time on
      # User.find(nil) while reporting the first failure.
      # Worked examples X4 — openspec/changes/archive/2026-10-02-capital-distribution-journey/design.md#worked-examples
      user = User.find_by(id: user_id)
      if user
        EntityMailer.with(entity_id: user.entity_id, user_id:, error_msg: @error_msg, subject: msg).doc_gen_errors.deliver_now
      else
        Rails.logger.error { "[CapitalDistributionJob] distribution #{@capital_distribution.id}: #{msg} #{@error_msg.map { |e| e[:msg] }.inspect}" }
      end
    else
      msg = "Capital Distribution Payments created successfully"
      send_notification(msg, user_id, :success)
    end
  end
end
