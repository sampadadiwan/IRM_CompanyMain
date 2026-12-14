# frozen_string_literal: true

# Who is staff of a company, and what role they hold there.
#
# Staff = the company's employees (users whose entity_id is the company) PLUS Fund Advisors: users
# holding an InvestorAdvisor grant ON the company whose allowed roles include a staff role. An
# advisor's users.entity_id is wherever they last switched (docs/modules/investors/investor_advisors.md),
# so "entity_id == company" alone drops every advisor working in another client at that moment.
#
# Roles in the company: an advisor's come from THEIR GRANT on it, never from rolify's global roles,
# which carry whatever the persona they are switched into gave them (D3).
#
# Access is not decided here - only who may be picked (task assignee, workflow actor/owner) and who
# is told (maker-checker, weekly digest). Opening anything still needs a switch.
# Design: openspec/changes/fund-advisor-staff-notifications/design.md (card ②, D1-D3, D6)
class EntityStaff
  # D2 — rm-only and investor-only grants are not staff (E6, E7)
  STAFF_ROLES = %w[employee approver company_admin].freeze

  ADVISOR_LABEL = "(Fund Advisor)"

  class << self
    def for(entity)
      new(entity)
    end

    %i[users picker_options member? with_role role? grant_for as_staff].each do |name|
      define_method(name) { |entity, *args| new(entity).public_send(name, *args) }
    end
  end

  attr_reader :entity

  def initialize(entity)
    @entity = entity
  end

  # Employees (as entity.employees, unchanged) plus active advisors with a staff grant. A relation,
  # so callers chain .active / .with_tag / .where(id:). Two queries: grants, then users.
  def users
    return User.none if entity.nil?

    ids = advisor_grants.keys
    scope = User.where(entity_id: entity.id)
    ids.empty? ? scope : scope.or(User.where(id: ids))
  end

  # [label, id] for selects, ordered by name; advisors are marked so the company can tell them from
  # its own people. Labels go through options_for_select / form.select, which escape them (X1).
  def picker_options
    users.order(:first_name, :last_name).map do |user|
      label = advisor?(user) ? "#{user.full_name} #{ADVISOR_LABEL}" : user.full_name
      [label, user.id]
    end
  end

  # H4, H7, X1-X3 — may this user be picked / told as staff of the company?
  def member?(user)
    return false if user.nil? || entity.nil?

    user.entity_id == entity.id || advisor_grants.key?(user.id)
  end

  # E3 — the role in THIS company: the grant's allowed roles for an advisor (switched in or not),
  # rolify's roles for an employee.
  def role?(user, role)
    return false unless member?(user)

    grant_roles = advisor_grants[user.id]
    return grant_roles.include?(role.to_s) if grant_roles

    user.has_cached_role?(role.to_sym)
  end

  # Active staff holding the role in this company (H1, H3, E4). Roles are preloaded once.
  def with_role(role)
    users.where(active: true).includes(:roles).to_a.select { |user| role?(user, role) }
  end

  # The user's staff grant on this company, or nil (used by the delivery gate, D4).
  def grant_for(user)
    return nil if user.nil? || entity.nil?
    return nil unless advisor_grants.key?(user.id)

    @grant_records ||= {}
    @grant_records[user.id] ||= InvestorAdvisor.find_by(entity_id: entity.id, user_id: user.id)
  end

  # The user as they act inside this company: themselves when they are in it now (an employee, or an
  # advisor switched in), else - for a Fund Advisor switched elsewhere or at home - the read-only
  # User#switched_persona of their grant, so anything built "for this person" (the weekly digest's
  # TaskPolicy scope, fund deadlines, events) shows this company's view, not the one they are in (H10, E14).
  def as_staff(user)
    return user if user.nil? || user.entity_id == entity&.id

    grant = grant_for(user)
    (grant && user.switched_persona(grant)) || user
  end

  def advisor?(user)
    advisor_grants.key?(user.id)
  end

  private

  # { user_id => [allowed role names] } for active staff grants on an active company. Deleted grants
  # are excluded by InvestorAdvisor's paranoid default scope (E9), inactive companies count no
  # advisors (E10), deactivated users are left out (E8). allowed_roles is a serialized Array, so
  # the staff-role test runs in Ruby over the company's handful of grants.
  def advisor_grants
    @advisor_grants ||= entity&.active? ? load_advisor_grants : {}
  end

  def load_advisor_grants
    InvestorAdvisor.joins(:user).where(entity_id: entity.id, users: { active: true })
                   .pluck(:user_id, :allowed_roles)
                   .each_with_object({}) do |(user_id, allowed_roles), grants|
      roles = load_roles(allowed_roles)
      grants[user_id] = roles if roles.intersect?(STAFF_ROLES)
    end
  end

  # pluck returns the serialized column already cast for `serialize :allowed_roles, type: Array`;
  # a raw string only shows up on legacy rows, so both are accepted.
  def load_roles(value)
    roles = value.is_a?(String) ? Array(YAML.safe_load(value, permitted_classes: [Symbol])) : Array(value)
    roles.map(&:to_s)
  rescue Psych::Exception
    []
  end
end
