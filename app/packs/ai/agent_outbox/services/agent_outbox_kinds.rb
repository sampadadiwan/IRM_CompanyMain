# frozen_string_literal: true

# The kinds of investor message an AI agent may draft (add-jarvis-outbox D25): a frozen registry, one entry per EXISTING reminder
# in the app. Each entry points at code that already exists - the remittance reminder (CapitalRemittance#send_notification) and
# the KYC reminder (InvestorKyc#send_kyc_form) - and adds only what the Outbox needs on top: a batched eligibility check (50
# drafts must not cost 300 queries), the figures quoted to the person, the contacts who would receive it, and what a
# fingerprint covers.
#
# THE ONE PLACE AN AGENT'S MESSAGE IS SENT. #send! is called only by AgentOutboxSendJob, after a person approved the draft. The
# RuboCop cop IRM/AgentDirectInvestorSend (D38) fails the build for any other file under app/packs/ai that calls a sender.
#
# Eligibility is batched but must say the same words as the single-record method (E211): the sentences come from
# CapitalRemittance::BLOCKED_REASON_WORDS, which CapitalRemittance#notification_blocked_reasons also reads.
#
# @see openspec/changes/add-jarvis-outbox/lld.md (Algorithms > Eligibility), business-rules.md E201-E211, E221-E222
module AgentOutboxKinds
  PAID = "paid"
  NOTICE_NOT_SENT = "notice_not_sent"
  BLOCKED = "blocked"
  SUBMITTED = "submitted"
  NO_USERS = "no_users"
  FIGURES_IN = "figures_in"
  REMINDED = "reminded"

  SENTENCES = {
    PAID => "paid in full",
    NOTICE_NOT_SENT => "The call notice has not been sent yet — send it from the capital call first.",
    SUBMITTED => "already submitted",
    NO_USERS => "no investor contacts to send it to"
  }.freeze

  class Base
    # @return [String] the key stored in agent_outbox_messages.kind
    def key = raise(NotImplementedError)

    def label = raise(NotImplementedError)

    # What the record is called in a refusal: "You can't send reminders for this remittance."
    def noun = raise(NotImplementedError)

    # @return [String] the policy method that says whether a user may send this reminder today (D31): the approver rule
    def policy_method = raise(NotImplementedError)

    def record_class = record_class_name.constantize

    def record_type = record_class_name

    # @param user [User]
    # @return [ActiveRecord::Relation] the records the user may see (Pundit scope), never wider
    def records_for(user)
      Pundit.policy_scope!(user, record_class)
    end

    # May `user` send this reminder for `record` (D31)? Same policy the Send Reminder button asks.
    def permitted?(user, record)
      Pundit.policy(user, record).public_send(policy_method)
    end

    # Records that share one answer to #permitted? (the fund for a remittance), so a batch asks once per group, not 50 times
    def permission_group(record) = record.id

    # Narrows the user's records to the ones worth drafting for BEFORE the batch size is counted: a paid remittance is not a
    # reminder candidate at all (H202), so 50 unpaid + 2 paid is a batch of 50
    def candidates(relation) = relation

    # Loads what #eligible, #quoted_figures and #fingerprint_inputs read, in as few queries as possible
    def preload(records) = records

    # The stakeholder the message goes to
    def investor_of(record) = record.investor

    def investor_id(record) = investor_of(record).id

    # What the person it goes to is called on the screens
    def party = "Investor"

    # Whether its email shows the draft's note
    def takes_note? = true

    def fund_id(_record) = nil

    def name_of(record) = record.investor.investor_name

    # @param kind_record [Object] the record's own short label for the Outbox list ("Call 4")
    def record_label(record) = record.to_s

    # @return [Hash{Integer => nil, Array}] record id => nil (eligible) or [code, sentence]
    def eligible(_records) = raise(NotImplementedError)

    def quoted_figures(_record) = raise(NotImplementedError)

    # @return [Hash{Integer => Array<Integer>}] record id => ids of the users who would be emailed
    def recipient_ids(_records) = raise(NotImplementedError)

    # @return [Hash{Integer => Hash}] record id => the things besides figures, recipients and note a fingerprint covers
    def fingerprint_inputs(_records) = raise(NotImplementedError)

    # The email_method the message uses, for the preview and the template stamp
    def email_method = raise(NotImplementedError)

    # THE SEND. Called by AgentOutboxSendJob only, after approval (D34).
    def send!(_message) = raise(NotImplementedError)

    def investor_names(records) = records.to_h { |r| [r.id, name_of(r)] }
  end

  class CapitalCallReminder < Base
    def key = "capital_call_reminder"

    def label = "Capital call reminder"

    def noun = "remittance"

    def record_class_name = "CapitalRemittance"

    def policy_method = :send_notification?

    def email_method = :reminder_capital_remittance

    def permission_group(record) = record.fund_id

    def fund_id(record) = record.fund_id

    def record_label(record) = record.capital_call.to_s

    def candidates(relation)
      relation.where("capital_remittances.call_amount_cents + capital_remittances.other_fee_cents > capital_remittances.collected_amount_cents")
    end

    def preload(records)
      ActiveRecord::Associations::Preloader.new(records: records.to_a, associations: %i[capital_call capital_commitment investor fund]).call
      records
    end

    # Outstanding in the fund currency's MAJOR units as a plain decimal string - what the email's figure and the popup's sum read.
    # due = call + other fees - collected, exactly CapitalRemittance#due_amount in cents.
    def outstanding_cents(record)
      record.call_amount_cents.to_d + record.other_fee_cents.to_d - record.collected_amount_cents.to_d
    end

    def eligible(records)
      records = records.to_a
      return {} if records.empty?

      words = CapitalRemittance::BLOCKED_REASON_WORDS
      pending_notice = pending_notice_owner_ids(records)
      subscribers = subscriber_map(records)
      oversized = oversized_map(records)
      # Worked out once per fund; empty for every fund that is not a US SPV
      spv_blocked = records.map(&:fund).uniq.flat_map { |fund| SpvEligibility.blocked_commitment_ids(fund) }.to_set

      records.to_h do |r|
        verdict =
          if outstanding_cents(r) <= 0
            [PAID, SENTENCES[PAID]]
          elsif (blocked = blocked_reasons(r, words, pending_notice, subscribers, oversized, spv_blocked)).any?
            [BLOCKED, blocked.join(", ")]
          elsif !r.notification_sent
            [NOTICE_NOT_SENT, SENTENCES[NOTICE_NOT_SENT]]
          end
        [r.id, verdict]
      end
    end

    def quoted_figures(record)
      { "outstanding" => format("%.2f", outstanding_cents(record) / 100), "currency" => record.capital_call.fund.currency.to_s,
        "due_date" => record.capital_call.due_date&.iso8601, "call" => record.capital_call.to_s }
    end

    def recipient_ids(records)
      subscriber_map(records.to_a).transform_values { |users| users.map(&:id).sort }
                                  .then { |by_investor| records.to_h { |r| [r.id, by_investor[r.investor_id] || []] } }
    end

    def fingerprint_inputs(records)
      records = records.to_a
      templates = records.map(&:capital_call).uniq.to_h { |call| [call.id, template_stamp(call)] }
      emails = recipient_emails(records)
      records.to_h do |r|
        [r.id, { "template" => templates[r.capital_call_id], "recipients" => emails[r.id], "figures" => quoted_figures(r),
                 "notified" => r.notification_sent }]
      end
    end

    def send!(message)
      remittance = CapitalRemittance.find(message.record_id)
      remittance.send_notification(reminder: true, outbox_message_id: message.id)
    end

    private

    def blocked_reasons(record, words, pending_notice, subscribers, oversized, spv_blocked)
      reasons = []
      reasons << words[:call_not_approved] unless record.capital_call.approved?
      reasons << words[:notices_off] unless record.capital_call.send_call_notice_flag
      reasons << words[:skip_doc_gen] if record.capital_commitment.skip_doc_gen?
      reasons << words[:notice_pending_approval] if pending_notice.include?(record.id)
      reasons << words[:no_subscribers] unless subscribers.key?(record.investor_id)
      reasons << words[:spv_blocked] if spv_blocked.include?(record.capital_commitment_id)
      reasons.concat(oversized.fetch(record.id, []))
      reasons
    end

    # The attachment size rule is the same helper the single method uses (NotificationAttachmentPreflight.violations over
    # CapitalRemittance#oversized_check_documents). A remittance with no documents of its own carries only what its call's reminder
    # template carries, so that answer is worked out once per call; only remittances that own a document are checked one by one.
    def oversized_map(records)
      with_docs = Document.where(owner_type: "CapitalRemittance", owner_id: records.map(&:id)).distinct.pluck(:owner_id).to_set
      per_call = {}
      records.to_h do |r|
        violations =
          if with_docs.include?(r.id)
            NotificationAttachmentPreflight.violations(r.send(:oversized_check_documents))
          else
            per_call[r.capital_call_id] ||= NotificationAttachmentPreflight.violations(r.send(:oversized_check_documents))
          end
        [r.id, violations]
      end
    end

    # One distinct pluck: remittances with a generated notice still waiting for approval (CLAUDE.md: dedup in SQL)
    def pending_notice_owner_ids(records)
      Document.where(owner_type: "CapitalRemittance", owner_id: records.map(&:id), owner_tag: "Generated", approved: false)
              .distinct.pluck(:owner_id).to_set
    end

    # { investor_id => [User] } for the call's fund; one grouped query per fund
    def subscriber_map(records)
      records.group_by(&:fund_id).each_with_object({}) do |(_fund_id, group), map|
        map.merge!(Investor.subscriber_user_map(group.map(&:investor).uniq, group.first.fund, tag: "CapitalCall"))
      end
    end

    def recipient_emails(records)
      by_investor = subscriber_map(records).transform_values { |users| users.map { |u| [u.id, u.email.to_s.downcase] }.sort }
      records.to_h { |r| [r.id, by_investor[r.investor_id] || []] }
    end

    # The template the email would use: id and last change, so an edited reminder text changes the fingerprint (E268)
    def template_stamp(call)
      template = call.custom_notification(email_method)
      template ? [template.id, template.updated_at.utc.iso8601] : nil
    end
  end

  class KycReminder < Base
    def key = "kyc_reminder"

    def label = "KYC reminder"

    def noun = "KYC"

    def record_class_name = "InvestorKyc"

    def policy_method = :send_kyc_reminder?

    def email_method = :kyc_required_reminder

    def name_of(record) = record.investor.investor_name

    def record_label(record) = record.full_name.presence || record.investor.investor_name

    def preload(records)
      ActiveRecord::Associations::Preloader.new(records: records.to_a, associations: %i[investor]).call
      records
    end

    def eligible(records)
      records = records.to_a
      return {} if records.empty?

      with_users = approved_user_map(records)
      records.to_h do |k|
        verdict =
          if k.verified
            [SUBMITTED, "already verified"]
          elsif k.submission_completed? || k.submission_verified?
            [SUBMITTED, SENTENCES[SUBMITTED]]
          elsif !with_users.key?(k.investor_id)
            [NO_USERS, SENTENCES[NO_USERS]]
          end
        [k.id, verdict]
      end
    end

    def quoted_figures(record)
      { "status" => record.submission_status.to_s, "kyc" => record_label(record) }
    end

    def recipient_ids(records)
      users = approved_user_map(records.to_a)
      records.to_h { |k| [k.id, (users[k.investor_id] || []).map(&:first).sort] }
    end

    def fingerprint_inputs(records)
      records = records.to_a
      users = approved_user_map(records)
      template = records.first&.entity&.custom_notification(email_method)
      stamp = template ? [template.id, template.updated_at.utc.iso8601] : nil
      records.to_h do |k|
        [k.id, { "template" => stamp, "recipients" => (users[k.investor_id] || []).sort_by(&:first), "figures" => quoted_figures(k) }]
      end
    end

    def send!(message)
      kyc = InvestorKyc.find(message.record_id)
      Chewy.strategy(:sidekiq) { kyc.send_kyc_form(reminder: true, outbox_message_id: message.id) }
    end

    private

    # { investor_id => [[user_id, email], ...] } - approved contacts subscribed to KYC emails, one grouped query. The send itself
    # applies the finer per-contact policy check (InvestorKyc#notification_users); this is what the fingerprint watches.
    def approved_user_map(records)
      InvestorAccess.approved.subscribed_to("KYC").where(investor_id: records.map(&:investor_id).uniq)
                    .includes(:user).group_by(&:investor_id)
                    .transform_values { |accesses| accesses.filter_map { |a| [a.user.id, a.user.email.to_s.downcase] if a.user }.uniq }
                    .reject { |_investor_id, users| users.empty? }
    end
  end

  # A portfolio company that has not sent the KPI figures it was asked for. The reminder is the one the KPI screens send (SendPortcoNotification);
  # its email has no place for a note, so none is taken.
  class KpiReportReminder < Base
    # A company asked this recently is not asked again: another person, or the monthly job, may have written to it since the draft
    DAYS_BETWEEN = 2

    def key = "kpi_report_reminder"

    def label = "KPI report reminder"

    def noun = "KPI report"

    def record_class_name = "KpiReport"

    def policy_method = :send_portco_notification?

    def email_method = :send_reminder

    def party = "Company"

    def takes_note? = false

    # Who owes figures is KPI information: without the KPI right a person sees no reminders about it either
    def records_for(user) = Pundit.policy(user, KpiReport).index? ? super : KpiReport.none

    # KpiReport calls the company portfolio_company; everything else in the Outbox calls it investor
    def investor_of(record) = record.portfolio_company

    def name_of(record) = record.portfolio_company.investor_name

    def record_label(record) = "KPIs to #{I18n.l(record.as_of)}"

    def candidates(relation)
      relation.actuals.where(enable_portco_upload: true).where.not(portfolio_company_id: nil)
    end

    def preload(records)
      ActiveRecord::Associations::Preloader.new(records: records.to_a, associations: [:entity, { portfolio_company: :entity }]).call
      records
    end

    def eligible(records)
      records = records.to_a
      return {} if records.empty?

      contacts = contact_map(records)
      owed = KpiReport.owed.unscope(:order).where(id: records.map(&:id)).pluck(:id).to_set
      records.to_h do |report|
        verdict =
          if report.status_submitted? || report.status_reviewed?
            [SUBMITTED, SENTENCES[SUBMITTED]]
          elsif (report.status_link_sent? || report.status_draft_saved?) && owed.exclude?(report.id)
            [FIGURES_IN, "the figures are already in CapHive"]
          elsif report.link_sent_at && report.link_sent_at > DAYS_BETWEEN.days.ago
            [REMINDED, "already asked on #{I18n.l(report.link_sent_at.to_date)}"]
          elsif !contacts.key?(report.id)
            [NO_USERS, "no approved contact who gets KPI emails"]
          end
        [report.id, verdict]
      end
    end

    # Days late is left out: it changes every night, and the fingerprint would send every draft back to be reviewed again
    def quoted_figures(record)
      { "period_end" => record.as_of.iso8601, "period" => record.period.to_s, "due_date" => record.due_on&.iso8601 }
    end

    def recipient_ids(records)
      contacts = contact_map(records.to_a)
      records.to_h { |report| [report.id, (contacts[report.id] || []).map(&:first).sort] }
    end

    def fingerprint_inputs(records)
      records = records.to_a
      contacts = contact_map(records)
      # When it was last asked is in it: a reminder sent by somebody else after the draft was reviewed must not be followed by this one
      records.to_h do |report|
        [report.id, { "recipients" => (contacts[report.id] || []).sort_by(&:first), "figures" => quoted_figures(report), "asked" => report.link_sent_at&.utc&.iso8601 }]
      end
    end

    def send!(message)
      report = KpiReport.find(message.record_id)
      # The operation says it succeeded when there was nobody to write to: the draft must not then read "sent"
      raise "No contact of the company gets KPI emails for report #{report.id}" if recipient_ids([report])[report.id].empty?

      result = SendPortcoNotification.call(model: report, entity_id: report.entity_id)
      raise "The KPI reminder for report #{report.id} was not sent" unless result.success?
    end

    private

    # { report id => [[user id, email], ...] }: the people Investor#notification_users would name for each report, less those with email switched
    # off, whom the notifier skips. The contacts are read once for the whole batch
    def contact_map(records)
      accesses = InvestorAccess.approved.email_enabled.subscribed_to("Kpi").where(investor_id: records.map(&:portfolio_company_id).uniq)
                               .includes(user: %i[roles entity]).group_by(&:investor_id)
      records.each_with_object({}) do |report, found|
        users = accesses.fetch(report.portfolio_company_id, []).filter_map(&:user).uniq
        users = users.select { |user| report.portfolio_company.notifiable_user?(user, report) }
        found[report.id] = users.map { |user| [user.id, user.email.to_s.downcase] } if users.any?
      end
    end
  end

  KINDS = { "capital_call_reminder" => CapitalCallReminder.new, "kyc_reminder" => KycReminder.new, "kpi_report_reminder" => KpiReportReminder.new }.freeze

  module_function

  # @raise [ArgumentError] X205 — a kind that is not in the registry
  def fetch(key)
    KINDS.fetch(key.to_s) { raise ArgumentError, "Unknown outbox kind: #{key}" }
  end

  def keys = KINDS.keys

  # The records a list of drafts names in its "For" column, and the calls those are for: two or three reads, not two for each row
  # @param messages [Array<AgentOutboxMessage>]
  # @return [Array<AgentOutboxMessage>] the same messages
  def with_records(messages)
    ActiveRecord::Associations::Preloader.new(records: messages, associations: :record).call
    ActiveRecord::Associations::Preloader.new(records: messages.map(&:record).grep(CapitalRemittance), associations: :capital_call).call
    messages
  end

  # @param kind [String]
  # @param records [Enumerable] of the kind's record class
  def eligible(kind, records) = fetch(kind).eligible(records)
end
