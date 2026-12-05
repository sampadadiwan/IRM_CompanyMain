class AuditDownloadJob < ApplicationJob
  def perform(params, user_id: nil)
    # Get the audits
    @user = User.find(user_id)
    # Ensure we can only download audits that the user has access to
    @audits = AuditPolicy::Scope.new(@user, Audit).resolve
    # Apply the screen's filters (one record, one user, dates) and its row cap, so the file holds the rows
    # the screen listed and never the firm's whole history in one job (AuditTrailFilter)
    @audits = AuditTrailFilter.apply(@audits.ransack(params[:q]).result.includes(:user).order(id: :desc), params)
    @audits = @audits.limit(AuditTrailFilter::DOWNLOAD_LIMIT) if AuditTrailFilter.download_capped?(params)

    # Render the XL
    controller = ActionController::Base.new
    controller.request = ActionDispatch::TestRequest.create
    controller.response = ActionDispatch::TestResponse.new
    controller.instance_variable_set(:@audits, @audits)
    xl = controller.render_to_string(template: 'audits/index', formats: [:xlsx])

    # Write to a file and then delete it after email
    file = Tempfile.new(['audits', '.xlsx'])
    file.binmode
    file.write(xl)
    file.rewind

    # Email out the XL file
    UserMailer.with(user_id: @user.id, entity_id: @user.entity_id, file:).audit_download.deliver_now

    # Close and delete the file
    file.close
    file.unlink
  end
end
