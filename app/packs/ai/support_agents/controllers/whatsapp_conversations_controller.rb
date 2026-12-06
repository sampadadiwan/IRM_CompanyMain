# frozen_string_literal: true

# The fund manager's read-only view of WhatsApp conversations with their LP Assistant
# (openspec/changes/whatsapp-assistant-trust, card ⑥): a lazy tab on the assistant's page listing the
# conversations, and a transcript page for one.
#
# Who: SupportAgentPolicy#whatsapp_conversations? — a company admin of the assistant's entity, for an LP
# Assistant (design D10; X2, X3). What: only this assistant's WhatsApp sessions — a session is one assistant and
# one login (D4), so nothing an investor asked another fund manager is here (X4); a session of another
# assistant is not found (X1).
class WhatsappConversationsController < ApplicationController
  # E12 — the period filter; 30 days by default
  PERIODS = { "7" => 7.days, "30" => 30.days, "90" => 90.days, "all" => nil }.freeze
  DEFAULT_PERIOD = "30"
  PER_PAGE = 10
  # The last message's preview in the list
  PREVIEW_LENGTH = 80

  before_action :set_support_agent

  # GET /support_agents/:support_agent_id/whatsapp_conversations — the tab's frame (H5, E12)
  def index
    @period = PERIODS.key?(params[:period]) ? params[:period] : DEFAULT_PERIOD
    @search = search_term
    sessions = search(within_period(whatsapp_sessions), @search)

    # Stats cards = the list's totals across every page (Conversations, Messages, Investors)
    analyst_ids = sessions.distinct.pluck(:analyst_id)
    @investor_names = investor_names(analyst_ids)
    @stats = { conversations: sessions.count,
               messages: AgentChatMessage.where(agent_chat_session_id: sessions.select(:id)).count,
               investors: analyst_ids.map { |id| @investor_names[id] || "user #{id}" }.uniq.size }

    @pagy, @sessions = pagy(sessions.includes(:analyst).order(updated_at: :desc), limit: per_page)
    # Per-row figures in grouped queries, never inside the row loop (design Query budget)
    ids = @sessions.map(&:id)
    @message_counts = AgentChatMessage.where(agent_chat_session_id: ids).group(:agent_chat_session_id).count
    last_ids = AgentChatMessage.where(agent_chat_session_id: ids).group(:agent_chat_session_id).maximum(:id).values
    @last_messages = AgentChatMessage.where(id: last_ids).index_by(&:agent_chat_session_id)
  end

  # GET /support_agents/:support_agent_id/whatsapp_conversations/:id — one transcript (H6)
  def show
    # X1, X4 — found only among this assistant's WhatsApp sessions
    @session = whatsapp_sessions.includes(:analyst).find(params[:id])
    @messages = @session.agent_chat_messages.order(:id)
    @investor_name = investor_names([@session.analyst_id])[@session.analyst_id]
    # E21 — the documents sent in this conversation, for their file cards (type, size): one query, this fund
    # manager's documents only
    @documents = sent_documents(@messages)
    # The Assistants page's layout (chat kit): this assistant's WhatsApp conversations beside the thread, newest
    # first (AiChatRows caps the list at 50). The thread's header links back to the tab, so no breadcrumbs.
    @rows = AiChatRows.for_agent_sessions(whatsapp_sessions,
                                          url: ->(session) { support_agent_whatsapp_conversation_path(@support_agent, session) })
  end

  private

  # D10 — the agent through the user's scope, then the screen's own rule (X2, X3)
  def set_support_agent
    @support_agent = policy_scope(SupportAgent).find(params[:support_agent_id])
    authorize(@support_agent, :whatsapp_conversations?)
  end

  # @return [Hash{Integer => Document}] document id => the document, for the 📎 rows of these messages
  def sent_documents(messages)
    ids = messages.filter_map { |message| message.metadata.to_h["document_id"] if message.metadata.to_h["kind"] == WhatsappChatDispatcher::DOCUMENT_KIND }
    return {} if ids.empty?

    Document.where(id: ids.uniq, entity_id: @support_agent.entity_id).index_by(&:id)
  end

  # This assistant's WhatsApp sessions (SupportAgent has no sessions association; not added — existing model)
  def whatsapp_sessions
    AgentChatSession.where(support_agent_id: @support_agent.id, channel: "whatsapp")
  end

  def within_period(sessions)
    window = PERIODS[@period]
    window ? sessions.where(updated_at: window.ago..) : sessions
  end

  # E12 — by the user's name or the investor's name; LIKE patterns escaped
  def search(sessions, term)
    return sessions if term.blank?

    like = "%#{ActiveRecord::Base.sanitize_sql_like(term)}%"
    by_user = User.where("users.first_name LIKE :q OR users.last_name LIKE :q", q: like).select(:id)
    by_investor = InvestorAccess.joins(:investor).where(entity_id: @support_agent.entity_id)
                                .where("investors.investor_name LIKE ?", like).select(:user_id)
    sessions.where(analyst_id: by_user).or(sessions.where(analyst_id: by_investor))
  end

  # user id → the investor that user's access at this fund manager is for (its first), in one query
  def investor_names(user_ids)
    InvestorAccess.joins(:investor).where(entity_id: @support_agent.entity_id, user_id: user_ids).order(:id)
                  .pluck(:user_id, "investors.investor_name")
                  .each_with_object({}) { |(user_id, name), names| names[user_id] ||= name }
  end

  # The search box's text (search[value]); a malformed `search` param (a plain string) means no search
  def search_term
    search = params[:search]
    search.respond_to?(:key?) ? search[:value].to_s.strip.first(100) : ""
  end

  # The search box's "per page" field, 1–100
  def per_page
    params[:per_page].present? ? params[:per_page].to_i.clamp(1, 100) : PER_PAGE
  end
end
