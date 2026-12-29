# Role names as coloured badges with an icon and a tooltip saying what the role allows - used by
# the Users list (UserDecorator#role_names) and the Advisors list (a grant's Allowed Roles).
module RoleBadgesHelper
  ROLE_BADGES = {
    "company_admin" => { label: "Company Admin", icon: "ti-crown", tint: "warning",
                         help: "Administers the company: settings, users, and every fund, investor and document." },
    "employee" => { label: "Employee", icon: "ti-user", tint: "info",
                    help: "Back-office staff. Sees only the funds, deals and records they have been given access to." },
    "approver" => { label: "Approver", icon: "ti-checks", tint: "success",
                    help: "Can act in approval workflows." },
    "investor" => { label: "Investor", icon: "ti-coin", tint: "secondary",
                    help: "Sees what their stakeholder has been given access to, as an LP." },
    "investor_advisor" => { label: "Advisor", icon: "ti-user-star", tint: "primary",
                            help: "An advisor who can switch into the companies that have granted them access." },
    "advisor" => { label: "Advisor", icon: "ti-user-star", tint: "primary",
                   help: "Advisor access." },
    "rm" => { label: "RM", icon: "ti-users-group", tint: "primary",
              help: "Relationship manager (being removed): no longer given to anyone." },
    "holding" => { label: "Holding", icon: "ti-building", tint: "secondary",
                   help: "Holding company user." },
    "support" => { label: "Support", icon: "ti-lifebuoy", tint: "danger",
                   help: "CapHive support staff." },
    "super" => { label: "Super", icon: "ti-shield-star", tint: "danger",
                 help: "CapHive platform administrator." }
  }.freeze

  def role_badges(names)
    names = Array(names).map(&:to_s).compact_blank.uniq
    return tag.span("—", class: "text-muted") if names.empty?

    safe_join(names.map do |name|
      meta = ROLE_BADGES.fetch(name) { { label: name.humanize.titleize, icon: "ti-tag", tint: "secondary", help: name.humanize } }
      tag.span(class: "badge bg-#{meta[:tint]}-subtle text-#{meta[:tint]} me-1 mb-1",
               data: { bs_toggle: "tooltip" }, title: meta[:help]) do
        safe_join([tag.i(class: "ti #{meta[:icon]} me-1"), meta[:label]])
      end
    end)
  end
end
