# Admin › KRA connections: CapHive super users add a fund's own login at CVL KRA and test it
# (openspec/changes/archive/2026-12-24-kra-direct-cvl, ①).
module Admin
  class KraConnectionsController < Admin::ApplicationController
    before_action :require_super_user

    # POST /admin/kra_connections/:id/test_connection
    def test_connection
      connection = requested_resource
      authorize connection
      ok, message = Kra::Cvl::ConnectionTest.call(connection)
      redirect_to admin_kra_connection_path(connection),
                  ok ? { notice: "Connected" } : { alert: "Test failed: #{message}" }
    end

    private

    def scoped_resource
      action_name == "index" ? super.includes(:entity) : super
    end

    def require_super_user
      redirect_to "/", alert: "Not authorized." unless current_user&.has_cached_role?(:super)
    end
  end
end
