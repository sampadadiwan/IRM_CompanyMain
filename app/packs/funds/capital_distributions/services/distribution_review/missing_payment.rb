# frozen_string_literal: true

# Why one commitment has no payment in a distribution: the first reason that applies, in the order the distribution
# decides who is paid (CapitalDistributionJob#generate_payments, WorkflowChecks::CapitalDistribution::CreatePayments).
#
#   DistributionReview::MissingPayment.new(dist, commitment).call
#   # => { reason: "joined_after", detail: "Priya Nair's commitment GA-5 was added on …", what_to_do: "…", … }
#
# An Upload distribution has no generator: its missing rows are the upload's failed rows, which name a row, not an
# investor, so they are listed for the user to recognise (E28, E29).
# Worked examples H8, H9, E27–E32 — docs/modules/ai/support_assistant_plans/distributions.md § 7
module DistributionReview
  class MissingPayment
    include Formatting

    # E5 — a distribution this new with no payments may still be generating them
    STILL_GENERATING = 1.hour

    def initialize(dist, commitment)
      @dist = dist
      @commitment = commitment
    end

    def call
      { investor: @commitment.investor_name, folio_id: @commitment.folio_id, distribution: @dist.title,
        view_link: commitment_link(@commitment.id), **reason }.compact
    end

    private

    # The first reason that applies, in the plan's order
    def reason
      # H9 — it is there
      payment = @dist.capital_distribution_payments.where(capital_commitment_id: @commitment.id).pick(:id, :net_payable_cents)
      return has_payment(*payment) if payment

      # E27 — it was there and was deleted
      deleted = ::CapitalDistributionPayment.only_deleted.where(capital_distribution_id: @dist.id, capital_commitment_id: @commitment.id)
                                            .order(deleted_at: :desc).pick(:id, :deleted_at)
      return deleted_reason(*deleted) if deleted
      # E32 — an evergreen settlement pays only those who redeemed on the dealing date
      return evergreen_redemption if @dist.skip_journey?
      # E28, E29 — no generator: the payments come from an upload
      return upload_reason unless generated?
      # H8 — the job pays the commitments that existed when it ran
      return joined_after if @commitment.created_at > @dist.created_at
      # E5 — nothing at all yet, and the distribution is new
      return still_generating if @dist.created_at > STILL_GENERATING.ago && @dist.capital_distribution_payments.none?

      # E30 — a folio in another currency with no rate on the date: payment creation stops there
      missing = missing_rate
      return missing if missing

      # E31 — nothing else applies
      not_generated
    end

    def name = @commitment.investor_name

    def generated? = @dist.generate_payments && !@dist.distribution_on_upload?

    def has_payment(id, net_cents)
      { reason: "has_payment", detail: "#{name} has a payment in #{@dist.title}: net payable #{money(net_cents, currency)}", view_link: payment_link(id) }
    end

    def deleted_reason(id, deleted_at)
      # Who deleted it: the destroy audit
      audit = ::Audited::Audit.where(auditable_type: "CapitalDistributionPayment", auditable_id: id, action: "destroy").order(id: :desc).first
      who = audit&.user&.full_name
      { reason: "deleted", detail: "#{name}'s payment was deleted on #{date(deleted_at)}#{" by #{who}" if who}",
        what_to_do: "Add the payment again on the distribution's Payments tab, or with Upload Payments", deleted_payment_link: payment_link(id) }
    end

    def evergreen_redemption
      { reason: "evergreen_redemption",
        detail: "#{@dist.title} was made by a dealing date, so only investors who redeemed on that dealing date are paid in it" }
    end

    def joined_after
      { reason: "joined_after",
        detail: "#{name}'s commitment #{@commitment.folio_id} was added on #{date(@commitment.created_at)}, after #{@dist.title} was created on #{date(@dist.created_at)}. " \
                "Payments are made for the commitments the fund had when the distribution was created",
        what_to_do: "Add a payment for #{@commitment.folio_id} on the distribution's Payments tab, or upload it with Upload Payments" }
    end

    def still_generating
      { reason: "still_generating",
        detail: "#{@dist.title} was created at #{I18n.l(@dist.created_at)} and has no payments yet: they may still be being created",
        what_to_do: "Look again in a few minutes" }
    end

    # E30 — the same rate lookup payment creation uses (WithExchangeRate, the fund's own source policy)
    def missing_rate
      folio = @commitment.folio_currency.presence
      return if folio.nil? || folio == currency

      probe = ::CapitalDistributionPayment.new(fund: @dist.fund, entity_id: @dist.entity_id, capital_commitment: @commitment)
      # Read-only: a reverse or cross rate is stored by FxRateResolver when it is worked out, so look in a
      # transaction that is always rolled back
      found = nil
      ActiveRecord::Base.transaction(requires_new: true) do
        found = probe.get_exchange_rate(currency, folio, @dist.distribution_date).present?
        raise ActiveRecord::Rollback
      end
      return if found

      { reason: "missing_rate",
        detail: "There is no exchange rate from #{currency} to #{folio} on #{date(@dist.distribution_date)}, so #{name}'s payment could not be made",
        what_to_do: "Add the #{currency} to #{folio} exchange rate for #{date(@dist.distribution_date)}, then add the payment for #{@commitment.folio_id}" }
    end

    # E31 — generation failed for this folio; the errors went to whoever created the distribution and are not stored
    def not_generated
      { reason: "not_generated",
        detail: "#{name} was a commitment when #{@dist.title} was created but has no payment. CapHive emailed the errors from creating the payments to whoever created the distribution; they are not kept",
        what_to_do: "Add a payment for #{@commitment.folio_id} on the distribution's Payments tab, or upload it with Upload Payments" }
    end

    # E28, E29 — the distribution's uploads' failed rows, at most MAX_NAMES
    def upload_reason
      upload = ::ImportUpload.where(owner_type: "CapitalDistribution", owner_id: @dist.id, import_type: "CapitalDistributionPayment")
                             .where("failed_row_count > 0").order(id: :desc).first
      unless upload
        return { reason: "not_uploaded",
                 detail: "The payments for #{@dist.title} are uploaded, and #{name} was not in any upload that succeeded",
                 what_to_do: "Add #{name} to the payments sheet and press Upload Payments on the distribution" }
      end

      rows = Array(upload.row_errors).first(MAX_NAMES).map { |error| { row: error["row"], message: error["message"] } }
      { reason: "upload_rows_failed",
        detail: "The payments for #{@dist.title} are uploaded; its upload has #{upload.failed_row_count} failed #{'row'.pluralize(upload.failed_row_count)}. " \
                "An upload's errors name rows, not investors: check whether one of these was #{name}'s",
        failed_rows: rows, upload_link: "/import_uploads/#{upload.id}",
        what_to_do: "Fix the rows in the sheet and press Upload Payments again" }
    end

    def currency = @dist.fund.currency
  end
end
