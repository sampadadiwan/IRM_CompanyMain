# Who may see and handle meetings read from Granola (granola-notes-sync, card ⑥): whoever may see the connection that
# holds them (IntegrationConnectionPolicy), nobody else. Which investors a person may file on is checked per investor
# (GranolaMeetingReview). Worked examples E10, X6.
class GranolaMeetingPolicy < ApplicationPolicy
  class Scope < BaseScope
    def resolve
      scope.where(external_type: GranolaMeetingStore::TYPE, integration_connection_id: GranolaMeetingPolicy.connections(user).select(:id))
    end
  end

  # The user's Granola connections, disconnected ones too: their meetings stay listed
  def self.connections(user)
    IntegrationConnectionPolicy::Scope.new(user, IntegrationConnection).resolve.where(provider: "granola")
  end

  # The page and its menu link: someone with a Granola connection to look at
  def index?
    self.class.connections(user).exists?
  end

  def show?
    record.external_type == GranolaMeetingStore::TYPE && IntegrationConnectionPolicy.new(user, record.integration_connection).show?
  end

  def file? = show?
  def file_form? = file?
  def discard? = show?
  def rematch? = show?
end
