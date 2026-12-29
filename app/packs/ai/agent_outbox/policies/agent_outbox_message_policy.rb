# frozen_string_literal: true

# Who sees the Outbox, which drafts, and who may change or approve them (add-jarvis-outbox, design card ④, D31).
#
#   Seeing   a draft is visible when its RECORD is visible to the user (the record's own policy scope, per kind), in the user's own
#            firm. So Dev, with no access to Demo Fund II, never sees a Fund II reminder, and another firm sees nothing. One query
#            with a subquery per kind - never a per-row check on render.
#   Acting   edit, hold, release, discard and approve need the kind's SEND permission on the record (CapitalRemittancePolicy#send_notification?,
#            InvestorKycPolicy#send_kyc_reminder?) - whoever may press Send Reminder today may approve the same email, no new role -
#            and a person acting as themselves: CapHive support signed in as a client may look, never act (AiSelfGpUser).
#   Switch   the firm's enable_agent_outbox flag; off, the screens say it is not available and the menu is hidden.
#
# @see openspec/changes/add-jarvis-outbox/design.md (D31, card ④ Role -> access), business-rules.md X208-X213
class AgentOutboxMessagePolicy < ApplicationPolicy
  NOT_AVAILABLE = "The outbox is not available for your firm."
  AS_ANOTHER_USER = "Outbox messages can't be approved while signed in as another user."

  class Scope < BaseScope
    def resolve
      return scope.none unless AgentOutboxMessagePolicy.viewer?(user)

      remittances = Pundit.policy_scope!(user, CapitalRemittance).select(:id)
      kycs = Pundit.policy_scope!(user, InvestorKyc).select(:id)
      # The kind's own rule, so that who owes figures is hidden here from the people it is hidden from everywhere else
      reports = AgentOutboxKinds.fetch("kpi_report_reminder").records_for(user).unscope(:order).select(:id)
      scope.where(entity_id: user.entity_id)
           .where("(agent_outbox_messages.record_type = 'CapitalRemittance' AND agent_outbox_messages.record_id IN (?)) OR " \
                  "(agent_outbox_messages.record_type = 'InvestorKyc' AND agent_outbox_messages.record_id IN (?)) OR " \
                  "(agent_outbox_messages.record_type = 'KpiReport' AND agent_outbox_messages.record_id IN (?))", remittances, kycs, reports)
    end
  end

  # The firm has the outbox on and the user is GP staff (not an investor persona or a relationship manager)
  def self.viewer?(user)
    user.entity&.permissions&.enable_agent_outbox? && !user.curr_role_investor? && !user.has_cached_role?(:rm) &&
      (user.has_cached_role?(:company_admin) || user.has_cached_role?(:employee) || user.has_cached_role?(:support) || user.has_cached_role?(:super))
  end

  def index?
    self.class.viewer?(user)
  end

  def show?
    index? && record.entity_id == user.entity_id
  end

  def preview?
    show?
  end

  # Edit the note, hold, release, discard
  def update?
    refusal.nil?
  end

  def edit? = update?
  def hold? = update?
  def release? = update?
  def discard? = update?

  # May this user approve it: the same rule as acting on it (D31)
  def approve?
    update?
  end

  # @param permitter [Permitter, nil] a controller handling many drafts passes one so the kind's policy is asked once per fund
  # @return [String, nil] the sentence a refused action gives, nil when the user may act
  def refusal(permitter = nil)
    return NOT_AVAILABLE unless user.entity&.permissions&.enable_agent_outbox?
    return AS_ANOTHER_USER unless AiSelfGpUser.allowed?(user)
    return NOT_AVAILABLE unless show?

    (permitter || Permitter.new(user)).permitted?(record) ? nil : "You can't send reminders for this #{record.kind_definition.noun}."
  end

  # Asks a kind's send policy about drafts' records, once per group of records that share the answer (the fund, for a remittance):
  # 25 rows on a page or 50 in a bulk action cost one access-right lookup per fund, not one per row.
  class Permitter
    def initialize(user)
      @user = user
      @answers = {}
    end

    # @param message [AgentOutboxMessage] its #record should be loaded (includes(:record)) so no query is made here
    def permitted?(message)
      kind = message.kind_definition
      target = message.record
      return false unless target

      @answers.fetch([kind.key, kind.permission_group(target)]) { @answers[[kind.key, kind.permission_group(target)]] = kind.permitted?(@user, target) }
    end
  end

  # Ids of `messages` the user may act on - for the list's per-row buttons and checkboxes
  # @return [Set<Integer>]
  def self.actionable_ids(user, messages)
    return Set.new if !viewer?(user) || !AiSelfGpUser.allowed?(user)

    permitter = Permitter.new(user)
    messages.select { |m| m.entity_id == user.entity_id && permitter.permitted?(m) }.to_set(&:id)
  end
end
