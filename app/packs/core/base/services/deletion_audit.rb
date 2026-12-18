# frozen_string_literal: true

# Who deleted soft-deleted records, and when. ONE place for the answer so the "Deleted By" column of the
# show_deleted screen (ApplicationController#show_deleted) and the list_deleted_documents tool (MCP + Jarvis)
# can never disagree about it.
#
# `audits` is one of the very large tables, so this is a single query bounded to the ids asked for, on the
# (auditable_type, auditable_id, version) index, selecting only the columns it needs (audited_changes is a
# serialized blob and is never loaded).
#
# Paranoia's #destroy runs the destroy callbacks, so audited records a soft delete as action "destroy". But
# `Audited.current_user_method` only resolves inside a request: a delete from a background job, an import or
# a cascading `dependent: :destroy` child writes an audit with no user, and such a row has no :user here.
# A record can be deleted, restored and deleted again: ordering by version/id and indexing last keeps the
# most recent deletion.
module DeletionAudit
  Deletion = Struct.new(:user, :at, :ip, keyword_init: true)

  # The most records one "deleted by" filter will look through (it filters in Ruby over one bounded audits query)
  MAX_FILTER_CANDIDATES = 5000

  module_function

  # @param model_class [Class] a soft-deletable model (STI subclasses resolve to their base class)
  # @param ids [Array<Integer>] the records on screen / in the answer
  # @return [Hash{Integer=>Deletion}] id => who/when/where; records deleted by "System" (no user recorded) are
  #   present with user nil, unlike a record never deleted
  def users_for(model_class, ids)
    ids = Array(ids).compact.uniq
    return {} if ids.empty?

    audits = Audit.where(auditable_type: model_class.base_class.name, auditable_id: ids, action: "destroy")
                  .select(:id, :auditable_id, :user_id, :user_type, :remote_address, :created_at, :version)
                  .order(:version, :id)
                  .index_by(&:auditable_id)

    # Resolved by hand rather than with `includes(:user)`: User is acts_as_paranoid too (see Trackable), so the
    # association's default scope hides a since-deleted user and the answer would say "System" for a real person.
    user_ids = audits.each_value.filter_map { |a| a.user_id if a.user_type == "User" }.uniq
    users = user_ids.empty? ? {} : User.with_deleted.where(id: user_ids).index_by(&:id)

    audits.transform_values do |a|
      Deletion.new(user: (users[a.user_id] if a.user_type == "User"), at: a.created_at, ip: a.remote_address)
    end
  rescue StandardError => e
    Rails.logger.warn("[DeletionAudit] could not load deletion audits for #{model_class}: #{e.class}")
    {}
  end

  # The users-only view the show_deleted screen's column reads: id => User (System deletions left out)
  # @return [Hash{Integer=>User}]
  def user_map(model_class, ids)
    users_for(model_class, ids).transform_values(&:user).compact
  end

  # Keeps the records of `scope` whose latest deletion was by a user whose name contains `name`.
  # Bounded: looks at no more than MAX_FILTER_CANDIDATES records, newest deletion first.
  # @param scope [ActiveRecord::Relation] already narrowed by every other filter and by the viewer's access
  # @return [ActiveRecord::Relation]
  def deleted_by(scope, name)
    needle = name.to_s.squish.downcase
    return scope if needle.empty?

    candidate_ids = scope.reorder(deleted_at: :desc).limit(MAX_FILTER_CANDIDATES).pluck(:id)
    matching = users_for(scope.klass, candidate_ids).select do |_id, deletion|
      deletion.user && deletion.user.full_name.squish.downcase.include?(needle)
    end.keys
    scope.where(id: matching)
  end
end
