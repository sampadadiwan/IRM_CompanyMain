# Service class to handle fetching and verifying CKYC/KRA data for Investor KYCs
class CkycKraService
  # Finds this KYC's CKYC row for its PAN. With create: true the row is created if missing, and the
  # phone is brought up to date, so a retry with a corrected mobile reuses the same row.
  # Check the returned row with #fetchable? before making a paid call: a row that failed validation
  # is returned unsaved with its errors.
  def fetch_ckyc_data(investor_kyc, phone: nil, create: false)
    find_or_prepare(investor_kyc, :ckyc, phone:, create:)
  end

  # Same for KRA, which needs the KYC's date of birth: the row is looked up by PAN only (one KRA row per
  # PAN per KYC) and its date of birth is updated, rather than looking up by PAN + DOB and then failing
  # the uniqueness check when the DOB was corrected.
  def fetch_kra_data(investor_kyc, phone: nil, create: false)
    return if investor_kyc.birth_date.blank?

    find_or_prepare(investor_kyc, :kra, phone:, create:)
  end

  REGISTRY_DOWN_MESSAGE = "The %s registry isn't responding right now. Please try again in a few minutes, or continue without it.".freeze

  # Step 1: Searches CKYC by PAN. If found, saves the CKYC number and sends the OTP.
  # Returns [success, message, request_id]; the message is written for the person on the screen.
  def search_ckyc_data_and_send_otp(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC") || ckyc_data.otp_block_reason
    return [false, blocked, nil] if blocked

    response = KycVerify.new.search_ckyc(ckyc_data)

    unless response["success"]
      log_ckyc_failure(ckyc_data, response, "Not Found")
      return [false, ckyc_failure_message(:search, ckyc_data, response), nil]
    end

    results = Array(response["search_results"]).select { |result| result.is_a?(Hash) && result["ckyc_number"].present? }
    if results.size > 1
      # E8: several CKYC records for one PAN - the user picks one (choose_ckyc_record) before any OTP is sent
      ckyc_data.update(status: KycData::MULTIPLE_FOUND, external_identifier: nil)
      return [false, "CKYC has #{results.size} records for PAN #{ckyc_data.PAN}. Choose the investor's record to send the OTP.", nil]
    end

    ckyc_data.update(external_identifier: results.last&.dig("ckyc_number"))
    send_ckyc_otp(ckyc_data)
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "search", e), nil]
  end

  # Step 2: Sends an OTP to the mobile registered against the CKYC number
  def send_ckyc_otp(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC") || ckyc_data.otp_block_reason
    return [false, blocked, nil] if blocked

    response = KycVerify.new.send_otp(ckyc_data)

    unless response["success"]
      log_ckyc_failure(ckyc_data, response, "Send OTP Failed")
      return [false, ckyc_failure_message(:send_otp, ckyc_data, response), nil]
    end

    ckyc_data.record_otp_sent!
    # The OTP step reads the request id back from the log (it no longer travels in the page address), so make
    # sure it is there even if the call log didn't capture this response
    if response["request_id"].present? && ckyc_data.pending_otp_request_id != response["request_id"]
      ckyc_data.log_registry_event({ "step" => "send_otp", "request_id" => response["request_id"] })
      ckyc_data.persist_call_log!
    end
    [true, response["message"], response["request_id"]]
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "send_otp", e), nil]
  end

  # Step 3: Downloads the CKYC record with the OTP the investor received
  def get_ckyc_data(otp, ckyc_data, request_id)
    response = KycVerify.new.download_ckyc_response(otp, ckyc_data, request_id)

    unless response["success"]
      log_ckyc_failure(ckyc_data, response, "Failed")
      return [false, ckyc_failure_message(:download, ckyc_data, response)]
    end

    ckyc_data.update(status: "Success", response: response)
    # The OTP is used up, so the next fetch starts a fresh OTP allowance
    ckyc_data.clear_otp_state!
    [true, "CKYC Data found for PAN: #{ckyc_data.PAN}"]
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "download", e)]
  end

  # Fetches KRA data by PAN + date of birth
  def get_kra_data(kra_data)
    blocked = not_fetchable_reason(kra_data, "KRA")
    return [false, blocked] if blocked

    response = KycVerify.new.get_kra_pan_response(kra_data)

    if KycData.kra_verified?(response)
      kra_data.update(status: "Success", response: response)
      [true, "KRA Data found for PAN: #{kra_data.PAN}"]
    else
      log_kra_failure(kra_data, response)
      [false, kra_failure_message(kra_data, response)]
    end
  rescue StandardError => e
    [false, unexpected_failure(kra_data, "KRA", "get_pan_details", e)]
  end

  # E8: the user picked one of the records CKYC's search returned; only a number from that search is accepted
  def choose_ckyc_record_and_send_otp(ckyc_data, ckyc_number)
    chosen = ckyc_data.ckyc_search_candidates.find { |candidate| candidate["ckyc_number"].to_s == ckyc_number.to_s }
    return [false, "Please choose one of the CKYC records found for this PAN.", nil] unless chosen

    ckyc_data.update(external_identifier: chosen["ckyc_number"], status: nil)
    send_ckyc_otp(ckyc_data)
  end

  # Whether a paid CKYC/KRA call may be made for this row: it must be saved, with no unsaved changes
  def fetchable?(kyc_data)
    kyc_data.present? && kyc_data.persisted? && !kyc_data.changed? && kyc_data.errors.empty?
  end

  private

  def find_or_prepare(investor_kyc, source, phone:, create:)
    pan = KycData.normalize_value_for(:PAN, investor_kyc.PAN)
    kyc_data = investor_kyc.kyc_datas.where(source:, PAN: pan).last
    return kyc_data unless create

    kyc_data ||= investor_kyc.kyc_datas.new(entity: investor_kyc.entity, source:, PAN: pan)
    kyc_data.birth_date = investor_kyc.birth_date if investor_kyc.birth_date.present?
    kyc_data.phone = phone if phone.present?
    kyc_data.save if kyc_data.new_record? || kyc_data.changed?
    kyc_data
  end

  def not_fetchable_reason(kyc_data, label)
    return if fetchable?(kyc_data)

    errors = kyc_data&.errors&.full_messages.presence&.to_sentence
    ["The #{label} check could not be started.", errors || "Please check the PAN, date of birth and mobile number."].join(" ")
  end

  def registry_detail(detail)
    detail.present? ? "(Registry said: #{detail})" : ""
  end

  # Network trouble gets the "try again later" message; anything else is a bug on our side, so it is
  # logged with its backtrace and the user gets a short, honest message instead of the exception text.
  def unexpected_failure(kyc_data, label, step, error)
    # Keep the call log: what was sent and returned before the error, plus the error itself
    if kyc_data.respond_to?(:log_registry_event) && kyc_data.persisted?
      kyc_data.log_registry_event({ "step" => step, "error" => error.message.to_s.truncate(500), "error_class" => error.class.name })
      kyc_data.persist_call_log!
    end

    if error.is_a?(KycVerify::RegistryUnavailable)
      Rails.logger.warn("#{label} #{step} unavailable for KycData #{kyc_data&.id}: #{error.message}")
      kyc_data&.update(status: "Unavailable") if kyc_data&.persisted?
      format(REGISTRY_DOWN_MESSAGE, label)
    else
      Rails.logger.error("#{label} #{step} failed for KycData #{kyc_data&.id}: #{error.class}: #{error.message}\n#{error.backtrace&.first(5)&.join("\n")}")
      "Something went wrong while contacting #{label}. Please try again; if it keeps happening, contact support."
    end
  end

  # Digio's failure text varies by step and registry, so it is matched loosely; the exact text is kept
  # in brackets and in response_data. Wording to verify against real responses.
  def ckyc_failure_message(step, ckyc_data, response)
    text = [response["error_message"], response["error"], response["message"]].compact_blank.first.to_s
    detail = registry_detail(text)

    message =
      case step
      when :search
        "No CKYC record was found for PAN #{ckyc_data.PAN}. Continue with KRA data if you have it, or fill the KYC by hand."
      when :send_otp
        if text.match?(/mobile|auth.?factor|not.?match|mismatch/i)
          "#{ckyc_data.masked_phone} isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave their bank or registry, then change it and try again."
        else
          "The OTP could not be sent to #{ckyc_data.masked_phone}. The mobile must be the one registered with CKYC."
        end
      when :download
        if text.match?(/expir/i)
          "This OTP has expired. Use Resend OTP to get a new one."
        elsif text.match?(/otp|invalid|incorrect|wrong|mismatch/i)
          "That OTP is not correct. Please check it with the investor and try again."
        else
          "The CKYC record could not be downloaded. Please try again, or use Resend OTP."
        end
      end
    [message, detail].compact_blank.join(" ")
  end

  def kra_failure_message(kra_data, response)
    info = response["kyc_information"] || {}
    text = [response["error"], response["message"], info["status_description"]].compact_blank.first.to_s
    detail = registry_detail(text)

    message =
      if info["status"].present? || info["status_code"].present?
        # KRA has a record, but it isn't in a usable state (e.g. On Hold, Rejected, Under Process)
        status = [info["status"], ("code #{info['status_code']}" if info["status_code"].present?)].compact_blank.join(", ")
        "KRA has a record for PAN #{kra_data.PAN}, but its status is #{status}. The investor needs to resolve this with their KRA; meanwhile you can use CKYC or fill the KYC by hand."
      elsif text.match?(/dob|date.?of.?birth|birth/i)
        "KRA found PAN #{kra_data.PAN}, but the date of birth doesn't match. Check the date of birth on the KYC and re-fetch."
      else
        "No KRA record was found for PAN #{kra_data.PAN} with this date of birth. Check both, or continue with CKYC or by hand."
      end
    [message, detail].compact_blank.join(" ")
  end

  # Logs CKYC failure and updates status in the DB
  def log_ckyc_failure(ckyc_data, response, status)
    msg = response["error_message"] || "Unknown error"
    Rails.logger.error("CKYC Error: #{msg}")
    Rails.logger.debug { "CKYC Response: #{response}" }
    ckyc_data.update(status: status)
  end

  # Logs KRA failure and updates status in the DB
  def log_kra_failure(kra_data, response)
    msg = response["error"] || "Unknown error"
    Rails.logger.error("KRA Error: #{msg}")
    Rails.logger.debug { "KRA Response: #{response}" }
    kra_data.update(status: "Failed")
  end
end
