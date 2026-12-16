class CapitalDistributionJob < ApplicationJob
  # This job can generate multiple capital remittances, which cause deadlocks. Hence serial process these jobs
  queue_as :serial
  attr_accessor :payments

  # OB-2 — raised when payments cannot be created for want of an exchange rate; Sidekiq retries it
  class MissingRates < StandardError; end

  # OB-2 — Sidekiq's global max_retries is 2 (both within a minute), far too short to add a rate: ActiveJob retries hourly
  # for 7 days with the same arguments and acting user; after the last attempt the error goes to Sidekiq as normal
  retry_on MissingRates, wait: 1.hour, attempts: 168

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

    # OB-2 — all or nothing: a folio whose currency has no rate on the distribution date made CapitalDistributionPayment
    # raise ActiveRecord::RecordInvalid mid-loop, so earlier folios kept their payments, later ones got none, nobody was
    # told, and every Sidekiq retry failed at the same folio. Check first; create nothing if a rate that is needed is missing.
    # Only a folio whose net is non-zero needs a rate (the payment converts only when net_payable_cents changed).
    missing_rates, missing_currency = missing_rate_messages(fund, capital_commitments)
    if missing_rates.any? || missing_currency.any?
      report_missing_rates(missing_rates, missing_currency, user_id)
      # Raised so Sidekiq's own retries create the payments once the rate is added (folios already paid are skipped)
      raise MissingRates, (missing_rates + missing_currency).pluck(:msg).join(" ")
    end

    # Need to distriute the capital based on the percentage holding of the fund by the investor
    capital_commitments.each do |cc|
      # D-G2 — the share (percentage and the three amounts) comes from one method, shared with the assistant preview
      share = @capital_distribution.share_for(cc)
      income_cents = share.income_cents
      cost_of_investment_cents = share.cost_of_investment_cents
      reinvestment_cents = share.reinvestment_cents

      Rails.logger.debug { "For #{cc}, Income: #{income_cents}, Cost of Investment: #{cost_of_investment_cents}, Reinvestment: #{reinvestment_cents}" }

      if CapitalDistributionPayment.exists?(capital_distribution_id: @capital_distribution.id, capital_commitment_id: cc.id)
        Rails.logger.debug { "Skipping CapitalDistributionPayment for #{cc}, already exists" }
      else
        payment = build_payment(cc, share)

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

  # The payment as the loop creates it (one place, so the OB-2 check works out the same net the loop will)
  def build_payment(cc, share)
    CapitalDistributionPayment.new(fund_id: @capital_distribution.fund_id,
                                   entity_id: @capital_distribution.entity_id,
                                   capital_distribution_id: @capital_distribution.id,
                                   capital_commitment_id: cc.id, reinvestment_cents: share.reinvestment_cents,
                                   investor_id: cc.investor_id, cost_of_investment_cents: share.cost_of_investment_cents,
                                   investor_name: cc.investor_name, income_cents: share.income_cents,
                                   payment_date: @capital_distribution.distribution_date,
                                   percentage: share.percentage.round(2), folio_id: cc.folio_id,
                                   completed: @capital_distribution.generate_payments_paid,
                                   # D-G1 — how this share was worked out, stored with the payment
                                   allocation_breakdown: share.breakdown(@capital_distribution))
  end

  # OB-2 — the folio currencies that stop the payments: no rate on the distribution date, for folios that still need a payment
  # and whose net is not zero. One lookup per currency, the same one the payment's own conversion makes
  # (WithExchangeRate#get_exchange_rate: fund SourcePolicy, fund currency -> folio currency, as of the distribution date),
  # with store: false so the check never writes a derived rate. Only when a lookup misses is each folio's net worked out
  # (share + fee lines, as the loop does): the payment converts only when its net changed from 0, so a zero net is
  # created fine with no rate. A fee line can give a zero-share folio a net, so zero-share folios are worked out too.
  # @return [Array(Array<Hash>, Array<Hash>)] error rows for missing rates, and for folios with no currency, in the
  #   shape EntityMailer#doc_gen_errors lists; both empty when nothing blocks
  def missing_rate_messages(fund, capital_commitments)
    date = @capital_distribution.distribution_date
    return [[], []] if date.blank?

    # Folios that already have a payment are skipped by the loop, so their currency does not matter
    paid_ids = CapitalDistributionPayment.where(capital_distribution_id: @capital_distribution.id).pluck(:capital_commitment_id).to_set
    policy = SourcePolicy.for(fund)
    todo = capital_commitments.reject { |cc| paid_ids.include?(cc.id) || cc.folio_currency == fund.currency }
    when_text = I18n.l(date, format: :email, locale: :en)
    rates = []
    blanks = []
    todo.group_by(&:folio_currency).each do |currency, ccs|
      # A folio with no currency is converted to nil by the payment, which fails the same way: report it too
      next if currency.present? && FxRateResolver.lookup(entity_id: fund.entity_id, from: fund.currency, to: currency, as_of: date, policy:, store: false)

      needing = ccs.select { |cc| nonzero_net?(cc) }
      next if needing.empty?

      folios = needing.first(10).map(&:folio_id).join(", ") + (needing.size > 10 ? " and #{needing.size - 10} more" : "")
      if currency.blank?
        blanks << { msg: "Folios with no currency set cannot be converted. Set the folio currency: the system checks again every hour for 7 days and creates the payments within an hour of the fix (folios already paid are skipped). After 7 days, ask CapHive support to re-run it.",
                    folios:, id: needing.first.id }
      else
        rates << { msg: "No #{fund.currency} to #{currency} exchange rate on or before #{when_text}. Add the rate: the system checks again every hour for 7 days and creates the payments within an hour of the rate being added (folios already paid are skipped). After 7 days, ask CapHive support to re-run it.",
                   folios:, id: needing.first.id }
      end
    end
    [rates, blanks]
  end

  # True when the payment for this folio would have a net to convert, worked out as the loop does (nothing is saved)
  def nonzero_net?(cc)
    payment = build_payment(cc, @capital_distribution.share_for(cc))
    payment.setup_distribution_fees
    payment.net_payable_cents_changed?
  end

  # OB-2 — tells the user once (the first attempt) through the usual error path: toast and doc_gen_errors email, or the log
  # when there is nobody to tell. A retry raises again without telling again (a Rails.cache key per distribution and date, kept 8 days: longer than the 7 days of retries).
  def report_missing_rates(missing_rates, missing_currency, user_id)
    @error_msg = missing_rates + missing_currency
    parts = []
    parts << "#{missing_rates.length} exchange rate(s) missing" if missing_rates.any?
    parts << "#{missing_currency.length} group(s) of folios with no currency" if missing_currency.any?
    @headline = "Capital Distribution Payments were not created: #{parts.join(', ')}"
    first_attempt = Rails.cache.write("capital_distribution_job:missing_rates:#{@capital_distribution.id}:#{@capital_distribution.distribution_date}",
                                      true, expires_in: 8.days, unless_exist: true)
    # The distribution's after_create_commit enqueues with no user_id: the user who saved it is the acting user
    post_process(user_id || acting_user&.id, notify: first_attempt)
  end

  def post_process(user_id, notify: true)
    # Update the counter caches (nothing was created when the rates were missing)
    CapitalDistributionPayment.counter_culture_fix_counts where: { entity_id: @capital_distribution.entity_id } unless @headline
    if @error_msg.present? && !notify
      Rails.logger.error { "[CapitalDistributionJob] distribution #{@capital_distribution.id}: #{@headline} (retry, already reported)" }
    elsif @error_msg.present?
      msg = @headline || "Capital Distribution Payments creation completed with #{@error_msg.length} errors."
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
