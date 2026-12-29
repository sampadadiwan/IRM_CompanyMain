class KycData < ApplicationRecord
  include JsonTable

  belongs_to :investor_kyc
  belongs_to :entity

  ADDRESS_FIELDS = {
    # H2/E10: Digio's KRA answer names the pincode `pin_code` (`pincode` kept as a fallback for older answers)
    kra: {
      correspondence: %i[address_line1 address_line2 address_line3 city state country pin_code],
      permanent: %i[address_line1 address_line2 address_line3 city state country pin_code]
    },
    ckyc: {
      correspondence: %i[corr_address_line1 corr_address_line2 corr_address_line3 corr_address_city corr_address_pincode corr_address_dist corr_address_state corr_address_country],
      permanent: %i[perm_address_line1 perm_address_line2 perm_address_line3 perm_address_city perm_address_pincode perm_address_dist perm_address_state perm_address_country]
    }
  }.freeze

  enum :source, { kra: "kra", ckyc: "ckyc" }

  # CKYC OTP limits, enforced on the server (the 90 s timer on the OTP screen is only a hint).
  # At most OTP_MAX_SENDS OTPs per OTP_WINDOW, at least OTP_RESEND_WAIT apart. A successful download
  # uses the OTP up, so it clears the counter (see #clear_otp_state!).
  OTP_MAX_SENDS = 3
  OTP_RESEND_WAIT = 90.seconds
  OTP_WINDOW = 30.minutes

  # Honorifics ignored when comparing names ("MR DINESH RATHORE" matches "Dinesh Rathore")
  NAME_PREFIXES = %w[mr mrs ms miss dr shri smt kum kumari].freeze

  # PAN is sent to the registry as-is and the format check below wants upper case, so "abcde1234f " is
  # stored as "ABCDE1234F" instead of failing validation after the KYC was already saved.
  normalizes :PAN, with: ->(pan) { pan.to_s.gsub(/\s+/, "").upcase }
  # "+91 98200 12345" / "098200 12345" -> "9820012345". Only a leading 91 / 0 is dropped, so a mistyped
  # longer number stays wrong (and fails the 10-digit check) instead of being cut to some other number.
  normalizes :phone, with: ->(phone) { phone.to_s.gsub(/\D/, "").sub(/\A(?:91|0)(?=\d{10}\z)/, "") }

  # The fetched answer belongs to the inputs it was fetched with; when those change it no longer
  # describes this investor, so it is dropped (the full history stays in request_data/response_data).
  before_save :reset_fetched_data, if: :fetch_inputs_changed?
  # kyc-registry-last-updated D2: after the reset above, so an answer that is dropped takes its dates with it.
  # E4 E5 PAN / DOB corrected; X2 a refused KRA re-fetch replaces the record; E3 E16 a kept answer keeps its dates.
  before_save :copy_registry_dates, if: :registry_answer_changed?

  # kyc-registry-status-filters: the KYC's CKYC / KRA status and number follow every lookup that is saved or
  # removed (H1-H4, E3, E4, E12). A failed copy is logged and never fails the lookup (X2).
  after_save :sync_investor_kyc_registry_fields
  after_destroy :sync_investor_kyc_registry_fields

  validates :source, :PAN, presence: true
  validates :birth_date, presence: true, if: :kra?
  # CKYC 1.0 sent the OTP to a mobile the user typed; 2.0 sends it to the record's own contacts (E9).
  # A business has no OTP: CKYC checks its date of incorporation instead.
  validates :phone, presence: true, if: -> { ckyc_v1? && !ckyc_business? }

  validates :phone,
            format: { with: /\A\d{10}\z/, message: "must be exactly 10 digits and contain only numbers" },
            if: -> { ckyc_v1? && (!ckyc_business? || phone.present?) }
  validates :PAN, format: { with: /\A[A-Z]{5}[0-9]{4}[A-Z]\z/, message: "must be a valid PAN number" }
  validates :PAN, uniqueness: { scope: %i[source investor_kyc_id], message: "should be unique for the same source and KYC" }
  validates :status, length: { maximum: 20 }, allow_blank: true

  # api_version 1 = CKYC 1.0 (Digio's old API, phone typed by the user); 2 = CKYC 2.0 via the fund's
  # hosted service. Old rows keep 1 so their stored answers are still read the 1.0 way (Ckyc::Record).
  def ckyc_v1? = ckyc? && api_version.to_i != 2
  def ckyc_v2? = ckyc? && api_version.to_i == 2
  # A company's or other entity's CKYC 1.0 record: downloaded with its date of incorporation (birth_date), no OTP
  def ckyc_business? = ckyc_v1? && investor_kyc&.non_individual? == true

  def ckyc_record
    Ckyc::Record.new(response, api_version)
  end

  # The record on this row came from CKYC 1.0 (an old row, or one a 2.0 lookup hasn't replaced yet)
  def ckyc_1_0_record? = ckyc? && response.present? && !ckyc_record.v2?

  # CKYC 2.0: the person's identity for this row's PAN (consent, CKYC number and OTP limits are per
  # entity + PAN). Usually the KYC's own identity; a row added by hand for another PAN gets its own.
  def ckyc_identity
    kyc_identity = investor_kyc&.ckyc_identity
    return kyc_identity if kyc_identity&.pan == self.PAN

    CkycIdentity.find_by(entity_id:, pan: self.PAN)
  end

  def otp_sends_in_window
    return 0 if otp_sent_at.nil? || otp_sent_at < OTP_WINDOW.ago

    otp_resend_count.to_i
  end

  def remaining_otp_attempts
    return ckyc_identity.remaining_otp_attempts if ckyc_v2? && ckyc_identity

    [OTP_MAX_SENDS - otp_sends_in_window, 0].max
  end

  # Seconds until another OTP may be sent (0 = now)
  def otp_wait_seconds
    return ckyc_identity.otp_wait_seconds if ckyc_v2? && ckyc_identity
    return 0 if otp_sent_at.nil?

    [(otp_sent_at + OTP_RESEND_WAIT - Time.current).ceil, 0].max
  end

  def can_resend_otp?
    otp_block_reason.nil?
  end

  # Why an OTP can't be sent right now, in words the user can act on; nil when it can
  def otp_block_reason
    return ckyc_identity.otp_block_reason if ckyc_v2? && ckyc_identity

    if remaining_otp_attempts.zero?
      minutes = ((otp_sent_at + OTP_WINDOW - Time.current) / 60).ceil
      "Too many OTP requests for this PAN. Please try again in #{minutes} minute#{'s' if minutes != 1}, or continue without CKYC."
    elsif otp_wait_seconds.positive?
      "An OTP was sent a moment ago. Please wait #{otp_wait_seconds} seconds before requesting another."
    end
  end

  # How long a sent OTP is treated as still usable: within this, reloading the OTP step shows the same
  # OTP screen again instead of sending (and paying for) a new OTP
  OTP_PENDING_FOR = 10.minutes

  # The request_id of the OTP sent last, while it is still pending (nil once used, too old, or cancelled by
  # CKYC: an "otp_cancelled" entry newer than it, D15). Read from the send_otp response logged in response_data,
  # whose keys are timestamps.
  def pending_otp_request_id
    return if otp_sent_at.nil? || otp_sent_at < OTP_PENDING_FOR.ago

    latest = (response_data || {}).sort_by { |at, _| at.to_s }.reverse_each.map(&:last).find do |logged|
      logged.is_a?(Hash) && (logged["step"] == "otp_cancelled" || logged["request_id"].present?)
    end
    latest&.dig("request_id").presence
  end

  # KRA reuse rule (design ③, D3). A stored KRA answer for the same PAN + DOB is shown again instead of paying
  # for another call while it is inside its window. "Unavailable" (registry down) and no outcome are never
  # reused; a changed PAN/DOB clears the outcome first (reset_fetched_data), so corrections always call KRA.
  KRA_REUSE_WINDOWS = { "Success" => 10.minutes, "Failed" => 6.hours }.freeze

  # H3/E5/X3 reuse inside the window; E6 registry down and E7 past the window call again
  def kra_reuse_answer?
    window = KRA_REUSE_WINDOWS[status]
    # Unsaved lookup inputs mean the stored answer isn't for them (only PAN/DOB matter: the call log's JSON
    # columns read as "changed in place" within the request that just wrote them)
    return false if will_save_change_to_PAN? || will_save_change_to_birth_date? || will_save_change_to_status?

    kra? && persisted? && window.present? && updated_at.present? && updated_at > window.ago
  end

  # Why Try again / Re-fetch won't call KRA right now, in words the user can act on; nil when it will
  def kra_refetch_block_reason
    return unless kra_reuse_answer?

    if status == "Success"
      minutes = ((updated_at + KRA_REUSE_WINDOWS["Success"] - Time.current) / 60).ceil
      "KRA was checked less than 10 minutes ago, so its answer is shown again. You can re-fetch in #{minutes} minute#{'s' if minutes != 1}."
    else
      "Change the PAN or date of birth to try again - KRA gives the same answer for the same details. " \
        "Without a change, KRA can be asked again after #{l_time(updated_at + KRA_REUSE_WINDOWS['Failed'])}."
    end
  end

  # E8: status while CKYC's search returned several records for the PAN and the user hasn't picked one
  MULTIPLE_FOUND = "Multiple Found".freeze
  # CKYC 2.0: the record has no mobile/email, so consent is needed by consent form or face check (phase 4)
  CONSENT_NEEDED = "Consent Needed".freeze

  # The records the last CKYC search returned, each with ckyc_reference_id (what the OTP is asked for), a masked
  # ckyc_number / masked_ckyc_no (shown, never sent), name, fathers_name, age, kyc_date, mobile_number (masked), ...
  # Several matches come in search_results, a single one only in search_response. Empty when there was no search.
  def ckyc_search_candidates
    # 1.0 logs the search answer itself; 2.0 logs { "call", "request", "response" }
    results = (response_data || {}).sort_by { |at, _| at.to_s }.reverse_each.lazy.filter_map do |_, logged|
      next unless logged.is_a?(Hash)

      answer = logged["response"].is_a?(Hash) ? logged["response"] : logged
      if answer["search_results"].is_a?(Array) then answer["search_results"]
      elsif answer["search_response"].is_a?(Hash) then [answer["search_response"]]
      end
    end.first
    Array(results).select { |result| result.is_a?(Hash) && result["ckyc_reference_id"].present? }
  end

  # kyc-registry-last-updated: when the investor's record was last changed, and first created, at the registry, as
  # { updated: Date or nil, created: Date or nil }, from the call log of the fetch that gave this row its record.
  # Nothing unless the row holds a successful record (D3, X1 X2): on success the newest logged inquiry / search is
  # this fetch's own, while a failure or refusal may sit on top of an older run's entries. Each date stands alone:
  # a missing one is never filled from the other (D6, E1).
  def registry_dates_from_log
    return {} unless status == "Success" && response.present?

    texts = if ckyc_v1?
              # D5 H2 E2: the search's record that was downloaded; the download masks its own KYC_DATE
              candidates = ckyc_search_candidates
              record = candidates.find { |candidate| candidate["ckyc_reference_id"].to_s == external_identifier.to_s }
              record ||= candidates.first if candidates.one?
              { updated: record&.dig("updated_date"), created: record&.dig("kyc_date") }
            elsif kra?
              # D4 H1: the inquiry's APP_MODDT / APP_ENTRYDT; the fetch's KYC_DATA has neither, and APP_STATUSDT is
              # when the status changed, not the record
              inquiry = latest_kra_inquiry
              { updated: inquiry&.dig("APP_MODDT"), created: inquiry&.dig("APP_ENTRYDT") }
            else
              {} # D10 X3: CKYC 2.0 is not read
            end
    texts.transform_values { |text| KycData.registry_date(text) }
  end

  # A registry's date, "01-11-2025 08:10:00", "16/10/2026 12:40:00" or "07-06-2022", as a Date (E8). nil when blank,
  # unreadable (X4: "31-02-2025", CKYC's masked "********") or one of KRA's placeholders for none (E7: "01-01-1900",
  # "00-00-0000").
  def self.registry_date(text)
    day, month, year = text.to_s.match(%r{\A\s*(\d{2})[-/](\d{2})[-/](\d{4})})&.captures&.map(&:to_i)
    return if year.nil? || year <= 1900

    Date.new(year, month, day)
  rescue Date::Error
    nil
  end

  # CKYC 2.0: where the pending OTP went, as CKYC masked it ("84******39" -> "84••••39"), from the
  # initiate step's log entry: { mobile:, email: } (each nil when the record has none)
  def pending_otp_contacts
    (response_data || {}).sort_by { |at, _| at.to_s }.reverse_each do |_, logged|
      next unless logged.is_a?(Hash) && logged["step"] == "initiate"

      return { mobile: KycData.mask_contact(logged["mobile"]), email: KycData.mask_contact(logged["email"]) }
    end
    { mobile: nil, email: nil }
  end

  def self.mask_contact(value)
    value.to_s.gsub(/[*Xx•]{2,}/, "••••").presence
  end

  # Appends one entry to the call log, keyed by time like KycVerify#store_kyc_data
  def log_registry_event(entry)
    log = response_data || {}
    key = Time.zone.now.to_s
    key = "#{key} ##{log.keys.count { |k| k.to_s.start_with?(key) } + 1}" if log.key?(key) # never overwrite a same-second entry
    self.response_data = log.merge(key => entry)
  end

  # Saves the request/response log alone, without validations or the fetch-input callbacks, so an error
  # after a registry call doesn't lose the record of what was sent and returned. touch: false leaves updated_at,
  # which the KRA reuse window is measured from, as it was - for an entry about a call that was never made (X3).
  def persist_call_log!(touch: true)
    return unless persisted? && (will_save_change_to_request_data? || will_save_change_to_response_data?)

    update_columns({ request_data:, response_data:, updated_at: (Time.current if touch) }.compact)
  end

  def record_otp_sent!
    update!(otp_resend_count: otp_sends_in_window + 1, otp_sent_at: Time.current, status: "OTP Sent")
  end

  def clear_otp_state!
    update!(otp_resend_count: 0, otp_sent_at: nil)
  end

  # "9820012345" -> "••••••2345"
  def masked_phone
    return if phone.blank?

    "#{'•' * (phone.length - 4)}#{phone.last(4)}"
  end

  def response_pan
    return nil unless usable_response?

    if source == "ckyc"
      ckyc_record["pan"]
    else
      response.dig("personal_information", "pan_number")
    end
  end

  def full_name
    return nil unless usable_response?

    if source == "ckyc"
      ckyc_record["full_name"]&.gsub(/\s+/, " ")&.titleize
    else
      response.dig("personal_information", "name")&.gsub(/\s+/, " ")&.titleize
    end
  end

  def email
    return nil unless usable_response?

    if source == "ckyc"
      ckyc_record["email"]
    else
      response.dig("contact_information", "email_address")
    end
  end

  def phone_from_response
    return nil unless usable_response?

    if source == "ckyc"
      ckyc_record.phone
    else
      response.dig("contact_information", "mobile_number")
    end
  end

  def corr_address
    return nil unless usable_response?

    corr_address = []
    if source == "ckyc"
      record = ckyc_record
      ADDRESS_FIELDS[:ckyc][:correspondence].each { |field| corr_address << record[field] }
    else
      corr_address = kra_address_parts("correspondence_address", ADDRESS_FIELDS[:kra][:correspondence])
    end
    corr_address = corr_address.compact_blank.join(", ").gsub(/,(?=\s*\d{6}\b)/, " -")
  end

  def perm_address
    return nil unless usable_response?

    perm_address = []
    if source == "ckyc"
      record = ckyc_record
      ADDRESS_FIELDS[:ckyc][:permanent].each { |field| perm_address << record[field] }
    else
      perm_address = kra_address_parts("permanent_address", ADDRESS_FIELDS[:kra][:permanent])
    end
    perm_address = perm_address.compact_blank.join(", ").gsub(/,(?=\s*\d{6}\b)/, " -")
  end

  def ckyc_number
    return nil if kra? || !ckyc_record.usable?

    ckyc_record.ckyc_number
  end

  # eg - Validated, or Registered (held by NDML)
  def kra_status
    return nil if ckyc? || !usable_response?

    response.dig("kyc_information", "status")
  end

  # What the KYC's "CKYC Status" / "KRA Status" field shows (kyc-registry-status-filters). Unlike #kra_status this
  # judges nothing: the registry's own words are passed on, so a status never seen before is shown and filterable.
  # KRA: the registry's status text when it answered with one - H1 "Validated (held by NDML)", H2 "Registered (held
  # by NDML)" on a row whose own status is "Failed" - otherwise the lookup's status (E2: Failed, Not Configured,
  # Unavailable). CKYC: the lookup's status (H3 "Success", H4 "Not Found", E3 "OTP Sent"): CKYC 1.0 has no status
  # of its own. E1: any other text passes through. nil when nothing was looked up.
  def registry_status
    info = response["kyc_information"] if kra? && response.is_a?(Hash)
    (info["status"].to_s.strip.presence if info.is_a?(Hash)) || status.presence
  end

  # The KRA application number (APP_NO, E10: blank when the record has none, E11: records from the earlier KRA
  # provider never had one), or the CKYC number of a downloaded record (H3). A CKYC search only finds masked numbers,
  # so nothing is read until a record is downloaded (H4).
  def registry_number
    if kra?
      details = response["other_details"] if response.is_a?(Hash)
      details["APP_NO"].to_s.strip.presence if details.is_a?(Hash)
    elsif ckyc_record.usable?
      ckyc_record.ckyc_number.to_s.strip.presence
    end
  end

  # eg - 007 - for validated
  def kra_status_code
    return nil if ckyc? || response.blank? || !kra_success

    response.dig("kyc_information", "status_code")
  end

  # eg - KYC details have been successfully verified. Customer can start investing - for code 007
  def kra_status_description
    return nil if ckyc? || response.blank? || !kra_success

    response.dig("kyc_information", "status_description")
  end

  # The match helpers compare what the REGISTRY returned with what is on the KYC.
  # true = same, false = different, nil = can't tell (no usable answer, or the field wasn't returned).

  def pan_match
    return unless usable_response?

    returned = response_pan.to_s.gsub(/\s+/, "").upcase
    return if returned.blank?

    returned == KycData.normalize_value_for(:PAN, investor_kyc.PAN)
  end

  def response_birth_date
    return unless usable_response?

    raw = ckyc? ? ckyc_record["dob"] : response.dig("personal_information", "dob")
    parse_registry_date(raw)
  end

  def birth_date_match
    returned = response_birth_date
    return if returned.nil? || investor_kyc.birth_date.blank?

    returned == investor_kyc.birth_date.to_date
  end

  def full_name_match
    return unless usable_response?
    return if full_name.blank? || investor_kyc.full_name.blank?

    comparable_name(full_name) == comparable_name(investor_kyc.full_name)
  end

  # Both addresses (kept for callers that want one answer)
  def address_match
    perm = perm_address_match
    corr = corr_address_match
    return if perm.nil? || corr.nil?

    perm && corr
  end

  def perm_address_match
    return unless usable_response?
    return if perm_address.blank? || investor_kyc.address.blank?

    comparable_address(perm_address) == comparable_address(investor_kyc.address)
  end

  def corr_address_match
    return unless usable_response?
    return if corr_address.blank? || investor_kyc.corr_address.blank?

    comparable_address(corr_address) == comparable_address(investor_kyc.corr_address)
  end

  # A registry answer a person may read and copy: a successful CKYC download, or a KRA record that is Validated or
  # Registered. It does not mean validated - anything that needs a validated KRA record asks #kra_success (E5).
  def usable_response?
    return false if response.blank?

    ckyc? ? ckyc_record.usable? : kra_success || KycData.kra_registered?(response)
  end

  def kra_success
    return false if response.blank? || ckyc?

    KycData.kra_verified?(response)
  end

  # KRA_VALIDATED_CODE is the KRA "KYC validated" code. The text check is kept as a fallback so a KRA that
  # omits the code still counts; before this only the (slightly different, in two places) text was matched.
  KRA_VALIDATED_CODE = "007".freeze
  def self.kra_verified?(response)
    return false unless response.is_a?(Hash)

    info = response["kyc_information"] || {}
    info["status_code"].to_s.strip == KRA_VALIDATED_CODE ||
      info["status_description"].to_s.include?("KYC details have been successfully verified")
  end

  # H1, E1: CVL's state 02, whichever KRA holds the record. Only CVL answers carry cvl_status_code, so a record
  # fetched through Digio is never Registered here (E2).
  CVL_REGISTERED_STATUS = /\A[01346]02\z/
  def self.kra_registered?(response)
    return false unless response.is_a?(Hash)

    info = response["kyc_information"]
    info.is_a?(Hash) && info["cvl_status_code"].to_s.match?(CVL_REGISTERED_STATUS)
  end

  def kra_registered_record?
    kra? && KycData.kra_registered?(response)
  end

  # Set for the rest of the request when a lookup was refused because the fund has no usable KRA connection
  attr_accessor :kra_lookup_refused

  # The latest attempt's outcome was a Registered record. X2: a later attempt that couldn't reach CVL keeps the
  # record but isn't announced as found, and neither does one that was never made (remove-kra-digio E8).
  def kra_registered_result?
    !kra_lookup_refused && status == "Failed" && kra_registered_record?
  end

  # CERSAI's codes. Constitution types K to R are left out: published lists disagree on them, so those show as the code.
  CONSTITUTION_TYPES = {
    "01" => "Individual", "A" => "Sole Proprietorship", "B" => "Partnership Firm", "C" => "Hindu Undivided Family (HUF)",
    "D" => "Private Limited Company", "E" => "Public Limited Company", "F" => "Society",
    "G" => "Association of Persons / Body of Individuals", "H" => "Trust", "I" => "Liquidator",
    "J" => "Limited Liability Partnership (LLP)", "S" => "Foreign Portfolio Investor"
  }.freeze
  RESIDENTIAL_STATUSES = {
    "01" => "Resident Individual", "02" => "Non-Resident Indian (NRI)", "03" => "Foreign National", "04" => "Person of Indian Origin"
  }.freeze

  # nil on records downloaded before other_details was saved
  def constitution_type
    other_detail_name("consti_type", CONSTITUTION_TYPES)
  end

  def residential_status
    other_detail_name("resi_status", RESIDENTIAL_STATUSES)
  end

  def other_detail_name(key, names)
    return unless ckyc? && response.is_a?(Hash)

    code = response.dig("other_details", key).presence
    code && names.fetch(code, code)
  end

  # Stored JSON as the ?debug tables show it. A photo or document is one unbroken string, which stretches the table
  # so wide that every value is off screen, and a list of people is easier to read as rows than as one column per field.
  def self.for_debug_table(data)
    case data
    when nil then {}
    when Hash then data.transform_values { |value| value.nil? ? value : for_debug_table(value) }
    when Array
      items = data.map { |value| for_debug_table(value) }
      items.first.is_a?(Hash) ? items.each.with_index(1).to_h { |item, number| [number.to_s, item] } : items
    when String then data.match?(/\S{512,}/) ? "[file, #{data.bytesize / 1024} KB]" : data
    else data
    end
  end

  def get_json_table
    if source == "ckyc"
      Json2table.get_html_table(ckyc_record.without_images, JsonTable::TABLE_OPTIONS)
    else
      Json2table.get_html_table(response, JsonTable::TABLE_OPTIONS)
    end
  end

  # Always an array: a CKYC answer without images has no "images" key, and callers iterate it
  def get_image_data
    return [] unless ckyc? && response.present?

    ckyc_record.images
  end

  # Also called by lookup paths that write the status with update_columns, which skips the callbacks (X1)
  def sync_investor_kyc_registry_fields
    investor_kyc&.sync_registry_fields_safely
  end

  private

  # The locale's date-and-time format, e.g. "01/12/2026 00:22" for en
  def l_time(time)
    I18n.l(time.in_time_zone)
  end

  def kra_address_parts(key, fields)
    address = response.dig("contact_information", key) || {}
    fields.map do |field|
      field == :pin_code ? (address["pin_code"].presence || address["pincode"]) : address[field.to_s]
    end
  end

  # "MR  Dinesh  RATHORE." -> "dinesh rathore"
  def comparable_name(name)
    words = name.to_s.downcase.gsub(/[^a-z\s]/, " ").split
    words.shift while words.size > 1 && NAME_PREFIXES.include?(words.first)
    words.join(" ")
  end

  def comparable_address(address)
    address.to_s.downcase.gsub(/[^a-z0-9]/, "")
  end

  def parse_registry_date(raw)
    return if raw.blank?

    %w[%d/%m/%Y %d-%m-%Y %Y-%m-%d].each do |format|
      return Date.strptime(raw.to_s.strip, format)
    rescue Date::Error
      next
    end
    nil
  end

  def fetch_inputs_changed?
    return false if new_record?

    will_save_change_to_PAN? || (kra? && will_save_change_to_birth_date?) || (ckyc_v1? && will_save_change_to_phone?) ||
      (ckyc_business? && will_save_change_to_birth_date?)
  end

  # D2, E6: a KRA re-fetch can bring back the same record while its new inquiry carries a newer APP_MODDT,
  # so for KRA a new call log entry counts too. Not for CKYC: its search is logged before the download (E16).
  def registry_answer_changed?
    will_save_change_to_response? || (kra? && will_save_change_to_response_data?)
  end

  # Both columns, always together: {} clears both (D2)
  def copy_registry_dates
    dates = registry_dates_from_log
    self.registry_updated_on = dates[:updated]
    self.registry_created_on = dates[:created]
  end

  # CVL's GetPanStatus answer of the newest KRA lookup, as Kra::Cvl::Gateway logged it (resdtls parsed). Entries of
  # any other shape (Digio-era answers, errors, events) are skipped.
  def latest_kra_inquiry
    (response_data || {}).sort_by { |at, _| at.to_s }.reverse_each do |_, logged|
      details = logged["resdtls"] if logged.is_a?(Hash)
      return details["APP_PAN_INQ"] if details.is_a?(Hash) && details["APP_PAN_INQ"].is_a?(Hash)
    end
    nil
  end

  def reset_fetched_data
    self.status = nil
    self.response = nil
    # The CKYC number belongs to the PAN that was searched; an OTP for the old number would go to someone else
    self.external_identifier = nil if will_save_change_to_PAN?
    self.otp_resend_count = 0
    self.otp_sent_at = nil
  end
end
