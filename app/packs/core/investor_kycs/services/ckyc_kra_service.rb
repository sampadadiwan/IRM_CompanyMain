# Service class to handle fetching and verifying CKYC/KRA data for Investor KYCs
class CkycKraService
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

  # Logs KRA failure and updates status in the DB
  def log_kra_failure(kra_data, response)
    msg = response["error"] || "Unknown error"
    Rails.logger.error("KRA Error: #{msg}")
    Rails.logger.debug { "KRA Response: #{response}" }
    kra_data.update(status: "Failed")
  end
end
