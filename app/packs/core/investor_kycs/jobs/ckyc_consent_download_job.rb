# H15 / E23: the investor e-signed the CKYC consent form, so the record is downloaded with the signed
# copy (design ⑥). Ckyc::Lookup#download_with_form re-opens the journey if it expired meanwhile. The
# user who sent the form is told how it went.
class CkycConsentDownloadJob < ApplicationJob
  queue_as :default

  def perform(signed_document_id, notify_user_id = nil)
    return unless Ckyc.v2? # CKYC 2.0 only (CKYC_VERSION=2); a cron entry left from before still does nothing

    signed = Document.find(signed_document_id)
    investor_kyc = signed.owner
    return unless investor_kyc.is_a?(InvestorKyc)

    kyc_data = CkycKraService.new.fetch_ckyc_data(investor_kyc)
    return send_notification("No CKYC lookup is open for #{investor_kyc.full_name}.", notify_user_id, "warning") if kyc_data.nil?

    result = Ckyc::Lookup.new(kyc_data).download_with_form(Ckyc::ConsentDocuments.base64(signed))
    if result.downloaded?
      send_notification("CKYC record downloaded for #{investor_kyc.full_name}", notify_user_id, "success")
    else
      send_notification("The CKYC record for #{investor_kyc.full_name} could not be downloaded with the signed consent form. #{result.message}",
                        notify_user_id, "danger")
    end
  end
end
