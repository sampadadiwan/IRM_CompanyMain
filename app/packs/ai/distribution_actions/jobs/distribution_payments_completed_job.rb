# frozen_string_literal: true

# Marks a distribution's payments completed after the person confirmed it with their passkey. Each payment goes through
# CapitalDistributionPaymentUpdate, as the page's Mark Payments Completed does (roll-ups, audits). A job, because a distribution can have
# thousands of payments. Only payments still open are touched, one row lock each, so a retry or a colleague's tick never counts one twice.
# Modelled on PayoutBatchCompleteJob.
class DistributionPaymentsCompletedJob < ApplicationJob
  queue_as :default

  # @param last_payment_id [Integer, nil] the newest payment waiting when the person confirmed: a later one was never shown to them
  def perform(proposal_id, last_payment_id)
    proposal = DistributionActionProposal.includes(:user, :capital_distribution).find_by(id: proposal_id, status: "confirmed", action_key: "mark_payments_completed")
    user = proposal&.user
    dist = proposal&.capital_distribution
    return unless user && dist

    # Asked again here, not only at the tap: the job may run after the user lost access or the approval was withdrawn
    return send_notification("The payments of #{dist} were not marked completed: it is no longer allowed.", user.id, "danger") unless CapitalDistributionPolicy.new(user, dist).payments_completed?

    done = 0
    failed = []
    changed = []
    Chewy.strategy(:sidekiq) do
      waiting(dist, proposal, last_payment_id).find_each do |payment|
        shown = payment.net_payable_cents
        case complete(payment)
        when :done
          done += 1
          # Saving works the fees out again: an amount that moved is not the one they confirmed, so it is said
          changed << payment.investor_name if payment.reload.net_payable_cents != shown
        when :failed then failed << payment.investor_name
        end
      end
      dist.reload.journey_progress!(actor: user)
    end
    proposal.record_result!("completed" => done, "failed" => failed.size, "changed" => changed.size)
    tell(user, dist, done, failed, changed)
  end

  private

  def waiting(dist, proposal, last_payment_id)
    scope = dist.capital_distribution_payments.where(completed: false).where(id: ..last_payment_id.to_i)
    ids = proposal.options["payment_ids"]
    scope = scope.where(id: ids.map(&:to_i)) if ids
    # What the save reads per payment (as CapitalDistributionsController#payments_completed)
    scope.includes(:investor, :fund, :form_type, :documents, :capital_distribution, :capital_commitment)
  end

  def complete(payment)
    CapitalDistributionPayment.transaction do
      next :already unless CapitalDistributionPayment.where(id: payment.id, completed: false).lock.exists?

      payment.completed = true
      CapitalDistributionPaymentUpdate.call(capital_distribution_payment: payment).success? ? :done : :failed
    end
  rescue StandardError => e
    # One payment's error is that payment's failure: the rest still run and the user is told
    ExceptionNotifier.notify_exception(e, data: { capital_distribution_payment_id: payment.id, what: "DistributionPaymentsCompletedJob" })
    :failed
  end

  def tell(user, dist, done, failed, changed)
    message = "#{done} #{'payment'.pluralize(done)} of #{dist} marked completed."
    message += " Not completed: #{names(failed)}." if failed.any?
    message += " The net payable changed for #{names(changed)}, because fees were worked out again." if changed.any?
    # Only an approved distribution's payments can be completed, so an unapproved one now lost its approval on the way
    message += " #{MakerCheckerNotices.withdrawn_sentence}" unless dist.approved
    send_notification(message, user.id, failed.any? || !dist.approved ? "danger" : "success")
  end

  def names(list) = "#{list.first(5).to_sentence}#{" and #{list.size - 5} more" if list.size > 5}"
end
