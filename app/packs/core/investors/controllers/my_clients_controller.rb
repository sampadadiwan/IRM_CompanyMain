# GET /my_clients: every client of the signed-in investor advisor together (MyClientsReport), on screen or as Excel.
# Read only: a row's button switches into the client and opens the record, whose own page checks access again.
class MyClientsController < ApplicationController
  # The list inside the dashboard widget (my_clients/widgets/_lp_my_clients)
  WIDGET_FRAME = "my_clients_list".freeze
  after_action :verify_authorized

  def show
    authorize(:my_client, :show?)
    @report = MyClientsReport.new(user: current_user, filters: params.permit(:client_id, :firm_id, :section, :status))
    # A filter used in the dashboard widget redraws only its list
    return render(partial: "my_clients/widgets/lp_my_clients_list", locals: { report: @report }) if turbo_frame_request_id == WIDGET_FRAME

    @bread_crumbs = { 'My Clients': nil }
    respond_to do |format|
      format.html
      format.xlsx { render xlsx: "show", filename: "My Clients.xlsx" }
    end
  end
end
