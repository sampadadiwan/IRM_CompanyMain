# All Administrate controllers inherit from this
# `Administrate::ApplicationController`, making it the ideal place to put
# authentication logic or other before_actions.
#
# If you want to add pagination or other controller-level concerns,
# you're free to overwrite the RESTful controller actions.
module Admin
  class ApplicationController < Administrate::ApplicationController
    include Administrate::Punditize
    include Pagy::Backend

    helper all_helpers_from_path "app/packs/core/base/helpers"

    before_action :authenticate_admin

    def dashboard_class
      "#{resource_class.name}Dashboard".constantize
    end

    # E23 — Audited asks the controller for the acting user (config/initializers/audited.rb); only WithAuthentication
    # answered, so every change made in the admin area was audited with no user. A firm's Jarvis allowance change must
    # show who made it.
    def current_user_or_support_user
      current_user
    end

    def authenticate_admin
      redirect_to '/', alert: 'Not authorized.' unless current_user&.has_role?(:super) || current_user&.has_role?(:support)
    end

    rescue_from Pundit::NotAuthorizedError do |_exception|
      redirect_to root_path, alert: "Access Denied"
    end

    # Pagy-backed index for all Admin controllers
    def index
      search_term = params[:search]
      resources = Administrate::Search.new(scoped_resource, dashboard_class.new, search_term).run

      resources = apply_resource_filters(resources) if respond_to?(:apply_resource_filters)
      resources = order.apply(resources)

      # Pagy’s internal logic is designed to fall back to Pagy::DEFAULT[:page_param] if the `page` parameter is nil
      # Our administrate index view uses params[:page] so params[:_page] is nil here falling back to Pagy::DEFAULT[:page_param] ie :page
      @pagy, @resources = pagy(resources, page: params[:_page], items: 20)

      # This builds the expected `page` object for the view
      page = Administrate::Page::Collection.new(dashboard, order: order)

      render :index, locals: {
        resources: @resources,
        search_term: search_term,
        page: page,
        pagy: @pagy,
        show_search_bar: true # or false if you don't want the search bar
      }
    end

    # LA2 — the admin panel's write actions and the policy query that guards each one when the
    # resource's policy defines an admin-specific rule (UserPolicy, AccessRightPolicy,
    # InvestorAccessPolicy: super users only). Policies without one keep Administrate's default
    # (new? / create? / edit? / update? / destroy?), so other admin screens are unchanged.
    ADMIN_WRITE_QUERIES = {
      "new" => :admin_create?, "create" => :admin_create?,
      "edit" => :admin_update?, "update" => :admin_update?,
      "destroy" => :admin_destroy?
    }.freeze

    private

    # LA2 — Administrate calls this before every action; a write action asks the admin_* query
    # when the policy has one, every other action its usual "<action>?". These replace
    # Administrate::Punditize's own definitions (its `included` block defines them on this class,
    # so `super` would reach Administrate's non-Pundit defaults) — keep the Pundit calls here.
    def authorize_resource(resource)
      # LA2-X1 / LA2-X2 — a refusal raises Pundit::NotAuthorizedError → "Access Denied"
      authorize(resource, admin_write_query(resource, action_name) || :"#{action_name}?")
    end

    # LA2 — the same rule decides whether the Edit / New / Delete buttons are drawn
    def authorized_action?(resource, action)
      query = admin_write_query(resource, action.to_s) || :"#{action}?"
      Pundit.policy!(pundit_user, resource).public_send(query)
    end

    # The admin_* query for this action, or nil to keep Administrate's own
    def admin_write_query(resource, action)
      # Only the write actions have an admin-specific rule
      query = ADMIN_WRITE_QUERIES[action]
      return nil unless query

      # Only when the resource's policy defines it (resource may be a class on the index page)
      Pundit.policy!(pundit_user, resource).respond_to?(query) ? query : nil
    end
  end
end
