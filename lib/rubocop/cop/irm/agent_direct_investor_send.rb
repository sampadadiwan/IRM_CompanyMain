module RuboCop
  module Cop
    module IRM
      # Keeps AI agent code from emailing an investor itself (add-jarvis-outbox D38).
      #
      # Agents DRAFT; a person approves; only AgentOutboxKinds#send! (called by AgentOutboxSendJob after an approval) sends. This
      # cop turns that convention into a build failure: under app/packs/ai it flags
      #
      #   - a call to `send_notification` that is the investor SENDER - no arguments, or only keyword arguments
      #     (`remittance.send_notification(reminder: true)`). The in-app bell `send_notification(message, user_id, level)` that
      #     jobs use to tell a person their work finished takes positional arguments and is not flagged.
      #   - a call to `send_kyc_form`
      #   - a reference to SendKycFormJob, CapitalRemittanceNotifier or InvestorKycNotifier, or to the KPI request senders
      #
      # The one allowed place is app/packs/ai/agent_outbox/services/agent_outbox_kinds.rb (configured in .rubocop.yml).
      #
      # @example
      #   # bad
      #   remittance.send_notification(reminder: true)
      #   SendKycFormJob.perform_later(kyc.id, reminder: true)
      #
      #   # good
      #   AgentOutboxDraft.call(kind: "capital_call_reminder", records: scope, user: user, source: "jarvis")
      class AgentDirectInvestorSend < Base
        MSG = "AI agent code must not email investors directly. Draft it with AgentOutboxDraft (a person approves it in the Outbox); " \
              "only AgentOutboxKinds sends. (add-jarvis-outbox D38)".freeze

        SENDER_CONSTS = %i[SendKycFormJob CapitalRemittanceNotifier InvestorKycNotifier SendPortcoNotification SendPortcoNotificationJob KpiReportNotifier].freeze

        RESTRICT_ON_SEND = %i[send_notification send_kyc_form].freeze

        def on_send(node)
          return if node.method?(:send_notification) && node.arguments.any? { |arg| !arg.hash_type? }

          add_offense(node, message: MSG)
        end

        def on_const(node)
          return unless SENDER_CONSTS.include?(node.short_name)

          add_offense(node, message: MSG)
        end
      end
    end
  end
end
