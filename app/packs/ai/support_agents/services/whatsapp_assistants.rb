# frozen_string_literal: true

# What WhatsApp offers the logins on one number (openspec/changes/whatsapp-assistant-trust, card ③): every
# assistant any of them may use, pooled, each as a choice that also says which login answers (design D3).
#
# Eligibility per login is Phase 1's, unchanged: the assistant is enabled with chat on, its fund manager has
# WhatsApp switched on, and the login has an approved investor access there (LP Assistant) or passes the
# Support Assistant's gate. Moved here from WhatsappChatDispatcher so one list answers both "what to offer" and
# "who answers" (design D1).
#
#   Priya's number: login 1 (Kumar Family Office at Alpha), login 2 (Priya Sharma at Beta)
#     → Alpha Capital  (as login 1)                        H2
#       Beta Partners  (as login 2)
#   login 2 also approved at Alpha (as Priya Sharma), Beta's assistant off
#     → Alpha Capital · Kumar Family Office  (as login 1)  H3
#       Alpha Capital · Priya Sharma         (as login 2)
#
# Order: LP Assistants first, by fund manager name, then investor name; the Support Assistant last.
#
# @see WhatsappLogins
# @see WhatsappChatDispatcher
module WhatsappAssistants
  LP_AGENT = "LpAssistantAgent"
  SUPPORT_AGENT = "CustomerSupportAgent"
  SUPPORT_LABEL = "Platform support"

  # One thing the investor can pick: an assistant, and the login it answers as. `title` is the button text when
  # the label is too long to read once cut to WhatsApp's 20 characters: for an assistant two logins reach, the
  # investor's name ("Alpha Capital · Kumar Family Office" → "Kumar Family Office"); nil otherwise.
  Choice = Data.define(:agent, :user, :label, :title) do
    def initialize(agent:, user:, label:, title: nil) = super
    def lp? = agent.agent_type == LP_AGENT

    # What a menu stores for this choice (wa_metadata "agent_options")
    def value = { "agent_type" => agent.agent_type, "support_agent_id" => agent.id, "user_id" => user.id }

    # A menu value means this choice. A value stored before Phase 2 has no user_id: the assistant alone decides.
    def matches?(value)
      return false unless value.is_a?(Hash) && value["support_agent_id"] == agent.id

      value["user_id"].nil? || value["user_id"] == user.id
    end

    # The session is already this choice
    def session?(session) = session.support_agent_id == agent.id && session.analyst_id == user.id
  end

  module_function

  # @param users [Array<User>] the logins on the number with WhatsApp switched on
  # @return [Array<Choice>]
  def choices_for(users)
    return [] if users.empty?

    agents = candidate_agents(users)
    # H2, H3 — one choice per (LP Assistant, login with approved access there)
    lp = lp_choices(users, agents.select { |agent| agent.agent_type == LP_AGENT })
    # The Support Assistant once, as the first login its gate allows
    support = support_choices(users, agents.select { |agent| agent.agent_type == SUPPORT_AGENT })
    lp + support
  end

  # Enabled, chat on and WhatsApp on at the fund manager, among the agents SupportAgent.for_user offers any of
  # these logins. One query for all logins: for_user's own entity condition is swapped for the union of the
  # logins' entities, keeping its LLM-key rule (no N+1 over logins).
  def candidate_agents(users)
    own_entity_ids = users.map(&:entity_id).uniq
    fund_manager_ids = Investor.where(investor_entity_id: own_entity_ids).distinct.pluck(:entity_id)
    SupportAgent.for_user(users.first).unscope(where: :entity_id)
                .where(entity_id: fund_manager_ids + own_entity_ids)
                .enabled.includes(:entity).to_a
                .select(&:chat_enabled?)
                # W12 — the fund manager's WhatsApp switch
                .select { |agent| agent.entity&.permissions&.enable_whatsapp? }
  end

  # LP Assistants: a login may use one where it has an approved investor access. All accesses in one pluck
  # (Phase 1 asked InvestorAccess.exists? per agent — the N+1 the phase gate found).
  def lp_choices(users, agents)
    return [] if agents.empty?

    users_by_id = users.index_by(&:id)
    # [user_id, fund manager id] → the investor the access is for (its first, if a login has several there)
    investor_names = InvestorAccess.where(user_id: users_by_id.keys, entity_id: agents.map(&:entity_id), approved: true)
                                   .joins(:investor).order(:id)
                                   .pluck(:user_id, :entity_id, "investors.investor_name")
                                   .each_with_object({}) { |(user_id, entity_id, name), names| names[[user_id, entity_id]] ||= name }

    pairs = agents.flat_map do |agent|
      users.filter_map { |user| [agent, user, investor_names[[user.id, agent.entity_id]]] if investor_names.key?([user.id, agent.entity_id]) }
    end
    # D3 — an assistant reached by two logins is labelled with the investor each answers for
    repeated = pairs.map(&:first).tally.select { |_, count| count > 1 }.keys

    pairs.map do |agent, user, investor_name|
      if repeated.include?(agent)
        Choice.new(agent:, user:, label: "#{agent.entity.name} · #{investor_name}", title: investor_name)
      else
        Choice.new(agent:, user:, label: agent.entity.name.to_s)
      end
    end.sort_by { |choice| [choice.agent.entity.name.to_s, choice.label] }
  end

  # X11 — the Support Assistant's gate decides, as on the web; offered once even when several logins pass
  def support_choices(users, agents)
    agents.filter_map do |agent|
      user = users.find { |login| SupportAgentPolicy.new(login, agent).support_assistant? }
      Choice.new(agent:, user:, label: SUPPORT_LABEL) if user
    end
  end
end
