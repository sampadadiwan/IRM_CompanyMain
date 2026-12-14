# Possible duplicates of a CKYC registration (design ⑨, H24-H25, E41, X20-X22, X24): the matches the
# registry reported, and the fund's decision. Only fund users who can verify the KYC
# (CkycSubmissionPolicy); never the investor, never another firm.
class CkycSubmissionsController < ApplicationController
  before_action :set_submission
  after_action :verify_authorized

  def matches
    @investor_kyc = @submission.investor_kyc
    refresh_matches if @submission.awaiting_decision? && @submission.match_records.empty?
    @applicant = applicant_row
    @bread_crumbs = { KYCs: investor_kycs_path, @investor_kyc.full_name.to_s => investor_kyc_path(@investor_kyc),
                      "Possible duplicates" => matches_ckyc_submission_path(@submission) }
  end

  def decide
    result = Ckyc::DecideMatch.new(@submission, current_user).call(params[:decision].to_s, ckyc_number: params[:ckyc_number].presence)
    if result.ok?
      redirect_to investor_kyc_path(@submission.investor_kyc, anchor: "ckyc_panel"), notice: result.message
    elsif @submission.awaiting_decision?
      redirect_to matches_ckyc_submission_path(@submission), alert: result.message
    else
      redirect_to investor_kyc_path(@submission.investor_kyc, anchor: "ckyc_panel"), alert: result.message
    end
  end

  private

  def set_submission
    @submission = CkycSubmission.find(params[:id])
    authorize(@submission)
  end

  # The fund's own applicant, shown above the matches to compare with: what the registry echoed back
  # (applicants_record) or else what we sent, from the KYC's CKYC details
  def applicant_row
    echoed = @submission.applicant
    details = Ckyc::RegistrationDetails.for(@investor_kyc)
    birth = @investor_kyc.birth_date
    {
      "applicant_name" => echoed["applicant_name"].presence || @investor_kyc.full_name,
      "applicant_fathers_or_spouse_name" => echoed["applicant_fathers_or_spouse_name"].presence ||
        [details.relation_first_name, details.relation_last_name].compact_blank.join(" "),
      "age" => echoed["age"].presence || age_on(birth&.to_date),
      "gender" => echoed["gender"].presence || details.gender,
      "mobile" => echoed["mobile"].presence || details.mobile, "email" => echoed["email"].presence || details.email,
      "photograph" => echoed["photograph"].presence || photo_base64(details.document(details.photo_document_id))
    }
  end

  # Whole years, as the registry shows age
  def age_on(birth)
    return if birth.nil?

    today = Time.zone.today
    today.year - birth.year - (today.strftime("%m%d") < birth.strftime("%m%d") ? 1 : 0)
  end

  def photo_base64(document)
    return unless document&.image? && document.file.size.to_i < 1.megabyte

    Base64.strict_encode64(document.file.read)
  ensure
    document&.file&.rewind if document&.file.respond_to?(:rewind)
  end

  # The poll couldn't read the matches when the registry asked for a decision: read them now. This is a
  # GET, which runs on the read replica, so the writes go to the primary explicitly.
  def refresh_matches
    client = @submission.entity.ckyc_connection&.client
    return if client.nil?

    matches = client.probable_matches(@submission.ckyc_identity.customer_ref)
    ActiveRecord::Base.connected_to(role: :writing) do
      @submission.update!(matches:)
      @submission.log_calls!(client.calls)
    end
  rescue Ckyc::NotUsable, Ckyc::Client::Error => e
    flash.now[:alert] = Ckyc::Lookup::REGISTRY_DOWN_MESSAGE
    Rails.logger.warn("CKYC matches unavailable for submission #{@submission.id}: #{e.message}")
  end
end
