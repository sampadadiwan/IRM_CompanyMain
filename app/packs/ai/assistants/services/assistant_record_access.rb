# frozen_string_literal: true

# S-2 — one record an assistant lookup was asked about by id: in the user's Pundit scope AND allowed by the
# policy's show?, exactly what the record's show screen opens (the same two checks McpRecordLookup.find makes).
# A record that does not exist, one in another firm and one the user may not open all read the same (nil), so a
# lookup never confirms that an id exists.
#
# Only for lookups of ONE record. Lists keep following the index screen (the scope alone): for an RM the scope
# lists calls, distributions and remittances that show? refuses, so a per-row show? would make the assistant
# list less than the index screen does (design D-S2, docs/modules/ai/support_assistant_engine_fixes.md §7 S-2).
module AssistantRecordAccess
  module_function

  # @param user [User]
  # @param model_or_scope [Class, ActiveRecord::Relation] a model (its Pundit scope is applied) or a relation
  #   that is already the user's scope narrowed further (for example the portfolio companies)
  # @param id [Integer, String]
  # @return [ApplicationRecord, nil] the record, or nil when it is not found or the user may not open it
  def find(user, model_or_scope, id)
    return nil if id.blank?

    # S-2 — the scope first: the user's firm (or what is shared with them)
    relation = model_or_scope.is_a?(Class) ? Pundit.policy_scope(user, model_or_scope) : model_or_scope
    record = relation.find_by(id: id)

    # S-2 — then the policy: module flags, role and per-record rules the scope does not carry
    record if record && Pundit.policy(user, record).show?
  end
end
