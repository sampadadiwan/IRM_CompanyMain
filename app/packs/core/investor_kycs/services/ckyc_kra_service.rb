# Service class to handle fetching and verifying CKYC/KRA data for Investor KYCs
class CkycKraService
  # KRA error codes from Digio's KRA error code list (documentation.digio.in/digikyc/kra/error_codes), grouped by
  # what the user should do. ERR-00000 means success and is ignored.
  KRA_DOB_ERRORS = %w[ERR-90013 WEBERR-012].freeze
  KRA_PAN_ERRORS = %w[WEBERR-027 WEBERR-999 ERR-90021 ERR-00009].freeze
  KRA_NOT_SHAREABLE_ERRORS = %w[ERR-90136 ERR-90144 WEBERR-013 ERR-90085].freeze
  # Digio's answers about our own account, not the investor: KRA isn't set up for our client id, the endpoint
  # was withdrawn, or (WEBERR-001, with HTTP 500) CVL refuses the KRA login, POS code, keys or access configured in
  # Digio's KRA Hub. Recorded as "Not Configured", which is never reused, so a lookup can run again as soon as the
  # account is fixed.
  KRA_ACCOUNT_ERRORS = %w[CREDENTIALS_NOT_CONFIGURED API_DEPRECATED WEBERR-001].freeze
  KRA_NOT_CONFIGURED = "Not Configured".freeze
  KRA_SETUP_REFUSED = "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told.".freeze
  CKYC_NOT_SET_UP = "CKYC isn't set up for this fund yet. Continue with KRA data if you have it, or fill the KYC by hand, and ask CapHive support to connect the fund's CKYC service.".freeze
  CKYC_SETUP_REFUSED = "CKYC isn't working for this fund right now because of its CKYC setup. CapHive support has been told. Continue with KRA data if you have it, or fill the KYC by hand.".freeze
  CKYC_BUSINESS_NEEDS_DOI = "Add the date of incorporation to the KYC first: CKYC checks it instead of sending an OTP for a company or other entity.".freeze

  # Finds this KYC's CKYC row for its PAN. With create: true the row is created if missing, and the
  # phone is brought up to date, so a retry with a corrected mobile reuses the same row.
  # Check the returned row with #fetchable? before making a paid call: a row that failed validation
  # is returned unsaved with its errors.
  # CKYC 1.0 sends the OTP to the mobile typed here. CKYC 2.0 needs none (the OTP goes to the record's own
  # contacts), so there the phone is ignored.
  def fetch_ckyc_data(investor_kyc, phone: nil, create: false)
    find_or_prepare(investor_kyc, :ckyc, phone: (phone unless Ckyc.v2?), create:)
  end

  # Same for KRA, which needs the KYC's date of birth: the row is looked up by PAN only (one KRA row per
  # PAN per KYC) and its date of birth is updated, rather than looking up by PAN + DOB and then failing
  # the uniqueness check when the DOB was corrected.
  def fetch_kra_data(investor_kyc, phone: nil, create: false)
    return if investor_kyc.birth_date.blank?

    find_or_prepare(investor_kyc, :kra, phone:, create:)
  end

  # An OTP the old CKYC 1.0 service sent can't be used on 2.0
  V1_PENDING_MESSAGE = "CKYC has moved to a new service since this OTP was sent. Use Fetch CKYC Data to send a new one.".freeze

  REGISTRY_DOWN_MESSAGE = "The %s registry isn't responding right now. Please try again in a few minutes, or continue without it.".freeze
  REGISTRY_ERROR_MESSAGE = "The %s registry returned an error. Please try again in a few minutes, or continue without it.".freeze

  # Each CKYC step runs CKYC 1.0 (direct to CERSAI's v1.3 API, the live one) unless the server runs CKYC 2.0 (Ckyc.v2?,
  # restore-ckyc-1-0 D2). Each returns [success, message, request_id]. success with a request_id = an OTP
  # was sent; on 2.0, success without one = the record was downloaded (consent already on file).

  # Step 1: searches by PAN, then sends the OTP (1.0: to the typed mobile; 2.0: to the record's contacts, or
  # downloads straight away when the investor's consent is on file). Several records -> MULTIPLE_FOUND.
  def search_ckyc_data_and_send_otp(ckyc_data)
    return search_ckyc_data_and_send_otp_v1(ckyc_data) unless Ckyc.v2?

    upgrade_to_ckyc_v2(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC")
    return [false, blocked, nil] if blocked

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).start)
  end

  # Resend OTP: 1.0 asks for another OTP for the chosen record; 2.0 opens a new download for it
  def send_ckyc_otp(ckyc_data)
    return send_ckyc_otp_v1(ckyc_data) unless Ckyc.v2?

    upgrade_to_ckyc_v2(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC")
    return [false, blocked, nil] if blocked

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).resend)
  end

  # Step 2: downloads the record with the OTP the investor received (2.0: on their mobile or email)
  def get_ckyc_data(otp, ckyc_data, request_id, channel: "MOBILE")
    return get_ckyc_data_v1(otp, ckyc_data, request_id) unless Ckyc.v2?
    return [false, V1_PENDING_MESSAGE] if ckyc_data.ckyc_v1?

    result = Ckyc::Lookup.new(ckyc_data).download_with_otp(otp, request_id:, channel:)
    [result.success?, result.message]
  end

  # Fetches KRA data by PAN + date of birth. Every KRA entry point comes through here, so this is where the
  # reuse rule (design ③) is applied: inside its window the stored answer is returned without a paid call.
  # force: true skips the window - callers pass it only after KycDataPolicy#force_refetch? (H7, X9).
  def get_kra_data(kra_data, force: false)
    blocked = not_fetchable_reason(kra_data, "KRA") || kra_setup_missing_reason(kra_data)
    return [false, blocked] if blocked

    # H3/E5/X3: same PAN + DOB inside the window - show the stored answer again
    return stored_kra_result(kra_data) if !force && kra_data.kra_reuse_answer?

    response = KycVerify.new.get_kra_pan_response(kra_data)
    # Logged after the call: log_registry_event never overwrites the same-second entry KycVerify just wrote
    kra_data.log_registry_event({ "step" => "force_refetch", "user_id" => Current.user&.id }) if force

    if KycData.kra_verified?(response)
      kra_data.update(status: "Success", response: response)
      [true, "KRA Data found for PAN: #{kra_data.PAN}"]
    elsif KRA_ACCOUNT_ERRORS.include?(response["code"].to_s)
      [false, kra_account_failure(kra_data, response)]
    else
      log_kra_failure(kra_data, response)
      [false, kra_failure_message(kra_data, response)]
    end
  rescue KycVerify::KraSetupRefused => e
    [false, kra_setup_refused_failure(kra_data, e)]
  rescue KycVerify::RegistryUnavailable => e
    Rails.logger.error("kra_direct.wrong_pan kyc_data_id=#{kra_data.id}") if e.reason == :wrong_pan
    # A 5xx whose reply says our account is the problem (WEBERR-001) is explained like any other account error
    return [false, kra_account_failure(kra_data, e.reply)] if KRA_ACCOUNT_ERRORS.include?(e.reply&.dig("code").to_s)

    [false, unexpected_failure(kra_data, "KRA", "download_pan", e)]
  rescue StandardError => e
    [false, unexpected_failure(kra_data, "KRA", "download_pan", e)]
  end

  # E7: the user picked one of the records CKYC's search returned; only a record from that search is accepted
  def choose_ckyc_record_and_send_otp(ckyc_data, reference_id)
    return choose_ckyc_record_and_send_otp_v1(ckyc_data, reference_id) unless Ckyc.v2?

    # 1.0's search results have no 2.0 reference ids: search again on 2.0
    return search_ckyc_data_and_send_otp(ckyc_data) if ckyc_data.ckyc_v1?

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).choose(reference_id))
  end

  # Whether a paid CKYC/KRA call may be made for this row: it must be saved, with no unsaved changes
  def fetchable?(kyc_data)
    kyc_data.present? && kyc_data.persisted? && !kyc_data.changed? && kyc_data.errors.empty?
  end

  private

  # ── CKYC 1.0 (CERSAI v1.3; answers arrive in the shape Digio's v1.3 answers had) ──

  # H2 one record -> OTP; H6 several -> MULTIPLE_FOUND, nothing sent; X7/X12 not found; E9 OTP limits first.
  # A business is downloaded with its date of incorporation instead of an OTP (no OTP limits apply).
  def search_ckyc_data_and_send_otp_v1(ckyc_data)
    return [false, CKYC_BUSINESS_NEEDS_DOI, nil] if ckyc_data&.ckyc_business? && ckyc_data.birth_date.blank?

    upgrade_to_ckyc_v1(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC") || (ckyc_data.otp_block_reason unless ckyc_data.ckyc_business?)
    return [false, blocked, nil] if blocked

    response = KycVerify.new.search_ckyc(ckyc_data)

    unless response["success"] == true
      log_ckyc_failure(ckyc_data, response, "Not Found")
      return [false, ckyc_failure_message(:search, ckyc_data, response), nil]
    end

    # The document always gives the first match in search_response, and every match in search_results when
    # there are several. CKYC numbers come masked: records are told apart by their reference id.
    results = Array(response["search_results"]).select { |result| result.is_a?(Hash) && result["ckyc_reference_id"].present? }
    if results.size > 1
      # H6: several CKYC records for one PAN - the user picks one (choose_ckyc_record) before any OTP is sent
      ckyc_data.update(status: KycData::MULTIPLE_FOUND, external_identifier: nil)
      choose = ckyc_data.ckyc_business? ? "Choose the company's record to download it." : "Choose the investor's record to send the OTP."
      return [false, "CKYC has #{results.size} records for PAN #{ckyc_data.PAN}. #{choose}", nil]
    end

    reference_id = response.dig("search_response", "ckyc_reference_id").presence || results.first&.dig("ckyc_reference_id")
    ckyc_data.update(external_identifier: reference_id)
    ckyc_data.ckyc_business? ? download_business_ckyc_v1(ckyc_data) : request_ckyc_otp_v1(ckyc_data)
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "search", e), nil]
  end

  # Resend OTP: on the pending request when there is one (D14), else a new OTP for the stored record.
  # E9 limits are checked before either paid call.
  def send_ckyc_otp_v1(ckyc_data)
    upgrade_to_ckyc_v1(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC") || (ckyc_data.otp_block_reason unless ckyc_data.ckyc_business?)
    return [false, blocked, nil] if blocked
    # A business has no OTP to resend: download its record again with the date of incorporation
    return download_business_ckyc_v1(ckyc_data) if ckyc_data.ckyc_business?

    request_id = ckyc_data.pending_otp_request_id
    request_id ? resend_ckyc_otp_v1(ckyc_data, request_id) : request_ckyc_otp_v1(ckyc_data)
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "send_otp", e), nil]
  end

  # get_otp for the record in external_identifier. X4 the mobile isn't the registered one; E26 the record has none.
  def request_ckyc_otp_v1(ckyc_data)
    blocked = ckyc_data.otp_block_reason
    return [false, blocked, nil] if blocked

    response = KycVerify.new.send_otp(ckyc_data)

    unless response["success"] == true && response["request_id"].present? && !ckyc_otp_refused?(response)
      # The refused answer's request id is in the call log: cancel it so it is never taken for a pending OTP
      cancel_ckyc_otp(ckyc_data) if response["request_id"].present?
      log_ckyc_failure(ckyc_data, response, "Send OTP Failed")
      return [false, ckyc_failure_message(:send_otp, ckyc_data, response), nil]
    end

    ckyc_data.record_otp_sent!
    # The OTP step reads the request id back from the log (it no longer travels in the page address), so make
    # sure it is there even if the call log didn't capture this response
    if ckyc_data.pending_otp_request_id != response["request_id"]
      ckyc_data.log_registry_event({ "step" => "send_otp", "request_id" => response["request_id"] })
      ckyc_data.persist_call_log!
    end
    [true, response["message"], response["request_id"]]
  end

  # H12 resent on the same request; E29 CKYC refuses more resends (the OTP is cancelled, D15); E30 Digio's own
  # 90 s rule
  def resend_ckyc_otp_v1(ckyc_data, request_id)
    response = KycVerify.new.resend_ckyc_otp(ckyc_data, request_id)
    text = registry_text(response)

    if text.match?(/re-?sent successfully/i)
      ckyc_data.record_otp_sent!
      return [true, "The OTP was sent again to #{ckyc_data.masked_phone}.", request_id]
    end

    if text.match?(/after 90\s*s/i)
      # CKYC counts its 90 s from the first OTP of the request, so it can refuse after our own wait has passed
      seconds = ckyc_data.otp_wait_seconds.positive? ? ckyc_data.otp_wait_seconds : KycData::OTP_RESEND_WAIT.to_i
      return [false, "An OTP was sent a moment ago. Please wait #{seconds} seconds before requesting another.", nil]
    end

    cancel_ckyc_otp(ckyc_data) if text.match?(/resend otp exceeded/i)
    log_ckyc_failure(ckyc_data, response, "Send OTP Failed")
    [false, ckyc_failure_message(:resend, ckyc_data, response), nil]
  end

  # H3/H11 right OTP; X5/X6/E27 wrong or expired OTP; E28 too many wrong OTPs cancel it; E10 a download resets the
  # OTP allowance. Success is the record itself (personal_details), never a missing "success": false.
  def get_ckyc_data_v1(otp, ckyc_data, request_id)
    response = KycVerify.new.download_ckyc_response(otp, ckyc_data, request_id)
    record = ckyc_record(response)

    unless record
      cancel_ckyc_otp(ckyc_data) if registry_text(response).match?(/validation was unsuccessful/i)
      log_ckyc_failure(ckyc_data, response, "Failed")
      return [false, ckyc_failure_message(:download, ckyc_data, response)]
    end

    ckyc_data.update(status: "Success", response: record)
    # The OTP is used up, so the next fetch starts a fresh OTP allowance
    ckyc_data.clear_otp_state!
    [true, "CKYC Data found for PAN: #{ckyc_data.PAN}"]
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "download", e)]
  end

  # H6 the chosen record gets the OTP; X2 only a record from the search is accepted
  def choose_ckyc_record_and_send_otp_v1(ckyc_data, reference_id)
    chosen = ckyc_data.ckyc_search_candidates.find { |candidate| candidate["ckyc_reference_id"].to_s == reference_id.to_s }
    return [false, "Please choose one of the CKYC records found for this PAN.", nil] unless chosen

    ckyc_data.update(external_identifier: chosen["ckyc_reference_id"], status: nil)
    upgrade_to_ckyc_v1(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC")
    return [false, blocked, nil] if blocked

    ckyc_data.ckyc_business? ? download_business_ckyc_v1(ckyc_data) : request_ckyc_otp_v1(ckyc_data)
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "send_otp", e), nil]
  end

  # The live v4 service wraps the record as {success:, download_response: {personal_details: ...}};
  # an older reply carries personal_details at the top. nil when neither holds a record.
  def ckyc_record(response)
    [response, response["download_response"]].find { |answer| answer.is_a?(Hash) && answer["personal_details"].is_a?(Hash) }
  end

  # A business's record for the reference in external_identifier, checked against its date of incorporation.
  # Success leaves no request id, so callers go straight to the review screen.
  def download_business_ckyc_v1(ckyc_data)
    return [false, CKYC_BUSINESS_NEEDS_DOI, nil] if ckyc_data.birth_date.blank?

    response = KycVerify.new.download_business_ckyc(ckyc_data)
    record = ckyc_record(response)

    unless record
      log_ckyc_failure(ckyc_data, response, "Failed")
      return [false, ckyc_failure_message(:business_download, ckyc_data, response), nil]
    end

    ckyc_data.update(status: "Success", response: record)
    [true, "CKYC Data found for PAN: #{ckyc_data.PAN}", nil]
  rescue StandardError => e
    [false, unexpected_failure(ckyc_data, "CKYC", "download", e), nil]
  end

  # D15: CKYC cancelled the pending OTP. It is forgotten (the next send asks for a new one), but the OTP allowance
  # is not refilled, so cancelled OTPs still count towards the limit.
  def cancel_ckyc_otp(ckyc_data)
    ckyc_data.log_registry_event({ "step" => "otp_cancelled" })
    ckyc_data.persist_call_log!
  end

  # Digio answers a mobile CKYC doesn't hold with success: true and a request id, saying in its message that the
  # download failed ("Mobile number does not match that registered in the KYC record", staging KYC 2058): no OTP
  # was sent, so this is a refusal, not an OTP sent
  def ckyc_otp_refused?(response)
    registry_text(response).match?(/download failed|does not match|mismatch|not registered in the kyc record/i)
  end

  def registry_text(response)
    [response["error_message"], response["error"], response["message"]].compact_blank.first.to_s
  end

  # Design ③'s messages. Digio's text is matched on the document's wording, case-insensitively, and kept in
  # brackets after the message (and in response_data).
  def ckyc_failure_message(step, ckyc_data, response)
    text = registry_text(response)
    message =
      case step
      when :search
        "No CKYC record was found for PAN #{ckyc_data.PAN}. Continue with KRA data if you have it, or fill the KYC by hand."
      when :send_otp
        if text.match?(/not registered in the kyc record/i)
          "This CKYC record has no mobile number, so CKYC can't send an OTP. Continue with KRA data if you have it, or fill the KYC by hand."
        elsif text.match?(/does not match|auth.?factor|mismatch/i)
          "#{ckyc_data.masked_phone} isn't the mobile registered with CKYC for this PAN. Ask the investor which number they gave their bank or registry, then change it and try again."
        else
          "The OTP could not be sent to #{ckyc_data.masked_phone}. The mobile must be the one registered with CKYC."
        end
      when :resend
        if text.match?(/resend otp exceeded/i)
          "CKYC won't resend this OTP again. Fetch CKYC data again to get a new OTP."
        else
          "The OTP could not be sent again to #{ckyc_data.masked_phone}. Please try again in a few minutes."
        end
      when :business_download
        if text.match?(/does not match|auth.?factor|mismatch/i)
          "The date of incorporation doesn't match CKYC's record for PAN #{ckyc_data.PAN}. Check it against the company's documents, correct it on the KYC and try again."
        else
          "The CKYC record for PAN #{ckyc_data.PAN} could not be downloaded. Please try again, or continue with KRA data or fill the KYC by hand."
        end
      when :download
        case text
        when /validation was unsuccessful/i
          "That OTP was entered wrongly too many times, so CKYC cancelled it. Fetch CKYC data again to get a new OTP."
        when /invalid otp/i
          left = remaining_attempts(text)
          "That OTP is not correct#{" (#{left} attempt#{'s' if left != '1'} left)" if left}. Please check it with the investor and try again."
        when /expir/i
          "This OTP has expired. Use Resend OTP to get a new one."
        else
          "The CKYC record could not be downloaded. Please try again, or use Resend OTP."
        end
      end
    [message, registry_detail(text)].compact_blank.join(" ")
  end

  # "Invalid OTP entered. Remaining attempts:2" -> "2"
  def remaining_attempts(text)
    text[/Remaining attempts\s*[:=]\s*(\d+)/i, 1]
  end

  # Logs CKYC failure and updates status in the DB
  def log_ckyc_failure(ckyc_data, response, status)
    Rails.logger.warn("CKYC failure: kyc_data_id=#{ckyc_data.id} status=#{status} response_keys=#{response.keys.sort.join(',')}")
    ckyc_data.update(status: status)
  end

  # E12: a row a CKYC 2.0 lookup prepared (V9.3.17/18) goes back to 1.0. Any 2.0 answer stays on the row: a 2.0
  # download reads the same way as a 1.0 one (X14), until a 1.0 download replaces it.
  def switch_to_ckyc_v1(kyc_data)
    return unless kyc_data.api_version.to_i == 2

    kyc_data.assign_attributes(api_version: 1, external_identifier: nil)
  end

  # A 1.0 step reached on a row 2.0 prepared (not through find_or_prepare) moves it back first
  def upgrade_to_ckyc_v1(ckyc_data)
    return unless ckyc_data&.persisted? && ckyc_data.ckyc_v2?

    switch_to_ckyc_v1(ckyc_data)
    ckyc_data.save
  end

  def find_or_prepare(investor_kyc, source, phone:, create:)
    pan = KycData.normalize_value_for(:PAN, investor_kyc.PAN)
    kyc_data = investor_kyc.kyc_datas.where(source:, PAN: pan).last
    return kyc_data unless create

    kyc_data ||= investor_kyc.kyc_datas.new(entity: investor_kyc.entity, source:, PAN: pan)
    if source == :ckyc
      Ckyc.v2? ? switch_to_ckyc_v2(kyc_data) : switch_to_ckyc_v1(kyc_data)
    end
    kyc_data.birth_date = investor_kyc.birth_date if investor_kyc.birth_date.present?
    kyc_data.phone = phone if phone.present?
    kyc_data.save if kyc_data.new_record? || kyc_data.changed?
    kyc_data
  end

  # A new lookup on a row CKYC 1.0 filled starts afresh on 2.0 (its 1.0 calls stay in the log). A 1.0
  # download is kept as it is while the fund has no usable 2.0 connection. When the row does switch, the
  # 1.0 record stays readable on the row (Ckyc::Record reads it by its shape) until a 2.0 download
  # replaces it, so a lookup that finds nothing or is abandoned loses nothing (E52, A51).
  def switch_to_ckyc_v2(kyc_data)
    return if kyc_data.api_version.to_i == 2

    downloaded = kyc_data.persisted? && kyc_data.response.present?
    return if downloaded && !kyc_data.entity&.ckyc_connection&.usable?

    kyc_data.log_registry_event({ "step" => "ckyc_1_0_record", "api_version" => 1, "status" => kyc_data.status, "response" => kyc_data.response }) if downloaded
    kept = downloaded ? {} : { status: nil, response: nil }
    kyc_data.assign_attributes(api_version: 2, external_identifier: nil, otp_resend_count: 0, otp_sent_at: nil, **kept)
  end

  # A lookup started on a row CKYC 1.0 filled moves it to 2.0 first
  def upgrade_to_ckyc_v2(ckyc_data)
    return unless ckyc_data&.persisted? && ckyc_data.ckyc_v1?

    switch_to_ckyc_v2(ckyc_data)
    ckyc_data.save
  end

  def ckyc_tuple(result)
    [result.success?, result.message, result.request_id]
  end

  def not_fetchable_reason(kyc_data, label)
    return if fetchable?(kyc_data)

    errors = kyc_data&.errors&.full_messages.presence&.to_sentence
    checks = if label == "KRA" then " and date of birth"
             elsif !Ckyc.v2? then " and mobile number"
             end
    ["The #{label} check could not be started.", errors || "Please check the PAN#{checks}."].join(" ")
  end

  def registry_detail(detail, registry = "Registry")
    detail.present? ? "(#{registry} said: #{detail})" : ""
  end

  # Network trouble gets the "try again later" message; anything else is a bug on our side, so it is
  # logged with its backtrace and the user gets a short, honest message instead of the exception text.
  def unexpected_failure(kyc_data, label, step, error)
    # Keep the call log: what was sent and returned before the error, plus the error itself
    if kyc_data.respond_to?(:log_registry_event) && kyc_data.persisted?
      kyc_data.log_registry_event({ "step" => step, "error" => error.message.to_s.truncate(500), "error_class" => error.class.name })
      kyc_data.persist_call_log!
    end

    case error
    when KycVerify::CkycNotSetUp
      Rails.logger.warn("#{label} #{step} not set up for KycData #{kyc_data&.id}: #{error.message}")
      CKYC_NOT_SET_UP
    when KycVerify::CkycSetupRefused
      ckyc_setup_refused_failure(kyc_data, step, error)
    when KycVerify::RegistryUnavailable
      digio_says = error.reply.is_a?(Hash) ? error.reply.values_at("message", "error").compact_blank.first.to_s : ""
      Rails.logger.warn("#{label} #{step} unavailable for KycData #{kyc_data&.id}: #{error.message} #{error.reply&.slice('code', 'message', 'details')&.to_json}")
      kyc_data&.update(status: "Unavailable") if kyc_data&.persisted?
      # Digio answered with its own reason: show it, instead of saying the registry isn't responding
      return [format(REGISTRY_ERROR_MESSAGE, label), registry_detail(digio_says, label)].join(" ") if digio_says.present?

      format(REGISTRY_DOWN_MESSAGE, label)
    else
      Rails.logger.error("#{label} #{step} failed for KycData #{kyc_data&.id}: #{error.class}: #{error.message}\n#{error.backtrace&.first(5)&.join("\n")}")
      "Something went wrong while contacting #{label}. Please try again; if it keeps happening, contact support."
    end
  end

  # H13, X25: nothing about the investor was checked, so their PAN and mobile aren't blamed. Ops are told once a
  # day per fund (E24); the connection stays as it is, so lookups resume as soon as it is fixed (E25).
  def ckyc_setup_refused_failure(kyc_data, step, error)
    Rails.logger.warn("CKYC #{step} setup refused (#{error.kind}) for KycData #{kyc_data.id}")
    kyc_data.update(status: "Unavailable") if kyc_data.persisted?
    connection = kyc_data.entity.ckyc_connection
    CkycOpsMailer.with(ckyc_connection_id: connection.id, step: step, kind: error.kind.to_s, registry_text: error.registry_text).setup_refused.deliver_later if connection&.claim_setup_alert!
    [CKYC_SETUP_REFUSED, registry_detail(error.registry_text)].compact_blank.join(" ")
  end

  # Precedence (LLD › Error Mapping): KRA error code -> KRA status -> HTTP 400 code -> not found.
  # X2 DOB code, X6 status, X4 request rejected; KRA's own text always follows in brackets.
  def kra_failure_message(kra_data, response)
    info = response["kyc_information"].is_a?(Hash) ? response["kyc_information"] : {}
    error_description = response.dig("error_details", "error_description").to_s
    error_description = "" if error_description.start_with?("ERR-00000")
    error_code = error_description[/\A\s*((?:WEB)?ERR-\d+)/i, 1].to_s.upcase
    text = [error_description, response["error"], response["message"], info["status_description"]].compact_blank.first.to_s
    message = kra_failure_reason(kra_data, info, error_code, response["code"].to_s, text)
    [message, registry_detail(text, "KRA")].compact_blank.join(" ")
  end

  def kra_failure_reason(kra_data, info, error_code, http_code, text)
    pan = kra_data.PAN
    dob_label = kra_data.investor_kyc&.non_individual? ? "date of incorporation" : "date of birth"

    if KRA_DOB_ERRORS.include?(error_code) || (error_code.blank? && info["status"].blank? && text.match?(/\bdob\b|date.?of.?birth|birth|incorporation/i))
      "KRA found PAN #{pan}, but the #{dob_label} doesn't match. Check it with the investor, correct it and try again."
    elsif KRA_PAN_ERRORS.include?(error_code)
      "KRA says PAN #{pan} isn't a valid PAN. Check it with the investor and correct it."
    elsif KRA_NOT_SHAREABLE_ERRORS.include?(error_code)
      "KRA couldn't share the record for PAN #{pan} (it is held by another KRA or not available to us). Continue without KRA data and fill the KYC by hand."
    elsif info["status"].present? || info["status_code"].present?
      # KRA has a record, but it isn't in a usable state (e.g. On Hold, Rejected, Under Process) - X6
      status = [info["status"], ("code #{info['status_code']}" if info["status_code"].present?)].compact_blank.join(", ")
      "KRA has a record for PAN #{pan}, but its status is #{status}. The investor needs to resolve this with their KRA; meanwhile continue without KRA data and fill the KYC by hand."
    elsif http_code.present?
      # X4: KRA refused the request itself (e.g. REQUEST_VALIDATION_FAILED) - not a "not found"
      "KRA rejected the details sent for PAN #{pan}. Check the PAN and #{dob_label} and try again."
    else
      "No KRA record was found for PAN #{pan} with this #{dob_label}. Check both, or continue without KRA data and fill the KYC by hand."
    end
  end

  # An entity that had KRA on before the provider setting existed has none: no call is made until it is set
  def kra_setup_missing_reason(kra_data)
    # E6: CVL needs no provider
    return if kra_data.entity&.kra_connection&.usable?
    return if kra_data.entity&.entity_setting&.kra_service_provider.present?

    "KRA isn't fully set up for #{kra_data.entity&.name}: its KRA service provider (NDML, CDSL or CAMS) isn't set. " \
      "Ask an admin to set it in the entity settings, or continue without KRA data."
  end

  # Digio refused because of our account (KRA_ACCOUNT_ERRORS), so the investor's details were never checked
  def kra_account_failure(kra_data, response)
    Rails.logger.error("KRA setup problem on our Digio account: #{response['code']} #{response['message']} (Digio ref #{response['details']})")
    kra_data.update(status: KRA_NOT_CONFIGURED, response: response)
    message = "KRA isn't set up on our Digio account yet, so PAN #{kra_data.PAN} couldn't be checked. " \
              "Continue without KRA data and tell support."
    [message, registry_detail(response["message"].to_s, "KRA")].compact_blank.join(" ")
  end

  # X7: CVL refused the fund's own account, so the investor's details were never checked. Support is told once a day
  # per fund; the connection stays as it is, so lookups work again as soon as it is fixed.
  def kra_setup_refused_failure(kra_data, error)
    Rails.logger.warn("KRA setup refused (#{error.code}) for KycData #{kra_data.id}")
    kra_data.update(status: KRA_NOT_CONFIGURED, response: { "route" => "cvl", "code" => error.code }.compact)
    connection = kra_data.entity.kra_connection
    KraOpsMailer.with(kra_connection_id: connection.id, code: error.code).setup_refused.deliver_later if connection&.claim_setup_alert!
    KRA_SETUP_REFUSED
  end

  # Logs KRA failure and updates status in the DB. The failed answer is kept in `response` too, so a reused
  # failure (design ③) can show the same message again without calling KRA.
  def log_kra_failure(kra_data, response)
    msg = response["error"] || response["message"] || response.dig("error_details", "error_description") || "Unknown error"
    Rails.logger.error("KRA Error: #{msg}")
    Rails.logger.debug { "KRA Response: #{response}" }
    kra_data.update(status: "Failed", response: response)
  end

  # The stored outcome, worded as if just fetched (H3, E5, X3)
  def stored_kra_result(kra_data)
    if kra_data.kra_success
      [true, "KRA Data found for PAN: #{kra_data.PAN}"]
    else
      [false, kra_failure_message(kra_data, kra_data.response || {})]
    end
  end
end
