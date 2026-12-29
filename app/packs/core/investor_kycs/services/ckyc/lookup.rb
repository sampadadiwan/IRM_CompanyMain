# CKYC 2.0 lookup of one KYC's PAN through the fund's hosted Digio service (design ⑤):
#
#   search (reused for 15 days per identity) -> one record? -> initiate -> consent on file? -> download
#                                            -> several?    -> the user chooses one, then initiate
#                                                              -> OTP sent  -> download with the OTP
#
# Every call goes through the entity's CkycConnection client; its redacted call log is appended to the
# KycData row. Consent, the CKYC number and OTP limits are kept on the CkycIdentity, so they are shared
# by every KYC of the entity with this PAN (H8).
#
# Each step returns a Result:
#   outcome :otp_sent   - an OTP went to the record's contacts; request_id identifies it
#           :downloaded - the record was downloaded (consent on file, or the OTP was right)
#           :choose     - several records for the PAN; the user picks one (choose)
#           :consent_needed - no OTP possible (no mobile/email on the record): consent form or face check
#           :consent_sent   - a consent form went to the investor for e-signing
#           :failed     - message says why, in words for the person on the screen
#
# Consent fallbacks (design ⑥): initiate again with consent_type PHYSICAL (a signed consent form,
# sent as base64_file) or FACEAUTH (a live photo, b64_photo), both with the investor's DOB as the
# auth factor.
#
# openspec/changes/archive/2026-12-24-ckyc-2-0-digio/specs/kyc/ckyc-lookup/spec.md
module Ckyc
  class Lookup
    Result = Data.define(:outcome, :message, :request_id) do
      def success? = %i[otp_sent downloaded consent_sent].include?(outcome)
      def consent_needed? = outcome == :consent_needed
      def otp_sent? = outcome == :otp_sent
      def downloaded? = outcome == :downloaded
      def choose? = outcome == :choose
    end

    # Registry text that says the kept search reference itself is no good (A55)
    REFERENCE_REFUSED = /reference|ckyc[ _]?id|invalid id|expired|not found|no record/i
    REGISTRY_DOWN_MESSAGE = format(CkycKraService::REGISTRY_DOWN_MESSAGE, "CKYC").freeze
    NO_CONTACTS_MESSAGE = "CKYC has no mobile number or email for this investor, so no OTP can be sent. The investor's " \
                          "consent is needed another way: a consent form they e-sign, or a live photo they take themselves.".freeze
    FACE_MISMATCH_MESSAGE = "The photo didn't match the registry's record. Try again with a clear, well-lit photo of the " \
                            "investor's face, or ask the fund to send a consent form.".freeze
    # CERSAI's limit for the live photo (X14)
    MAX_PHOTO_BYTES = 500.kilobytes

    attr_reader :kyc_data

    def initialize(kyc_data)
      @kyc_data = kyc_data
    end

    # Search by PAN (or reuse a recent search), then open the download for the one record found
    def start
      guard do
        reference_id = identity.fresh_reference_id
        if reference_id.nil?
          response = call { |client| client.search(customer_ref: identity.customer_ref, customer_type: identity.customer_type, pan: identity.pan) }
          results = Array(response["search_results"]).select { |r| r.is_a?(Hash) && r["ckyc_reference_id"].present? }
          return search_refused(response) if response["success"] == false && !Ckyc::ConnectionTest.not_found_answer?(response)
          return not_found(response) if response["success"] == false || results.empty?

          if results.size > 1
            kyc_data.update!(status: KycData::MULTIPLE_FOUND, external_identifier: nil)
            return result(:choose, "CKYC has #{results.size} records for PAN #{identity.pan}. Choose the investor's record to continue.")
          end
          reference_id = results.first["ckyc_reference_id"]
          identity.record_search!(reference_id)
        end
        kyc_data.update!(external_identifier: reference_id)
        open_download(reference_id, found_message(reference_id))
      end
    end

    # The user picked one of the records the last search returned (only those are accepted)
    def choose(reference_id)
      guard do
        chosen = kyc_data.ckyc_search_candidates.find { |c| c["ckyc_reference_id"].to_s == reference_id.to_s }
        return result(:failed, "Please choose one of the CKYC records found for this PAN.") if chosen.nil? || reference_id.blank?

        identity.record_search!(reference_id)
        kyc_data.update!(external_identifier: reference_id, status: nil)
        open_download(reference_id, found_message(reference_id))
      end
    end

    # Resend: opens a new download for the same record, which sends a new OTP
    def resend
      guard do
        reference_id = kyc_data.external_identifier.presence || identity.fresh_reference_id
        return start if reference_id.blank?

        open_download(reference_id, nil)
      end
    end

    # ── Consent fallbacks (phase 4) ──

    # H14: generates the consent form, opens a PHYSICAL download and sends the form for e-signing.
    # The signed copy comes back through CkycConsentDownloadJob (H15).
    def send_consent_form(user)
      guard do
        investor_kyc = kyc_data.investor_kyc
        email = Ckyc::ConsentDocuments.signer_email(investor_kyc)
        return result(:failed, "Add the investor's e-sign email to the KYC first, so the consent form can be sent.") if email.blank?

        opened = open_consent("PHYSICAL")
        return opened if opened.is_a?(Result)

        document = Ckyc::ConsentDocuments.create_and_send!(investor_kyc, identity, kyc_data.external_identifier, user, email)
        kyc_data.log_registry_event({ "step" => "consent_form_sent", "document_id" => document.id })
        kyc_data.update!(status: "Consent Form Sent")
        result(:consent_sent, "A CKYC consent form was sent to #{email} for e-signing. The record is downloaded once it is signed.")
      end
    end

    # H15 / E22: download with a signed consent form (base64). A journey that has expired since the
    # form was sent is opened again first (E23).
    def download_with_form(base64_file)
      guard do
        request_id = pending_consent_request_id("PHYSICAL")
        if request_id.nil?
          opened = open_consent("PHYSICAL")
          return opened if opened.is_a?(Result)

          request_id = opened
        end
        response = call { |c| c.download(customer_ref: identity.customer_ref, request_id:, base64_file:) }
        if !record?(response) && expired_journey?(response)
          opened = open_consent("PHYSICAL")
          return opened if opened.is_a?(Result)

          response = call { |c| c.download(customer_ref: identity.customer_ref, request_id: opened, base64_file:) }
        end
        return downloaded(response, "CKYC record downloaded for #{kyc_data.investor_kyc.full_name.presence || identity.pan}") if record?(response)

        kyc_data.update!(status: "Failed")
        result(:failed, registry_message("CKYC did not accept the consent form.", response))
      end
    end

    # H13: the investor's live photo (base64 JPEG, no data-URI prefix) as consent
    def face_check(b64_photo)
      return result(:failed, "Photo is too large. Please take it again; it must be under 500 KB.") if b64_photo.to_s.bytesize * 3 / 4 > MAX_PHOTO_BYTES
      return result(:failed, "No photo was received. Please take the photo again.") if b64_photo.blank?

      guard do
        opened = open_consent("FACEAUTH")
        return opened if opened.is_a?(Result)

        response = call { |c| c.download(customer_ref: identity.customer_ref, request_id: opened, b64_photo:) }
        return downloaded(response, "CKYC Data found for PAN: #{identity.pan}") if record?(response)

        kyc_data.update!(status: "Face Check Failed")
        result(:failed, registry_text(response).match?(/face|photo|match/i) ? FACE_MISMATCH_MESSAGE : registry_message(FACE_MISMATCH_MESSAGE, response))
      end
    end

    # Download with the OTP the investor received; channel MOBILE or EMAIL (where it was received)
    def download_with_otp(otp, request_id:, channel: "MOBILE")
      guard do
        response = call do |client|
          client.download(customer_ref: identity.customer_ref, request_id:, otp: otp.to_s.strip, otp_channel: channel.to_s.upcase)
        end
        return downloaded(response, "CKYC Data found for PAN: #{identity.pan}") if record?(response)

        kyc_data.update!(status: "OTP Failed")
        result(:failed, download_failure_message(response), request_id)
      end
    end

    private

    # The identity for this row's PAN; the KYC is linked to it when the PANs match
    def identity
      @identity ||= kyc_data.ckyc_identity || create_identity
    end

    def create_identity
      investor_kyc = kyc_data.investor_kyc
      customer_type = investor_kyc&.non_individual? ? "legal_entity" : "individual"
      created = CkycIdentity.for_pan(kyc_data.entity_id, kyc_data.PAN, customer_type)
      raise ArgumentError, "a CKYC lookup needs a PAN" if created.nil?

      investor_kyc.update_column(:ckyc_identity_id, created.id) if investor_kyc&.persisted? && investor_kyc.ckyc_identity_id.nil? &&
                                                                   KycData.normalize_value_for(:PAN, investor_kyc.PAN) == created.pan
      created
    end

    def connection
      @connection ||= kyc_data.entity.ckyc_connection
    end

    def client
      raise Ckyc::NotUsable, Ckyc::NotUsable::MESSAGE if connection.nil?

      @client ||= connection.client
    end

    # Opens the download journey. Consent on file -> the record comes back at once; otherwise the OTP
    # goes to the record's mobile and email (counts towards the identity's OTP limit).
    def open_download(reference_id, found)
      unless identity.consent_on_file?
        blocked = identity.otp_block_reason
        return result(:failed, blocked) if blocked
      end

      response = call do |c|
        c.initiate(customer_ref: identity.customer_ref, ckyc_id: reference_id, customer_type: identity.customer_type)
      end
      unless response["success"] && response["request_id"].present?
        # A refused reference (expired, or replaced at the registry) must not be reused: search afresh next
        # time. Other refusals (limits, throttling) keep it, so the person isn't searched and chosen again.
        if reference_refused?(response)
          identity.forget_search!
          kyc_data.update!(external_identifier: nil)
        end
        return result(:failed, registry_message("The CKYC record could not be opened. Please try again.", response))
      end

      mode = response["mode"].to_s.upcase
      if mode == "OTP"
        otp_sent(response, found)
      elsif response["consent_check"] == true || (mode.blank? && !response.key?("consent_check"))
        download_on_file(response["request_id"])
      else
        # No mobile/email: mode "" with consent_check false (Digio guide §5.8, "when OTP not available")
        kyc_data.update!(status: KycData::CONSENT_NEEDED)
        # The consent page explains the missing contacts; the banner only says which record was found
        result(:consent_needed, found || NO_CONTACTS_MESSAGE)
      end
    end

    # Opens a PHYSICAL or FACEAUTH download with the investor's date of birth as the auth factor.
    # Returns the request id, or a failed Result.
    def open_consent(consent_type)
      reference_id = kyc_data.external_identifier.presence || identity.fresh_reference_id
      return result(:failed, "Look up the investor's CKYC record first.") if reference_id.blank?

      dob = kyc_data.investor_kyc&.birth_date
      return result(:failed, "Add the investor's date of birth to the KYC first; CKYC checks it with the consent.") if dob.blank?

      auth_values = [{ auth_factor_type: "DOB", auth_factor_value: dob.to_date.strftime("%d-%m-%Y") }]
      response = call do |c|
        c.initiate(customer_ref: identity.customer_ref, ckyc_id: reference_id, customer_type: identity.customer_type, consent_type:, auth_values:)
      end
      unless response["success"] && response["request_id"].present?
        return result(:failed, registry_message("CKYC did not accept the investor's details for a #{consent_type == 'FACEAUTH' ? 'face check' : 'consent form'}.", response))
      end

      kyc_data.log_registry_event({ "step" => "consent_initiate", "consent_type" => consent_type, "request_id" => response["request_id"] })
      kyc_data.persist_call_log!
      response["request_id"]
    end

    # The request id of the last PHYSICAL/FACEAUTH journey opened for this row
    def pending_consent_request_id(consent_type)
      (kyc_data.response_data || {}).sort_by { |at, _| at.to_s }.reverse_each do |_, logged|
        return logged["request_id"] if logged.is_a?(Hash) && logged["step"] == "consent_initiate" && logged["consent_type"] == consent_type
      end
      nil
    end

    def expired_journey?(response)
      registry_text(response).match?(/expir|invalid request|request.*not found|no.*journey/i)
    end

    def download_on_file(request_id)
      response = call { |c| c.download(customer_ref: identity.customer_ref, request_id:) }
      return downloaded(response, "Consent already on file: CKYC Data found for PAN: #{identity.pan}") if record?(response)

      kyc_data.update!(status: "Failed")
      result(:failed, registry_message("The CKYC record could not be downloaded. Please try again.", response))
    end

    def otp_sent(response, found)
      identity.record_otp_sent!
      kyc_data.log_registry_event({ "step" => "initiate", "request_id" => response["request_id"],
                                    "mobile" => response["mobile"].presence, "email" => response["email"].presence })
      kyc_data.update!(status: "OTP Sent", otp_sent_at: Time.current)
      contacts = kyc_data.pending_otp_contacts.compact.map { |kind, value| "#{kind == :mobile ? 'mobile' : 'email'} #{value}" }
      sent = "An OTP was sent to the investor's registered #{contacts.presence&.to_sentence || 'contacts'}."
      # The OTP screen lists the masked contacts; the banner only says which record was found
      result(:otp_sent, found || sent, response["request_id"])
    end

    def downloaded(response, message)
      kyc_data.update!(status: "Success", response:, api_version: 2, otp_sent_at: nil, otp_resend_count: 0)
      record = Ckyc::Record.new(response, 2)
      identity.record_download!(ckyc_number: record.ckyc_number)
      result(:downloaded, message)
    end

    def reference_refused?(response)
      [response["error_message"], response["message"], response["error"]].compact.join(" ").match?(REFERENCE_REFUSED)
    end

    def record?(response)
      response.is_a?(Hash) && response["success"] != false && response["personal_details"].is_a?(Hash)
    end

    # The registry refused the search itself (its login, a limit): not an answer about the PAN, so the KYC's
    # CKYC data is left as it was (X42)
    def search_refused(response)
      text = registry_text(response).presence || "no reason given"
      result(:failed, "CKYC could not search for PAN #{identity.pan} right now (registry said: #{text.truncate(200)}). " \
                      "Please try again later; if it keeps happening, tell CapHive support.")
    end

    def not_found(response)
      kyc_data.update!(status: "Not Found", external_identifier: nil)
      result(:failed, "No CKYC record was found for PAN #{identity.pan}. Continue with KRA data if you have it, or fill the KYC by hand.#{detail(response)}")
    end

    # "Found in the CKYC registry: Sourav Kumar · KYC date 21/09/2026"
    def found_message(reference_id)
      candidate = kyc_data.ckyc_search_candidates.find { |c| c["ckyc_reference_id"] == reference_id }
      return if candidate.nil?

      date = I18n.l(Date.strptime(candidate["kyc_date"].to_s, "%d-%m-%Y")) rescue nil # rubocop:disable Style/RescueModifier
      "#{["Found in the CKYC registry: #{candidate['name'].to_s.squish.titleize}", ("KYC date #{date}" if date)].compact.join(' · ')}."
    end

    def download_failure_message(response)
      text = registry_text(response)
      message = if text.match?(/expir/i) then "This OTP has expired. Use Resend OTP to get a new one."
                elsif text.match?(/otp|invalid|incorrect|wrong|mismatch/i) then "That OTP is not correct. Please check it with the investor and try again."
                else "The CKYC record could not be downloaded. Please try again, or use Resend OTP."
                end
      "#{message}#{detail(response)}"
    end

    def registry_message(message, response)
      "#{message}#{detail(response)}"
    end

    def registry_text(response)
      [response["error_message"], response["message"], response["error"]].compact_blank.first.to_s
    end

    def detail(response)
      text = registry_text(response)
      text.present? ? " (Registry said: #{text.truncate(200)})" : ""
    end

    def result(outcome, message, request_id = nil)
      Result.new(outcome:, message:, request_id:)
    end

    # One registry call; its redacted log goes onto the KycData row even when it fails
    def call
      yield client
    ensure
      flush_log
    end

    def flush_log
      return if @client.nil? || @client.calls.empty?

      @client.calls.each { |entry| kyc_data.log_registry_event(entry.merge("step" => entry["call"], "api_version" => 2)) }
      @client.calls.clear
      kyc_data.persist_call_log!
    end

    def guard
      yield
    rescue Ckyc::NotUsable
      result(:failed, Ckyc::NotUsable::MESSAGE)
    rescue Ckyc::Client::Refused => e
      login_refused(e)
      result(:failed, Ckyc::NotUsable::MESSAGE)
    rescue Ckyc::Client::Unavailable => e
      Rails.logger.warn("CKYC unavailable for KycData #{kyc_data.id}: #{e.message}")
      kyc_data.update_columns(status: "Unavailable", updated_at: Time.current)
      kyc_data.sync_investor_kyc_registry_fields # X1: update_columns skips the callback that keeps the KYC's CKYC Status
      result(:failed, REGISTRY_DOWN_MESSAGE)
    rescue StandardError => e
      # A bug on our side: logged with its backtrace (and onto the call log), short honest message on screen
      Rails.logger.error("CKYC lookup failed for KycData #{kyc_data.id}: #{e.class}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
      kyc_data.log_registry_event({ "step" => "error", "error" => e.message.to_s.truncate(500), "error_class" => e.class.name })
      kyc_data.persist_call_log!
      result(:failed, "Something went wrong while contacting CKYC. Please try again; if it keeps happening, contact support.")
    end

    # X11: the service refused our API login - the connection stops being usable and ops are told
    def login_refused(error)
      Rails.logger.error("CKYC login refused for entity #{kyc_data.entity_id}: #{error.message}")
      connection&.record_test!(ok: false, message: Ckyc::ConnectionTest::MESSAGES[:refused])
      CkycOpsMailer.with(ckyc_connection_id: connection.id).login_refused.deliver_later if connection
      kyc_data.update_columns(status: "Failed", updated_at: Time.current)
      kyc_data.sync_investor_kyc_registry_fields # X1
    end
  end
end
