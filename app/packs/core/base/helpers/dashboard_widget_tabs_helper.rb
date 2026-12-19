# The tabs of the Dashboard Widgets page: one per dashboard, with what that dashboard is.
module DashboardWidgetTabsHelper
  # Short labels, because nine full names do not fit on one row; the full name is the heading inside the tab.
  # Keyed in the order shown.
  # A method, not a constant: helpers load at boot, and DashboardWidget cannot load before its table exists (a new
  # test database).
  def dashboard_tab_details
    {
      DashboardWidget::FM_LANDING_PAGE => { label: "FM Landing", icon: "home-2", about: "Your firm's home page: what your team sees first after logging in." },
      DashboardWidget::LP_LANDING_PAGE => { label: "LP Landing", icon: "users", about: "The investor's home page: what your LPs see first after logging in." },
      DashboardWidget::OPS_LANDING_PAGE => { label: "Ops Landing", icon: "briefcase", about: "A spare home page type with no built-in widgets yet. For the investor relations page, use the IR tab." },
      DashboardWidget::FUND_DASHBOARD => { label: "Fund", icon: "building-bank", about: "The dashboard of a single fund: ratios, cashflows, calls, distributions and investors." },
      DashboardWidget::PORTFOLIO_DASHBOARD => { label: "Portfolio", icon: "chart-pie", about: "The portfolio of a single fund: that fund's investments, IRR and FMV." },
      DashboardWidget::AGGREGATED_PORTFOLIO_DASHBOARD => { label: "All Portfolios", icon: "device-analytics", about: "The portfolio across all your funds: every company together, with charts and ratios." },
      DashboardWidget::INVESTOR_DASHBOARD => { label: "Investor", icon: "user-circle", about: "The page of one investor (LP): their commitments, documents, ratios and pending actions." },
      DashboardWidget::PORTFOLIO_COMPANY_DASHBOARD => { label: "Company", icon: "building", about: "The page of one portfolio company: KPIs, valuations, cap table and documents." },
      DashboardWidget::OPS_DASHBOARD => { label: "IR", icon: "messages", about: "The IR Dashboard, under Stakeholders in the menu: who to contact, follow-ups, approvals and what is coming up." }
    }
  end

  # A dashboard with neither built-in nor saved widgets (Ops Landing Page) has nothing to show, so it gets no tab unless it is open
  # @return [Array<Hash>] { name:, label:, icon:, count: }
  def dashboard_widget_tabs(open_tab)
    counts = policy_scope(DashboardWidget).group(:dashboard_name).count
    dashboard_tab_details.filter_map do |name, tab|
      count = counts.fetch(name, 0)
      next if count.zero? && name != open_tab && DashboardWidget.default_widgets_for(name).empty?

      { name:, label: tab[:label], icon: tab[:icon], count: }
    end
  end

  # The built-in widgets the dashboard's Default layout shows today, or [] once it has an enabled widget of its own
  # (the same test as configured_dashboard_widgets)
  def built_in_widgets(dashboard_name)
    return [] if policy_scope(DashboardWidget).enabled.exists?(dashboard_name:, name: "Default")

    DashboardWidget.default_widgets_for(dashboard_name)
  end
end
