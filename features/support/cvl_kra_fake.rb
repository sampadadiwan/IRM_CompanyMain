class CvlKraFake
  KEY = "made-up-aes-key-for-test".freeze
  HOSTS = %w[api.kracvl.com krapancheck.cvlindia.com].freeze
  TOKEN = "made-up-cvl-token".freeze

  Call = Data.define(:url, :path, :headers, :payload)

  attr_reader :calls
  attr_accessor :inquiry_name, :inquiry_fields

  def self.seal(hash)
    cipher = OpenSSL::Cipher.new("aes-192-cbc").encrypt
    cipher.key = KEY
    iv = cipher.random_iv
    "#{Base64.urlsafe_encode64(iv)}:#{Base64.urlsafe_encode64(cipher.update(hash.to_json) + cipher.final)}"
  end

  def self.unseal(text)
    iv, data = text.split(":").map { |part| Base64.urlsafe_decode64(part) }
    cipher = OpenSSL::Cipher.new("aes-192-cbc").decrypt
    cipher.key = KEY
    cipher.iv = iv
    JSON.parse(cipher.update(data) + cipher.final)
  end

  def self.kyc_data(pan:, **overrides)
    address = { "ADD1" => "12 Lake View", "ADD2" => "Andheri", "ADD3" => "", "CITY" => "Mumbai", "STATE" => "027", "CTRY" => "101", "PINCD" => "400053" }
    { "APP_PAN_NO" => pan, "APP_NAME" => "RAHUL K MEHTA", "APP_STATUS" => "07", "APP_DOB_DT" => "16/08/1985",
      "APP_F_NAME" => "KUMAR MEHTA", "APP_MOB_NO" => "9820012345", "APP_EMAIL" => "RAHUL@EXAMPLE.COM" }
      .merge(address.transform_keys { |k| "APP_PER_#{k}" })
      .merge(address.transform_keys { |k| "APP_COR_#{k}" })
      .merge(overrides.transform_keys(&:to_s))
  end

  def initialize
    @calls = []
    @queued = Hash.new { |hash, path| hash[path] = [] }
    @answers = {}
    @status = "007"
    @record = {}
    @inquiry_name = "RAHUL K MEHTA"
    # Extra APP_PAN_INQ fields, e.g. the record dates APP_MODDT / APP_ENTRYDT / APP_STATUSDT
    @inquiry_fields = {}
  end

  def install
    WebMock.stub_request(:any, /kracvl\.com|cvlindia\.com/).to_return { |req| respond(req) }
    self
  end

  def holds(status, **record)
    @status = status
    @record = record
  end

  def answer(path, **spec)
    @answers[path] = spec
  end

  def answer_once(path, **spec)
    @queued[path] << spec
  end

  def refuse(path, code, message = "made-up refusal")
    answer(path, refuse: [code, message])
  end

  def calls_to(path)
    calls.select { |call| call.path == path }
  end

  def respond(req)
    raise "CVL was called with #{req.method.upcase} #{req.uri}" unless req.method == :post && HOSTS.include?(req.uri.host)

    path = req.uri.path.split("/").last
    payload = self.class.unseal(JSON.parse(req.body))
    headers = req.headers.transform_keys { |name| name.downcase.tr("-", "_") }
    @calls << Call.new(url: "https://#{req.uri.host}#{req.uri.path}", path:, headers:, payload:)

    spec = @queued[path].shift || @answers[path] || {}
    raise Net::ReadTimeout if spec[:timeout]
    return { status: spec[:status] || 200, body: spec[:raw] } if spec.key?(:raw)

    { status: 200, body: self.class.seal(body_for(path, payload, spec)).to_json }
  end

  private

  def body_for(path, payload, spec)
    if spec[:refuse]
      code, message = spec[:refuse]
      return { "success" => "0", "token" => "", "validity" => "", "error_code" => code, "error_message" => message }
    end

    case path
    when "GetToken"
      validity = 1.day.from_now.in_time_zone("Asia/Kolkata").strftime("%Y%m%d%H%M%S")
      { "success" => "1", "token" => TOKEN, "validity" => validity, "error_code" => "", "error_message" => "" }
    when "GetPanStatus"
      resdtls("APP_PAN_INQ" => { "APP_PAN_NO" => payload["pan"], "APP_NAME" => inquiry_name, "APP_STATUS" => @status }.merge(inquiry_fields))
    else
      pan = payload.dig("APP_REQ_ROOT", "APP_PAN_INQ", "APP_PAN_NO")
      resdtls("KYC_DATA" => self.class.kyc_data(pan:, **@record))
    end
  end

  def resdtls(content)
    { "resdtls" => content.to_json, "error_code" => "", "error_message" => "" }
  end
end

module CvlKraFakeWorld
  def cvl_kra
    @cvl_kra ||= CvlKraFake.new.install
  end
end
World(CvlKraFakeWorld)
