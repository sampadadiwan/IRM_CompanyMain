# The CKYC/KRA lookup steps opened from the signed KYC link (the "Request updates" / KYC request email):
# the investor completes the lookup without signing in, as the person the link was sent to.
#
# The link's KYC is the only KYC a step may touch: a step naming another KYC is refused (X3, X4), and a
# submitted KYC is read-only from the link (X5). The sign-in skip is not here: each controller keeps ONE
# skip_before_action :authenticate_user! line naming its link actions, so the allowlist stays readable there.
module SignedKycLink
  extend ActiveSupport::Concern

  # The lookup steps only. The existing link actions (show, edit, update, doc_first_upload, processing,
  # extract_docs_data) keep resolving the link in set_investor_kyc.
  LINK_ACTIONS = {
    "investor_kycs" => %i[compare_kyc_datas download_kra_data fetch_ckyc_data assign_kyc_data],
    # edit/update: the CKYC/KRA data form, to correct the PAN, mobile or date of birth and fetch again
    "kyc_datas" => %i[compare_ckyc_kra send_ckyc_otp download_ckyc_with_otp choose_ckyc_record select_ckyc_record refresh edit update]
  }.freeze

  # Where a new-or-existing KYC lookup form puts the KYC id
  LOOKUP_FORM_SCOPES = %i[individual_kyc non_individual_kyc investor_kyc].freeze

  included do
    # Prepended so the link is resolved before authenticate_user!, set_investor_kyc / set_kyc_data and any
    # authorize: a refused link stops the chain here
    prepend_before_action :resolve_signed_kyc_link, only: LINK_ACTIONS.fetch(controller_path.split("/").last),
                                                    if: -> { params[:signed_id].present? }
    helper_method :kyc_link_params
  end

  private

  # Pundit authorizes the person the link was sent to; without a link, the signed-in user
  def pundit_user
    @signed_id_user || current_user
  end

  # Merged into every in-flow URL and redirect, so the next step still carries the link (H1–H6). Set once the
  # link is checked: here for the lookup steps, in InvestorKycsController#set_investor_kyc for the KYC pages
  def kyc_link_params
    @signed_id_user && params[:signed_id].present? ? { signed_id: params[:signed_id] } : {}
  end

  def resolve_signed_kyc_link
    find_by_signed_id_for_user(params[:signed_id])
    # X1, X2 — expired, tampered or revoked link, or a person no longer entitled to the KYC
    return render_invalid_signed_link(reason: :invalid) unless @signed_id_user && @investor_kyc

    # X3, X4, E4 — the step names another KYC than the link's (or, for the lookup form, none at all)
    step_kyc_id = step_investor_kyc_id
    return render_invalid_signed_link(reason: :other_kyc, step_kyc_id:) unless step_kyc_id == @investor_kyc.id

    # X5 — a submitted or verified KYC is read-only from the link, as on the link's edit page
    # (the condition InvestorKycPolicy#signed_id_investor? checks for a link visitor)
    if @investor_kyc.submission_completed? || @investor_kyc.submission_verified?
      return redirect_to investor_kyc_url(@investor_kyc, signed_id: params[:signed_id]),
                         alert: "This KYC has already been submitted and cannot be edited."
    end

    @signed_kyc_link = true
  end

  # The KYC the requested step acts on, read the way the action itself reads it
  def step_investor_kyc_id
    case "#{controller_name}##{action_name}"
    when "investor_kycs#compare_kyc_datas"
      # X7 — the lookup form must name the link's KYC: from the link a new KYC is never created
      scope = LOOKUP_FORM_SCOPES.find { |s| params[s].respond_to?(:dig) }
      id = scope && params.dig(scope, :id)
      id.presence&.to_i
    when "kyc_datas#compare_ckyc_kra"
      params[:investor_kyc_id].presence&.to_i
    when /\Akyc_datas#/
      KycData.where(id: params[:id]).pick(:investor_kyc_id)
    else
      # The member steps on the KYC: /investor_kycs/shared/... names the link's KYC
      params[:id] == "shared" ? @investor_kyc.id : params[:id].to_i
    end
  end

  def render_invalid_signed_link(reason: :invalid, step_kyc_id: nil)
    detail = reason == :other_kyc ? ", link kyc #{@investor_kyc&.id}, step kyc #{step_kyc_id.inspect}" : ""
    # A genuine link whose reader's access is switched off says so, instead of "expired": the same link
    # works again once the fund approves their access (SG1-X1)
    access_off = reason == :invalid && InvestorKyc.shared_link_access_off?(params[:signed_id])
    reason = :access_off if access_off
    Rails.logger.info("Rejected signed KYC link: #{reason}#{detail}, action #{controller_name}##{action_name}")
    # formats: a lookup step can be a Turbo Stream request, and this page is HTML only
    render "investor_kycs/link_refused", formats: [:html], layout: false, status: :gone, locals: { access_off: }
  end

  # H31: a bearer-token caller of a link action gets authenticated here (the skip line drops
  # authenticate_user! for these actions); website sessions and signed links are untouched
  def authenticate_api_caller
    authenticate_user!
  end
end
