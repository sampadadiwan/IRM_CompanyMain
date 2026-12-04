# Service class to handle fetching and verifying CKYC/KRA data for Investor KYCs
class CkycKraService
  # KRA error codes from Digio's KRA error code list (documentation.digio.in/digikyc/kra/error_codes), grouped by
  # what the user should do. ERR-00000 means success and is ignored.
  KRA_DOB_ERRORS = %w[ERR-90013 WEBERR-012].freeze
  KRA_PAN_ERRORS = %w[WEBERR-027 WEBERR-999 ERR-90021 ERR-00009].freeze
  KRA_NOT_SHAREABLE_ERRORS = %w[ERR-90136 ERR-90144 WEBERR-013 ERR-90085].freeze
  # Digio's answers about our own account, not the investor: KRA isn't set up for our client id, or the endpoint
  # was withdrawn. Recorded as "Not Configured", which is never reused, so a lookup can run again as soon as Digio
  # fixes the account.
  KRA_ACCOUNT_ERRORS = %w[CREDENTIALS_NOT_CONFIGURED API_DEPRECATED].freeze
  KRA_NOT_CONFIGURED = "Not Configured".freeze

  # Finds this KYC's CKYC row for its PAN. With create: true the row is created if missing, and the
  # phone is brought up to date, so a retry with a corrected mobile reuses the same row.
  # Check the returned row with #fetchable? before making a paid call: a row that failed validation
  # is returned unsaved with its errors.
  # CKYC 2.0 needs no mobile number (the OTP goes to the record's own contacts); phone is ignored.
  def fetch_ckyc_data(investor_kyc, phone: nil, create: false)
    find_or_prepare(investor_kyc, :ckyc, phone: nil, create:)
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

  # ── CKYC 2.0 (via the fund's hosted Digio service; Ckyc::Lookup does the work) ──
  # Each returns [success, message, request_id]. success with a request_id = an OTP was sent;
  # success without one = the record was downloaded (consent already on file).

  # Step 1: searches by PAN (or reuses a recent search) and opens the download: sends the OTP, or
  # downloads straight away when the investor's consent is on file. Several records -> MULTIPLE_FOUND.
  def search_ckyc_data_and_send_otp(ckyc_data)
    upgrade_to_ckyc_v2(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC")
    return [false, blocked, nil] if blocked

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).start)
  end

  # Resend OTP: opens a new download for the same record
  def send_ckyc_otp(ckyc_data)
    upgrade_to_ckyc_v2(ckyc_data)
    blocked = not_fetchable_reason(ckyc_data, "CKYC")
    return [false, blocked, nil] if blocked

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).resend)
  end

  # Step 2: downloads the record with the OTP the investor received on their mobile or email
  def get_ckyc_data(otp, ckyc_data, request_id, channel: "MOBILE")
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
  rescue StandardError => e
    [false, unexpected_failure(kra_data, "KRA", "download_pan", e)]
  end

  # E7: the user picked one of the records CKYC's search returned; only a reference from that search is accepted
  def choose_ckyc_record_and_send_otp(ckyc_data, reference_id)
    # 1.0's search results have no 2.0 reference ids: search again on 2.0
    return search_ckyc_data_and_send_otp(ckyc_data) if ckyc_data.ckyc_v1?

    ckyc_tuple(Ckyc::Lookup.new(ckyc_data).choose(reference_id))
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
    switch_to_ckyc_v2(kyc_data) if source == :ckyc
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
    ["The #{label} check could not be started.", errors || "Please check the PAN#{' and date of birth' if label == 'KRA'}."].join(" ")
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

    if error.is_a?(KycVerify::RegistryUnavailable)
      Rails.logger.warn("#{label} #{step} unavailable for KycData #{kyc_data&.id}: #{error.message}")
      kyc_data&.update(status: "Unavailable") if kyc_data&.persisted?
      format(REGISTRY_DOWN_MESSAGE, label)
    else
      Rails.logger.error("#{label} #{step} failed for KycData #{kyc_data&.id}: #{error.class}: #{error.message}\n#{error.backtrace&.first(5)&.join("\n")}")
      "Something went wrong while contacting #{label}. Please try again; if it keeps happening, contact support."
    end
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
