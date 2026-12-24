# Fake of a fund's CapHive-hosted Digio CKYC 2.0 service for @ckyc-http scenarios. Answers every
# v4 path under any *.test host through WebMock, keeps per-PAN registry state between calls, records
# each call, and can be told to fail a call. Shapes follow Digio's CKYC 2.0 guide and Postman
# collection (openspec/changes/archive/2026-12-24-ckyc-2-0-digio/design.md, assumption A14). Steps reach it through
# `ckyc_fake`.
class CkycFake
  HOST = %r{\Ahttps?://[a-z0-9.-]+\.test(:\d+)?/digio-ckyc/v4/client/kyc/}
  FIXTURES = Rails.root.join("features/support/ckyc")
  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze
  VALID_OTP = "123456".freeze

  Call = Data.define(:op, :path, :body)

  OPS = {
    "ckyc/search" => :search, "ckyc/download/initiate" => :initiate, "ckyc/download" => :download,
    "ckyc/register" => :register, "ckyc/ckyc_upload/probable_match/submit_decision" => :decide
  }.freeze

  # One registry person the fake knows, by PAN
  Person = Struct.new(:pan, :name, :ckyc_number, :reference_id, :mobile, :email, :consented, :face_matches,
                      :legal_entity, keyword_init: true)

  attr_reader :calls, :people, :statuses, :matches, :otps_sent

  def initialize
    @calls = []
    @failures = {}
    @people = {}
    @statuses = Hash.new { |h, k| h[k] = [] }
    @matches = {}
    @requests = {}
    @otps_sent = 0
  end

  def install
    WebMock.stub_request(:any, HOST).to_return { |req| respond(req) }
    self
  end

  # A record in the registry. mobile/email nil = no contacts (fallback consent only).
  def add_person(pan:, name: "Sourav kumar", ckyc_number: "61695549804457", reference_id: "INYWHI11825347",
                 mobile: "84******39", email: "so********ar@digio.in", consented: false, face_matches: true,
                 legal_entity: false)
    @people[pan] = Person.new(pan:, name:, ckyc_number:, reference_id:, mobile:, email:, consented:, face_matches:,
                              legal_entity:)
  end

  # A second record for the same PAN (several found)
  def add_duplicate(pan:, reference_id:, name:)
    (@extra ||= Hash.new { |h, k| h[k] = [] })[pan] << { reference_id:, name: }
  end

  # The next answers /customer/{id} gives, in order; the last one repeats
  def queue_status(customer_ref, *bodies)
    @statuses[customer_ref].concat(bodies)
  end

  def set_matches(customer_ref, records)
    @matches[customer_ref] = records
  end

  # status: HTTP status (with a JSON error body unless body: given); timeout: raises Net::OpenTimeout;
  # ssl: raises an SSL error; times: how many calls fail before healing.
  # error: an exception class raised instead of answering (an unexpected failure inside the HTTP call)
  def refuse(op, status: 400, message: "Request failed", body: nil, timeout: false, ssl: false, times: nil, error: nil)
    @failures[op] = { status:, message:, body:, timeout:, ssl:, times:, error: }
  end

  def heal(op) = @failures.delete(op)

  # The registry no longer finds this PAN (searches return no records)
  def remove_person(pan) = @people.delete(pan)

  # E23: every open download journey expires (the next download gets "Invalid request id")
  def expire_requests! = @requests.clear

  def calls_to(op) = calls.select { |c| c.op == op }

  private

  def op_for(path)
    rest = path.delete_prefix("/digio-ckyc/v4/client/kyc/")
    return OPS[rest] if OPS.key?(rest)
    return :customer if rest.start_with?("ckyc/customer/")
    return :probable_matches if rest.start_with?("ckyc/ckyc_upload/probable_match/")

    :unknown
  end

  def respond(req)
    op = op_for(req.uri.path)
    body = parse_body(req)
    calls << Call.new(op:, path: req.uri.path, body:)
    failure = take_failure(op)
    return failed(failure) if failure

    status, json = send(:"#{op}_response", body, req.uri.path)
    { status:, body: json.to_json, headers: JSON_HEADERS }
  end

  def parse_body(req)
    if req.headers["Content-Type"].to_s.start_with?("multipart/")
      raw = req.body.to_s.b
      request_json = raw[/name="register_ckyc_request"\r\n(?:Content-[^\r]*\r\n)*\r\n(.*?)\r\n--/m, 1]
      { "parts" => raw.scan(/Content-Disposition: form-data; name="([^"]+)"/).flatten,
        "register_ckyc_request" => request_json && JSON.parse(request_json.force_encoding("UTF-8")),
        "raw" => raw.byteslice(0, 200_000) }
    else
      req.body.present? ? JSON.parse(req.body) : {}
    end
  end

  def take_failure(op)
    failure = @failures[op]
    return unless failure

    failure[:times] -= 1 if failure[:times]
    @failures.delete(op) if failure[:times]&.zero?
    failure
  end

  def failed(failure)
    raise failure[:error], "unexpected failure" if failure[:error]
    raise Net::OpenTimeout if failure[:timeout]
    raise OpenSSL::SSL::SSLError, "certificate unknown" if failure[:ssl]

    { status: failure[:status], body: failure[:body] || { success: false, error_message: failure[:message], message: failure[:message] }.to_json,
      headers: JSON_HEADERS }
  end

  def fixture(name) = JSON.parse(FIXTURES.join("#{name}.json").read)

  def search_response(body, _path)
    pan = body.dig("id_values", 0, "id_no")
    person = @people[pan]
    return [200, { success: true, search_results: [], search_key: "IOV#{SecureRandom.hex(4)}", id_type: "PAN", id_value: pan }] unless person

    base = fixture("search_individual")
    one = base["search_response"].merge("ckyc_reference_id" => person.reference_id, "name" => person.name,
                                        "first_name" => person.name.split.first, "last_name" => person.name.split[1..].join(" "),
                                        "mobile_number" => person.mobile, "email" => person.email, "matched_ovd_number" => pan)
    results = [one] + (@extra&.dig(pan) || []).map { |x| one.merge("ckyc_reference_id" => x[:reference_id], "name" => x[:name]) }
    [200, base.merge("search_response" => one, "search_results" => results, "id_value" => pan)]
  end

  def person_by_reference(ref)
    @people.values.find { |p| p.reference_id == ref || p.ckyc_number == ref } ||
      @extra&.each_pair&.find { |_pan, xs| xs.any? { |x| x[:reference_id] == ref } }&.then { |pan, _| @people[pan] }
  end

  def initiate_response(body, _path)
    person = person_by_reference(body["ckyc_id"])
    return [400, { success: false, message: "No record found for #{body['ckyc_id']}" }] unless person

    request_id = SecureRandom.uuid
    has_contacts = person.mobile.present? || person.email.present?
    mode = if !person.consented && body["consent_type"].present? then body["consent_type"]
           elsif !person.consented && (has_contacts || person.legal_entity) then "OTP"
           else ""
           end
    @requests[request_id] = { person:, mode: }
    @otps_sent += 1 if mode == "OTP"
    json = { success: true, message: "Individual Entity record found for download", transaction_id: "CKYC#{SecureRandom.hex(8)}",
             request_id:, mode:, consent_check: person.consented, has_mobile_number: person.mobile.present?,
             has_email_address: person.email.present? }
    json.merge!(mobile: person.mobile, email: person.email, otp_identifiers: { MOBILE: "M-OTP", EMAIL: "E-OTP" }) if mode == "OTP"
    [200, json]
  end

  def download_response(body, _path)
    req = @requests[body["request_id"]]
    return [400, { success: false, message: "Invalid request id" }] unless req

    person = req[:person]
    unless person.consented
      if body.key?("otp")
        return [400, { success: false, message: "Invalid OTP" }] unless body["otp"] == VALID_OTP
      elsif body.key?("b64_photo")
        return [400, { success: false, message: "Face authentication failed: photo does not match" }] unless person.face_matches
      elsif !body.key?("base64_file")
        return [400, { success: false, message: "Consent is required" }]
      end
    end
    person.consented = true
    record = fixture("download_individual")
    record["ckyc_no"] = person.ckyc_number
    record["personal_details"].merge!("ckyc_number" => person.ckyc_number, "pan" => person.pan, "full_name" => person.name,
                                      "first_name" => person.name.split.first, "last_name" => person.name.split[1..].join(" "))
    [200, record]
  end

  def register_response(_body, _path)
    [200, { status: "SUCCESS", message: "CKYC registration request submission successful", reference_id: SecureRandom.uuid }]
  end

  def customer_response(_body, path)
    ref = CGI.unescape(path.split("/").last)
    queue = @statuses[ref]
    current = queue.size > 1 ? queue.shift : queue.first
    [200, { customer_id: ref, status: "AWAITING_RESPONSE" }.merge(current || {})]
  end

  def probable_matches_response(_body, path)
    ref = CGI.unescape(path.split("/").last)
    [200, { applicants_record: { applicant_name: "PRIYA SHAH", no_of_probable_match: (@matches[ref] || []).size },
            probable_match_record: @matches[ref] || [], expiring_in: 15 }]
  end

  def decide_response(_body, _path)
    [200, { status: "SUCCESS", message: "Successfully submitted decision request" }]
  end

  def unknown_response(_body, path)
    [404, { message: "No route #{path}" }]
  end
end

module CkycFakeWorld
  def ckyc_fake
    @ckyc_fake ||= CkycFake.new.install
  end
end

World(CkycFakeWorld)
