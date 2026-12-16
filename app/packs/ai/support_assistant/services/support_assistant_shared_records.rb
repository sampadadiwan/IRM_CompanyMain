# frozen_string_literal: true

# H48, X75 — may a colleague open someone else's Support Assistant conversation? Its answers were worked out
# with the asker's access, so the colleague must be able to open every record the conversation points at:
#   - each link in its answers (markdown or HTML, relative or on our own host), and each record id the link
#     names: /capital_commitments/5, /funds/3/dashboard, /account_entries?fund_id=3
#   - the page each question was asked from (H35, the question's page_ref)
#   - the record the window was about, unless that is the asker or the agent itself
# Each record's own policy decides (show?). One refusal refuses the whole conversation; a record type without
# a policy counts as refused. A link that names no record of ours (a guide, a list, another site) has nothing
# to check. A record deleted since has nothing left to show.
#
# @see AgentChatSessionPolicy
class SupportAssistantSharedRecords
  # More links than this are not checked one by one: the conversation is refused
  MAX_LINKS = 300
  # [text](/path) and href="/path" — relative, or absolute on any host (our own hosts are read below)
  LINK = %r{\]\(\s*(https?://[^)\s]+|/[^)\s]*)|href\s*=\s*["'](https?://[^"']+|/[^"']*)["']}

  def initialize(session)
    @session = session
  end

  # @param user [User]
  # @return [Boolean]
  def all_viewable_by?(user)
    records = record_refs
    return false if records.nil?

    records.all? { |klass, id| viewable?(user, klass, id) }
  end

  private

  # @return [Array<Array(Class, String)>, nil] distinct [model, id] pairs; nil when there are too many links
  def record_refs
    paths = linked_paths + page_paths
    return nil if paths.size > MAX_LINKS

    refs = paths.flat_map { |path| refs_in(path) }
    refs << [@session.chattable_type.safe_constantize, @session.chattable_id.to_s] if chattable_checked?
    refs.uniq
  end

  # The paths of every link in the answers, on our own hosts only
  def linked_paths
    texts = @session.agent_chat_messages.where(role: "assistant").pluck(:content)
    texts.flat_map { |text| text.to_s.scan(LINK).map { |relative, href| own_path(relative || href) } }.compact.uniq
  end

  # The page each question was asked from (H35), whether or not its chip was left on
  def page_paths
    @session.agent_chat_messages.where(role: "user").pluck(:metadata).filter_map { |meta| meta.to_h.dig("page_ref", "path").presence }.uniq
  end

  # "/funds/3" for a relative link, or for an absolute one on our own host; nil for another site
  def own_path(link)
    uri = URI.parse(link.to_s.strip)
    return link if uri.host.nil? && link.start_with?("/") && !link.start_with?("//")

    uri.request_uri if own_host?(uri.host)
  rescue URI::InvalidURIError
    nil
  end

  def own_host?(host)
    host = host.to_s.downcase
    own = ENV.fetch("HOST", nil).to_s.split(":").first.to_s.downcase
    base = ENV.fetch("BASE_DOMAIN", nil).to_s.split(":").first.to_s.downcase
    host.present? && (host == own || (base.present? && (host == base || host.end_with?(".#{base}"))))
  end

  # The records one path names: the page's own (controller + :id) and every *_id in its route or query
  #
  # @return [Array<Array(Class, String)>]
  def refs_in(path)
    uri = URI.parse(path)
    params = Rails.application.routes.recognize_path(uri.path, method: :get)
    query = Rack::Utils.parse_nested_query(uri.query.to_s)
    refs = []
    refs << [model_for(params[:controller]), params[:id].to_s] if params[:id].present?
    params.merge(query.select { |_key, value| value.is_a?(String) }.symbolize_keys).each do |key, value|
      next unless key.to_s.end_with?("_id") && value.to_s.match?(/\A\d+\z/)

      refs << [model_for(key.to_s.delete_suffix("_id")), value.to_s]
    end
    # A name that is no model of ours (a guide's slug, a report's tab) holds no record
    refs.select { |klass, _id| klass }
  rescue URI::InvalidURIError, ActionController::RoutingError
    # Not one of our pages: nothing behind it to check
    []
  end

  # "admin/capital_commitments" or "capital_commitment" → CapitalCommitment, when that is one of our models
  def model_for(name)
    klass = name.to_s.split("/").last.to_s.classify.safe_constantize
    klass if klass.is_a?(Class) && klass < ApplicationRecord
  end

  # The window's own record, unless it is the asker (the dashboard window) or the agent (no record named)
  def chattable_checked?
    return false if @session.chattable_id.blank?
    return false if @session.chattable_type == "User" && @session.chattable_id == @session.analyst_id

    @session.chattable_type != "SupportAgent"
  end

  def viewable?(user, klass, id)
    return false unless klass

    record = klass.find_by(id:)
    # Deleted since: nothing of it left to show
    return true unless record

    policy = Pundit.policy(user, record)
    policy.present? && policy.show?
  end
end
