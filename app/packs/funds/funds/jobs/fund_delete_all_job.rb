class FundDeleteAllJob < ApplicationJob
  queue_as :low
  sidekiq_options retry: 1
  # user_id - The id of the user who is requesting the docs generation
  # fund_id - The id of the fund for which we want to generate docs for all capital_commitments.
  def perform(fund_id, delete_class_name, user_id = nil, really_destroy: false)
    fund = Fund.find(fund_id)
    send_notification("Started deleting #{delete_class_name} for fund #{fund.name}", user_id, :info)

    deleted = 0
    refused = []
    failed = false
    Chewy.strategy(:sidekiq) do
      # Delete the required associations
      if delete_class_name.present?
        deleted, refused = delete(fund, delete_class_name)
        # Fix counter cache
        fix_counter_cache(fund, delete_class_name)
      else
        really_destroy ? fund.really_destroy! : fund.destroy
      end
    rescue StandardError => e
      msg = "Failed deleting #{delete_class_name} for fund #{fund.name} with error #{e.message}"
      ErrorReport.notify(e, job: self, fund_id: fund.id, entity_id: fund.entity_id, message: msg)
      Rails.logger.error(msg)
      send_notification(msg, user_id, :error)
      failed = true
    end
    # The error above already said how it ended - a "Completed" after it would contradict it.
    return if failed

    message, level = completion_notice(fund, delete_class_name, deleted, refused)
    send_notification(message, user_id, level)
  end

  # The closing notice must say plainly how much was actually deleted. It used to read
  # "Deleted X for fund F, except N that could not be deleted" even when N was every record, so a
  # run that deleted nothing (e.g. every commitment had fund units allocated) read as a success.
  # e.g. 0 deleted, 26 refused  -> "Nothing was deleted: none of the 26 CapitalCommitment ..."
  #      20 deleted, 6 refused  -> "Deleted 20 of 26 CapitalCommitment ...; 6 could not be deleted: ..."
  # @return [Array(String, Symbol)] the message and its level
  def completion_notice(fund, delete_class_name, deleted, refused)
    return ["Completed deleting #{delete_class_name} for fund #{fund.name}", :success] if refused.empty?

    reasons = refused.uniq.first(3).join("; ")
    total = deleted + refused.size
    if deleted.zero?
      ["Nothing was deleted: none of the #{total} #{delete_class_name} for fund #{fund.name} could be deleted. #{reasons}", :error]
    else
      ["Deleted #{deleted} of #{total} #{delete_class_name} for fund #{fund.name}; #{refused.size} could not be deleted: #{reasons}", :error]
    end
  end

  # Destroys every record of the fund's association. A record's before_destroy guard can refuse
  # (e.g. BlocksDestroyWithFundUnits while units are allocated): destroy then returns false rather
  # than raising, so collect why instead of reporting the whole run as done.
  # @return [Array(Integer, Array<String>)] the number deleted, and one error message per record
  #   that was not deleted
  def delete(fund, delete_class_name)
    deleted = 0
    refused = []
    # find_each, not each: these tables can be large and each would load the whole association.
    fund.send(delete_class_name.underscore.pluralize).find_each do |record|
      if record.destroy
        deleted += 1
        next
      end

      refused << (record.errors.full_messages.join(", ").presence || "#{delete_class_name} ##{record.id}")
    end
    [deleted, refused]
  end

  def fix_counter_cache(fund, delete_class_name)
    case delete_class_name
    when "CapitalCall", "CapitalRemittance", "CapitalRemittancePayment"
      CapitalRemittancePayment.counter_culture_fix_counts where: { entity_id: fund.entity_id }
      CapitalRemittance.counter_culture_fix_counts where: { entity_id: fund.entity_id }
    when "CapitalCommitment"
      CapitalRemittancePayment.counter_culture_fix_counts where: { entity_id: fund.entity_id }
      CapitalRemittance.counter_culture_fix_counts where: { entity_id: fund.entity_id }
      CapitalDistributionPayment.counter_culture_fix_counts where: { entity_id: fund.entity_id }
    # CapitalDistribution.counter_culture_fix_counts where: { entity_id: fund.entity_id }
    when "CapitalDistribution", "CapitalDistributionPayment"
      CapitalDistributionPayment.counter_culture_fix_counts where: { entity_id: fund.entity_id }
      # CapitalDistribution.counter_culture_fix_counts where: { entity_id: fund.entity_id }
    end
  end
end
