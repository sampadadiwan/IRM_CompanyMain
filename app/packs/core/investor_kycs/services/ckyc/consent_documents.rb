# CKYC 2.0 consent form documents (design ⑥, D8). When a CKYC record has no mobile or email, the
# investor consents to the download by signing a form, laid out like CERSAI's template "Consent to
# Access and Download My CKYC Record". CapHive generates it, attaches it to the KYC and sends it
# through the fund's usual e-sign provider; the signed copy triggers CkycConsentDownloadJob.
#
# A fund may instead upload a wet-signed form with owner tag UPLOADED_TAG and use that (E22).
module Ckyc
  class ConsentDocuments
    # The form CapHive generates and sends for e-signing
    GENERATED_TAG = "CKYC Consent Form".freeze
    # A signed form the fund uploads itself
    UPLOADED_TAG = "CKYC Download Consent".freeze

    def self.signer_email(investor_kyc)
      investor_kyc.investor_signatories&.first.presence || investor_kyc.investor&.primary_email.presence
    end

    def self.create_and_send!(investor_kyc, identity, reference_id, user, email)
      path = Rails.root.join("tmp", "ckyc-consent-#{investor_kyc.id}-#{SecureRandom.hex(4)}.pdf").to_s
      write_pdf(path, investor_kyc, identity, reference_id)
      document = Document.new(entity_id: investor_kyc.entity_id, owner: investor_kyc, user:, name: "CKYC consent form - #{investor_kyc.full_name}",
                              owner_tag: GENERATED_TAG, signature_enabled: true, send_email: false, download: true, printing: true,
                              orignal: true)
      document.file = File.open(path, "rb")
      document.e_signatures.build(entity_id: investor_kyc.entity_id, email:, label: "Investor", position: 1)
      document.save!
      document.send_for_esign(user_id: user&.id)
      document
    ensure
      FileUtils.rm_f(path) if path
    end

    # Called by WithESignatures#signature_completed with the original (unsigned) document and its new
    # signed copy: a signed CKYC consent form downloads the record.
    def self.signed(document, signed_copy)
      return unless document.owner_tag == GENERATED_TAG && document.owner.is_a?(InvestorKyc) && signed_copy.persisted?

      CkycConsentDownloadJob.perform_later(signed_copy.id, document.user_id)
    end

    # The newest consent form the fund uploaded for this KYC
    def self.uploaded_form(investor_kyc)
      Document.where(owner: investor_kyc, owner_tag: UPLOADED_TAG).order(id: :desc).first
    end

    def self.base64(document)
      Base64.strict_encode64(document.file.read)
    ensure
      document.file.rewind if document.file.respond_to?(:rewind)
    end

    # Dates are dd-mm-yyyy whatever the user's locale: the form follows CERSAI's template and its date of
    # birth must match the one sent to CKYC with the consent (Ckyc::Lookup#open_consent)
    def self.write_pdf(path, investor_kyc, identity, reference_id)
      entity = investor_kyc.entity
      details = [
        ["Full Name", investor_kyc.full_name],
        ["Date of Birth (DOB)", investor_kyc.birth_date&.strftime("%d-%m-%Y")],
        ["CKYC Identifier", identity.ckyc_number],
        ["KYC Reference Number", reference_id],
        ["PAN", identity.pan]
      ]
      HexaPDF::Composer.create(path, margin: 56) do |pdf|
        pdf.text("CONSENT FORM", font: "Helvetica", font_size: 14, text_align: :center, margin: [0, 0, 18, 0])
        pdf.text("To:\n#{entity.name}\n#{entity.entity_setting&.fi_code}", font: "Helvetica", font_size: 11, margin: [0, 0, 14, 0])
        pdf.text("Subject: Consent to Access and Download My CKYC Record", font: ["Helvetica", { variant: :bold }], font_size: 11, margin: [0, 0, 10, 0])
        pdf.text("I, the undersigned, hereby give my consent to #{entity.name} to access and download my CKYC record from the " \
                 "Central KYC Records Registry (CKYCR) maintained by CERSAI, for the purpose of completing the KYC process as " \
                 "mandated under applicable laws and regulations.", font: "Helvetica", font_size: 11, margin: [0, 0, 10, 0])
        pdf.text("The details required for fetching my CKYC record are as under:", font: "Helvetica", font_size: 11, margin: [0, 0, 6, 0])
        details.each do |label, value|
          pdf.text("-  #{label}: #{value}", font: "Helvetica", font_size: 11, margin: [0, 0, 4, 16])
        end
        pdf.text("I hereby declare that the information provided above is true and correct to the best of my knowledge. I authorize " \
                 "the Reporting Entity to use the CKYC record for establishing my identity and for compliance purposes.",
                 font: "Helvetica", font_size: 11, margin: [10, 0, 10, 0])
        pdf.text("I understand that this consent is being given voluntarily and is valid only for the purpose mentioned above.",
                 font: "Helvetica", font_size: 11, margin: [0, 0, 24, 0])
        pdf.text("Signature of KYC Holder:\n\n\nName of KYC Holder: #{investor_kyc.full_name}\nDate: #{Time.zone.today.strftime('%d-%m-%Y')}",
                 font: ["Helvetica", { variant: :bold }], font_size: 11)
      end
    end
    private_class_method :write_pdf
  end
end
