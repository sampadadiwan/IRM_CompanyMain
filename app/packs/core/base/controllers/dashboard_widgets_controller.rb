class DashboardWidgetsController < ApplicationController
  helper CapitalCommitmentDashboardHelper
  before_action :set_dashboard_widget, only: %i[show edit update destroy]
  after_action :verify_authorized, except: %i[index search bulk_actions metadata_help]

  # GET /dashboard_widgets
  def index
    @bread_crumbs = { Widgets: dashboard_widgets_path }
    @q = DashboardWidget.ransack(params[:q])
    @dashboard_widgets = policy_scope(@q.result).includes(:owner)
    @dashboard_widgets = @dashboard_widgets.order(:position) if @dashboard_widgets.arel.orders.blank? && params.dig(:q, :s).blank?
    # The open tab (a dashboard), or nil for All. A dashboard picked in the filter wins, so changing it there moves to that
    # tab instead of finding nothing.
    @tab = filtered_dashboard_name || DashboardWidget.dashboard_names.find { |name| name == params[:tab] }
    @dashboard_widgets = @dashboard_widgets.where(dashboard_name: @tab).layout_first if @tab
    @dashboard_widgets = @dashboard_widgets.where(import_upload_id: params[:import_upload_id]) if params[:import_upload_id].present?
    @pagy, @dashboard_widgets = pagy(@dashboard_widgets) unless request.format == "xlsx"
  end

  def metadata_help
    # The widget form's JS always sends dashboard_name; without it WIDGETS[nil] raised (500) - 400 instead
    dashboard_name = params.require(:dashboard_name)
    widget_name = params[:widget_name]
    @dashboard_widget = DashboardWidget::WIDGETS[dashboard_name].find { |w| w.widget_name == widget_name }
  end

  # GET /dashboard_widgets/1
  def show; end

  # GET /dashboard_widgets/settings — the settings popup's form, rendered into the popup's turbo frame.
  # openspec/changes/archive/2026-11-07-dashboard-widget-inline-settings — D2; H2, H8, X1, X2, X6
  def settings
    @dashboard_widget = settings_target
    authorize @dashboard_widget, :inline_settings?
    render layout: false
  end

  # PATCH /dashboard_widgets/save_settings — saves the popup: only the settings and size (D2), saving the
  # dashboard's defaults first when it has none saved (D3). H3–H5, E3–E6, X4, X5, X7
  def save_settings
    @dashboard_widget = settings_target
    authorize @dashboard_widget, :inline_settings?
    result = DashboardWidgetSettingsSave.call(user: current_user, target: @dashboard_widget,
                                              metadata: settings_params[:metadata], size: settings_params[:size])
    if result.success?
      # The marker tells the page which widget to reload, or to refresh the page after saving the defaults
      render partial: "dashboard_widgets/settings_saved", locals: { widget: result.widget, refresh: result.refresh }
    else
      @dashboard_widget = result.widget
      render :settings, layout: false, status: :unprocessable_content
    end
  end

  def dashboard
    @dashboard_name = params[:dashboard_name] || "Ops Dashboard"
    @dashboard_names, @name = resolve_dashboard(@dashboard_name, params[:name])
    authorize DashboardWidget
  end

  # GET /dashboard_widgets/new
  def new
    @bread_crumbs = { Widgets: dashboard_widgets_path, New: nil }
    @dashboard_widget = DashboardWidget.new(params.fetch(:dashboard_widget, {}).permit(:dashboard_name, :name))
    @dashboard_widget.entity_id = current_user.entity_id
    preselect_built_in_widget
    authorize @dashboard_widget
  end

  # POST /dashboard_widgets/setup_lp_layout — creates the plain "LP" layout with the starter widgets; does nothing
  # if it already exists (E52a). Worked examples H8, E52a — openspec/changes/lp-folio-portfolio-dashboard/business-rules.md
  def setup_lp_layout
    authorize DashboardWidget.new(entity_id: current_user.entity_id), :manage_lp_layouts?
    DashboardWidget.transaction do
      copy_lp_widgets("LP", starter_lp_widgets) unless lp_layout_exists?("LP")
    end
    redirect_to dashboard_widgets_path(q: DashboardWidget.layout_filter("LP")), notice: "LP layout ready."
  end

  # POST /dashboard_widgets/new_lp_layout — "LP, <tag>" for companies with that tag, starting as a copy of "LP"
  # (E88). Refused if a layout for that tag exists. Worked example E88.
  def new_lp_layout
    authorize DashboardWidget.new(entity_id: current_user.entity_id), :manage_lp_layouts?
    tag = params[:tag].to_s.strip.first(90)
    name = "LP, #{tag}"
    return redirect_back_or_to(dashboard_widgets_path, alert: "Enter a tag for the new LP layout.") if tag.blank?
    return redirect_back_or_to(dashboard_widgets_path, alert: "An LP layout for this tag already exists.") if lp_layout_exists?(name)

    DashboardWidget.transaction do
      plain = DashboardWidget.where(entity_id: current_user.entity_id, dashboard_name: DashboardWidget::PORTFOLIO_COMPANY_DASHBOARD, name: "LP").order(:position)
      copy_lp_widgets(name, plain.exists? ? plain.to_a : starter_lp_widgets)
    end
    redirect_to dashboard_widgets_path(q: DashboardWidget.layout_filter(name)), notice: "LP layout \"#{name}\" created."
  end

  # GET /dashboard_widgets/1/edit
  def edit
    @bread_crumbs[:Edit] = nil
  end

  # POST /dashboard_widgets
  def create
    @dashboard_widget = DashboardWidget.new(dashboard_widget_params)
    @dashboard_widget.entity_id = current_user.entity_id
    authorize @dashboard_widget
    if @dashboard_widget.save
      redirect_to @dashboard_widget, notice: "Dashboard widget was successfully created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # PATCH/PUT /dashboard_widgets/1
  def update
    if @dashboard_widget.update(dashboard_widget_params)
      redirect_to @dashboard_widget, notice: "Dashboard widget was successfully updated.", status: :see_other
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # DELETE /dashboard_widgets/1
  def destroy
    @dashboard_widget.destroy!
    redirect_to dashboard_widgets_url(tab: @dashboard_widget.dashboard_name), notice: "Dashboard widget was successfully destroyed.", status: :see_other
  end

  private

  # The dashboard the filter asks for (dashboard_name = X): set by the Filter button, and by links from before the tabs
  def filtered_dashboard_name
    named = params.dig(:q, :dashboard_name_eq)
    conditions = @q.conditions.select { |c| c.attributes.map(&:name) == ["dashboard_name"] && c.predicate_name == "eq" }
    named ||= conditions.first.values.first&.value if conditions.one? && @q.base.combinator == "and"
    DashboardWidget.dashboard_names.find { |name| name == named }
  end

  # A built-in widget's badge was clicked: open the form on that widget with its built-in size, position and settings, so
  # saving it as is keeps it looking the same on the dashboard. An unknown name leaves the type unselected.
  def preselect_built_in_widget
    built_in = DashboardWidget::WIDGETS.fetch(@dashboard_widget.dashboard_name, [])
                                       .find { |widget| widget.widget_name == params.dig(:dashboard_widget, :widget_name) }
    return unless built_in

    @dashboard_widget.assign_attributes(built_in.slice(:widget_name, :size, :position, :metadata).compact)
    @dashboard_widget.tags = built_in.widget_name # required: the widget's label
  end

  # Is there already an LP layout with these tokens (ignoring case and spaces)?
  def lp_layout_exists?(name)
    tokens = DashboardWidget.layout_tokens(name).sort
    DashboardWidget.lp_layout_names_for(current_user.entity_id).any? { |existing| DashboardWidget.layout_tokens(existing).sort == tokens }
  end

  # Catalogue entries for the starter widgets (Data Card, Key KPIs, Valuations) — Key KPIs only with the KPI module (E97)
  def starter_lp_widgets
    catalogue = DashboardWidget::PORTFOLIO_COMPANY_WIDGETS.index_by(&:widget_name)
    (DashboardWidget::LP_STARTER_WIDGETS & DashboardWidget.lp_safe_widget_names(current_user.entity)).map { |name| catalogue.fetch(name) }
  end

  # Saves copies of the given widgets into an LP layout (widget, size, position, labels, metadata)
  def copy_lp_widgets(name, widgets)
    widgets.each_with_index do |widget, index|
      DashboardWidget.create!(entity_id: current_user.entity_id, dashboard_name: DashboardWidget::PORTFOLIO_COMPANY_DASHBOARD, name:,
                              widget_name: widget.widget_name, size: widget.size, position: widget.position || (index + 1),
                              tags: widget.tags.presence || widget.widget_name, enabled: true,
                              metadata: widget.metadata.presence || DashboardWidget::LP_STARTER_METADATA[widget.widget_name],
                              display_name: true, tag_list: widget.tag_list)
    end
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_dashboard_widget
    @dashboard_widget = DashboardWidget.find(params[:id])
    authorize @dashboard_widget
    @bread_crumbs = { Widgets: dashboard_widgets_path }
    @bread_crumbs[@dashboard_widget.dashboard_name.to_s] = dashboard_widgets_path(tab: @dashboard_widget.dashboard_name) if @dashboard_widget.dashboard_name.present?

    @bread_crumbs[@dashboard_widget.widget_name.to_s] = dashboard_widget_path(@dashboard_widget)
  end

  # The widget the settings popup is for: a saved widget of the user's firm (X2 — another firm's id is not found),
  # or a default widget named by dashboard, layout and widget name, looked up in the catalogue (X6 — an unknown
  # dashboard or widget name is not found; nothing is constantized or evaluated)
  def settings_target
    return policy_scope(DashboardWidget).find(params[:widget_id]) if params[:widget_id].present?

    dashboard_name = params[:dashboard_name].to_s
    definition = DashboardWidget::WIDGETS.fetch(dashboard_name) { raise ActiveRecord::RecordNotFound }
                                         .find { |widget| widget.widget_name == params[:widget_name].to_s }
    raise ActiveRecord::RecordNotFound unless definition

    DashboardWidget.new(entity_id: current_user.entity_id, dashboard_name:, name: params[:layout].presence || "Default",
                        widget_name: definition.widget_name, size: definition.size, metadata: definition.metadata,
                        tags: definition.widget_name, position: definition.position)
  end

  # X7 — the popup changes only the settings and the size; never the firm, the dashboard or the widget type
  def settings_params
    params.fetch(:dashboard_widget, {}).permit(:metadata, :size)
  end

  # Only allow a list of trusted parameters through.
  def dashboard_widget_params
    params.require(:dashboard_widget).permit(:dashboard_name, :name, :entity_id, :owner_id, :owner_type, :widget_name, :position, :metadata, :enabled, :tags, :size, :display_name, :display_tag, :show_menu, :tag_list)
  end
end
