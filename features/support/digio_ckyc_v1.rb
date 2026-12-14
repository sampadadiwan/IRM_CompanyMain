# CKYC 1.0 answers in the shapes of Digio's DigiCKYC v1.3 document (docs/operations/ckyc_1_3_digio/digio_digickyc_guide.md), and an HTTP fake
# of its three calls for @ckyc-http scenarios.
module DigioCkycV1Samples
  def ckyc_v1_record(reference_id: "INHELN17011111", name: "MR RAVI  KUMAR", mobile: "XXXXXX2345", number: "XXXXXXXXXX5555")
    { ckyc_number: number, ckyc_reference_id: reference_id, masked_ckyc_no: number, name:, fathers_name: "MR ANIL  KUMAR",
      age: "34", image_type: "jpg", photo: "", kyc_date: "24-05-2024", updated_date: "24-05-2024", remarks: "",
      ckyc_prefix: "NORMAL_ACCOUNT", id_details: { idDetails: [{ status: "03", type: "C" }] }, mobile_code: "", mobile_number: mobile }
  end

  def ckyc_v1_search_answer(*records)
    records = [ckyc_v1_record] if records.empty?
    { success: true, error_message: nil, search_response: records.first, search_results: (records if records.size > 1),
      id_type: "PAN", id_value: "ABCDE1234F" }
  end

  def ckyc_v1_not_found_answer
    { success: false, error_message: "No record found", search_response: nil, search_results: nil, id_type: "PAN", id_value: "ZZZZZ9999Z" }
  end

  def ckyc_v1_otp_answer(request_id: "RQTQR89WVNH5RAHY", mobile: "9820012345")
    { success: true, message: "OTP has been sent to the registered mobile number XXXXXX#{mobile.last(4)}", request_id:,
      auth_type: "MOBILE_NO", auth_value: mobile }
  end

  def ckyc_v1_refusal(text)
    { success: false, error_message: text }
  end

  def ckyc_v1_resent_answer(mobile_last4: "2345", left: 2)
    ckyc_v1_refusal("OTP re-sent successfully to registered Mobile number XXXXXX#{mobile_last4}. Remaining attempts= #{left}")
  end

  def ckyc_v1_download_answer(first_name: "Ravi", last_name: "Kumar", city: "Mumbai", pan: "ABCDE1234F", line1: "12 Lake View")
    address = { line1:, line2: "Andheri", line3: "", city:, dist: "Mumbai Suburban", state: "Maharashtra", country: "India", pincode: "400053" }
    { ckyc_no: "99892672230965", update_flags: nil,
      personal_details: {
        identification_type: "INDIVIDUAL", constitution_type: "Individual", ckyc_number: "99892672230965", account_type: "Normal",
        prefix: "Mr", first_name:, middle_name: "", last_name:, father_spouse_flag: "Father", father_prefix: "Mr",
        father_first_name: "Anil", father_last_name: "Kumar", gender: "M", dob: "", pan:,
        **address.transform_keys { |k| :"perm_address_#{k}" }, perm_poa_type: "Driving License", perm_current_same: "Y",
        **address.transform_keys { |k| :"curr_address_#{k}" }, curr_poa_type: "Driving License",
        mobile_isd_code: "91", mobile_no: "9820012345", email: "ravi.kumar@example.com", remarks: "",
        kyc_ver_date: "01-01-2022", kyc_document_type: "03"
      },
      id_details: [{ type: "Proof of Possession of Aadhaar", id_no: "xxxxxxxx8730", ver_status: "No" }],
      image_details: [{ reference_id: nil, type: "PHOTO", data: Base64.strict_encode64(File.binread("public/img/logo_big.png")), extension: "png" }],
      related_person_details: [] }
  end

  # The shape the live v4 service sends back: the record sits under download_response
  def ckyc_v1_live_download_answer
    { success: true, error_message: nil, download_response: ckyc_v1_download_answer, auth_type: nil, auth_value: nil }
  end
end
World(DigioCkycV1Samples)

class DigioCkycV1Fake
  include DigioCkycV1Samples

  PATH = %r{\A/digio-ckyc/v4/client/kyc/ckyc/(search|get_otp|download)\z}

  Call = Data.define(:url, :op, :body, :authorization)

  attr_reader :calls, :answers

  def initialize(base)
    @base = base
    @calls = []
    @answers = { "search" => [200, ckyc_v1_search_answer], "get_otp" => [200, ckyc_v1_otp_answer] }
  end

  def install
    WebMock.stub_request(:any, /\A#{Regexp.escape(@base)}/).to_return { |req| respond(req) }
    self
  end

  def answer(op, body, status: 200)
    @answers[op] = [status, body]
  end

  def bodies(op)
    calls.select { |call| call.op == op }.map(&:body)
  end

  def downloads
    bodies("download").reject { |body| body["otp"].to_s.empty? }
  end

  def respond(req)
    op = req.uri.path[PATH, 1]
    body = JSON.parse(req.body.to_s.presence || "{}")
    url = req.uri.dup
    url.port = nil if url.port == url.default_port
    @calls << Call.new(url.to_s, op || req.uri.path, body, req.headers["Authorization"])
    raise "CKYC 1.0 called an address outside the document: #{req.method.upcase} #{req.uri}" unless op && req.method == :post

    key = op == "download" && body["otp"].to_s.empty? ? "resend" : op
    status, answer = @answers[key] || [200, key == "resend" ? ckyc_v1_resent_answer : ckyc_v1_live_download_answer]
    { status:, body: answer.to_json, headers: { "Content-Type" => "application/json" } }
  end

  def otp_requests
    calls.count { |call| call.op == "get_otp" || (call.op == "download" && call.body["otp"].to_s.empty?) }
  end
end
