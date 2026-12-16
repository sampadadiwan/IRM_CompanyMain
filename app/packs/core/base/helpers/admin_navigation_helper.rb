# Left menu of the Administrate admin screens (admin/application/_navigation.html.erb).
#
# The menu used to be a hard-coded list, so admin screens added later (roles, notifications,
# validation rules, audits ...) were reachable only by typing the URL. It is now built from the
# admin routes: every resource with an index route and a controller is listed, in the group named
# below or under "Other" if no group names it, and only if the user's policy allows its index.
module AdminNavigationHelper
  ADMIN_NAV_GROUPS = [
    { label: "Entities & Users", icon: "ti-users",
      resources: %w[entities users investors investor_accesses ckyc_connections kra_connections] },
    { label: "Funds", icon: "ti-building-bank",
      resources: %w[funds fund_formulas capital_calls capital_commitments capital_remittances capital_remittance_payments
                    capital_distributions capital_distribution_payments] },
    { label: "Deals", icon: "ti-briefcase",
      resources: %w[deals deal_activities deal_investors] },
    { label: "Startups", icon: "ti-rocket",
      resources: %w[investments aggregate_investments holdings funding_rounds option_pools excercises valuations
                    interests offers secondary_sales] },
    { label: "Approvals & Access", icon: "ti-checklist",
      resources: %w[approvals approval_responses access_rights] },
    { label: "Documents", icon: "ti-files",
      resources: %w[documents folders e_signatures reports] },
    { label: "System", icon: "ti-settings",
      resources: %w[notifications quick_links quick_link_steps validation_rules validation_rule_overrides
                    support_console_queries support_assistant_reads whatsapp_logs audited/audits] }
  ].freeze

  OTHER_GROUP = { label: "Other", icon: "ti-dots" }.freeze

  # [{ label:, icon:, resources: ["funds", ...] }, ...] - only groups with something to show
  def admin_nav_groups
    available = Administrate::Namespace.new(namespace).resources_with_index_route.map(&:to_s)
                                       .select { |resource| admin_nav_visible?(resource) }

    groups = ADMIN_NAV_GROUPS.map { |group| group.merge(resources: group[:resources] & available) }
    listed = ADMIN_NAV_GROUPS.flat_map { |group| group[:resources] }
    groups << OTHER_GROUP.merge(resources: available - listed)

    groups.reject { |group| group[:resources].empty? }.map do |group|
      group.merge(resources: group[:resources].sort_by { |resource| display_resource_name(resource).to_s })
    end
  end

  private

  # A route alone is not enough: some admin routes have no controller (or no dashboard) behind them
  # and would 500 when clicked.
  def admin_nav_visible?(resource)
    return false unless "#{namespace.to_s.camelize}::#{resource.camelize}Controller".safe_constantize

    show_action?(:index, model_from_resource(resource))
  rescue NameError, Pundit::NotDefinedError
    false
  end
end
