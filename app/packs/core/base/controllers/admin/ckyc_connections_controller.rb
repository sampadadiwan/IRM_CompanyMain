# Admin › CKYC connections: CapHive super users add a fund's hosted CKYC service, test it and
# download its public certificates (openspec/changes/ckyc-2-0-digio, ① · business-rules § 1).
module Admin
  class CkycConnectionsController < Admin::ApplicationController
    before_action :require_super_user

    # POST /admin/ckyc_connections/:id/test_connection
    def test_connection
      connection = requested_resource
      authorize connection
      ok, message = Ckyc::ConnectionTest.call(connection)
      redirect_to admin_ckyc_connection_path(connection),
                  ok ? { notice: "Connected" } : { alert: "Test failed: #{message}" }
    end

    # GET /admin/ckyc_connections/:id/certificate?name=mtls
    def certificate
      connection = requested_resource
      authorize connection
      name = CkycConnection::CERTIFICATES.find { |n| n == params[:name].to_s }
      pem = name && connection.certificate_pem(name)
      return redirect_to(admin_ckyc_connection_path(connection), alert: "No such certificate") if pem.blank?

      send_data pem, filename: "#{connection.entity.name.parameterize}-#{name}.crt", type: "application/x-x509-ca-cert"
    end

    private

    def require_super_user
      redirect_to "/", alert: "Not authorized." unless current_user&.has_cached_role?(:super)
    end
  end
end
