module CersaiCkycFixtures
  DIR = Rails.root.join("features/support/cersai_ckyc_fixtures")

  def self.key(name)
    OpenSSL::PKey::RSA.new(File.read(DIR.join("#{name}.key.pem")))
  end

  def self.key_pem(name)
    File.read(DIR.join("#{name}.key.pem"))
  end

  def self.cert(name)
    OpenSSL::X509::Certificate.new(File.read(DIR.join("#{name}.cert.pem")))
  end

  def self.cert_pem(name)
    File.read(DIR.join("#{name}.cert.pem"))
  end
end

class CersaiCkycFake
  HOSTS = %w[testbed.ckycindia.in www.ckycindia.in].freeze
  PATH = %r{\A/Search/ckycverificationservice/(verify|download|ValidateOTP)\z}
  FUND_PAIRS = %w[acme-test fund-test].freeze

  Call = Data.define(:url, :host, :op, :fi_code, :number, :pid, :body, :pair)

  attr_reader :calls

  def self.search_record(reference_id: "INHELN17011111", name: "MR RAVI  KUMAR", number: "XXXXXXXXXX5555", photo: "")
    { "CKYC_NO" => number, "CKYC_REFERENCE_ID" => reference_id, "NAME" => name, "FATHERS_NAME" => "MR ANIL  KUMAR", "AGE" => "34",
      "IMAGE_TYPE" => "jpg", "PHOTO" => photo, "KYC_DATE" => "24-05-2024", "UPDATED_DATE" => "24-05-2024", "REMARKS" => "" }
  end

  def self.personal_details(**overrides)
    address = { "LINE1" => "12 Lake View", "LINE2" => "Andheri", "LINE3" => "", "CITY" => "Mumbai", "DIST" => "Mumbai Suburban",
                "STATE" => "MH", "COUNTRY" => "IN", "PIN" => "400053" }
    { "CONSTI_TYPE" => "01", "ACC_TYPE" => "01", "CKYC_NO" => "99892672230965", "CKYC_REFERENCE_ID" => "INHELN17011111",
      "PREFIX" => "MR", "FNAME" => "Ravi", "MNAME" => "", "LNAME" => "Kumar", "FATHERSPOUSE_FLAG" => "01", "FATHER_PREFIX" => "MR",
      "FATHER_FNAME" => "Anil", "FATHER_LNAME" => "Kumar", "GENDER" => "M", "DOB" => "", "PAN" => "ABCDE1234F",
      "PERM_CORRES_SAMEFLAG" => "Y", "MOB_CODE" => "91", "MOB_NUM" => "9820012345", "EMAIL" => "ravi.kumar@example.com",
      "KYC_DATE" => "01-01-2022" }
      .merge(address.transform_keys { |k| "PERM_#{k}" })
      .merge(address.transform_keys { |k| "CORRES_#{k}" })
      .merge(overrides.transform_keys(&:to_s))
  end

  def self.record_pid(details = personal_details, images: [default_image], related_persons: [])
    Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.PID_DATA do
        xml.PERSONAL_DETAILS { details.each { |tag, value| xml.send(tag, value) } }
        xml.IDENTITY_DETAILS do
          xml.IDENTITY do
            xml.SEQUENCE_NO "1"
            xml.IDENT_TYPE "E"
            xml.IDENT_NUM "xxxxxxxx8730"
            xml.IDVER_STATUS "02"
          end
        end
        xml.RELATED_PERSON_DETAILS do
          related_persons.each do |person|
            xml.RELATED_PERSON { person.each { |tag, value| xml.send(tag, value) } }
          end
        end
        xml.IMAGE_DETAILS do
          images.each do |image|
            xml.IMAGE { image.each { |tag, value| xml.send(tag, value) } }
          end
        end
      end
    end.doc.to_xml
  end

  def self.default_image
    { "SEQUENCE_NO" => "1", "IMAGE_TYPE" => "png", "IMAGE_CODE" => "02",
      "IMAGE_DATA" => Base64.strict_encode64(File.binread("public/img/logo_big.png")) }
  end

  def self.search_pid(records)
    Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.PID_DATA do
        records.each do |record|
          xml.SearchResponsePID { record.each { |tag, value| xml.send(tag, value) } }
        end
      end
    end.doc.to_xml
  end

  def self.otp_sent_text(mobile: "9820012345")
    "OTP has been sent to the registered mobile number XXXXXX#{mobile.last(4)}"
  end

  def self.resent_text(last4: "2345", left: 2)
    "OTP re-sent successfully to registered Mobile number XXXXXX#{last4}. Remaining attempts= #{left}"
  end

  def initialize
    @calls = []
    @cersai_key = CersaiCkycFixtures.key("cersai-test")
    @answers = {
      search: { pid: self.class.search_pid([self.class.search_record]) },
      request_otp: { error: self.class.otp_sent_text },
      validate_otp: { pid: self.class.record_pid },
      resend_otp: { error: self.class.resent_text },
      download_business: { pid: self.class.record_pid }
    }
  end

  def install
    Ckyc::Cersai::Registry.certificate_override = CersaiCkycFixtures.cert("cersai-test")
    WebMock.stub_request(:any, /ckycindia\.in/).to_return { |req| respond(req) }
    self
  end

  def answer(op, **spec, &block)
    @answers[op] = block || spec
  end

  def finds(*records)
    answer(:search, pid: self.class.search_pid(records))
  end

  def refuse(op, text, **)
    answer(op, error: text, **)
  end

  def refuse_all(text, **)
    @answers.each_key { |op| refuse(op, text, **) }
  end

  def calls_to(op)
    calls.select { |call| call.op == op }
  end

  def otp_requests
    calls_to(:request_otp).size + calls_to(:resend_otp).size
  end

  def respond(req)
    step = req.uri.path[PATH, 1]
    raise "CKYC 1.0 called an address outside the v1.3 documents: #{req.method.upcase} #{req.uri}" unless step && req.method == :post && HOSTS.include?(req.uri.host)

    body = req.body.to_s
    document = Ckyc::Cersai::XmlSignature.parse(body)
    pair = FUND_PAIRS.find { |name| Ckyc::Cersai::XmlSignature.verify(document, CersaiCkycFixtures.cert(name)) }
    pid = read_pid(document)
    op = operation(step, pid)
    fi_code = document.at_xpath("//HEADER/FI_CODE")&.text
    number = document.at_xpath("//HEADER/REQUEST_ID")&.text
    @calls << Call.new(url: "https://#{req.uri.host}#{req.uri.path}", host: req.uri.host, op:, fi_code:, number:, pid:, body:, pair:)

    return reply(step, fi_code, number, pair, { error: "Digital signature cannot be verified", unsigned: true }) unless pair
    return reply(step, fi_code, number, pair, { error: "PID Data Decoding error" }) unless pid

    spec = @answers.fetch(op)
    reply(step, fi_code, number, pair, spec.respond_to?(:call) ? spec.call(pid) : spec)
  end

  private

  def read_pid(document)
    plain = Ckyc::Cersai::Envelope.open(document.at_xpath("//CKYC_INQ/PID").text, document.at_xpath("//CKYC_INQ/SESSION_KEY").text, @cersai_key)
    Nokogiri::XML(plain).root.element_children.to_h { |node| [node.name, node.text] }
  rescue Ckyc::Cersai::Envelope::Unreadable
    nil
  end

  def operation(step, pid)
    case step
    when "verify" then :search
    when "download" then pid&.dig("AUTH_FACTOR_TYPE") == "01" ? :download_business : :request_otp
    else pid&.dig("OTP").to_s.empty? ? :resend_otp : :validate_otp
    end
  end

  def reply(step, fi_code, number, pair, spec)
    raise Net::ReadTimeout if spec[:timeout]
    return { status: spec[:status] || 200, body: spec[:raw].to_s } if spec.key?(:raw)

    document = answer_document(step, fi_code, number, pair, spec)
    unless spec[:unsigned]
      Ckyc::Cersai::XmlSignature.sign(document, spec[:wrong_signer] ? CersaiCkycFixtures.key("stray-test") : @cersai_key)
    end
    { status: 200, body: document.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML), headers: { "Content-Type" => "application/xml" } }
  end

  def answer_document(step, fi_code, number, pair, spec)
    recipient = CersaiCkycFixtures.cert(spec[:wrong_recipient] ? "stray-test" : (pair || "fund-test"))
    sealed = Ckyc::Cersai::Envelope.seal(spec[:pid], recipient) if spec[:pid]
    Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.send(step == "verify" ? "REQ_ROOT" : "CKYC_DOWNLOAD_RESPONSE") do
        xml.HEADER do
          xml.FI_CODE fi_code
          xml.REQUEST_ID number
          xml.VERSION "1.3"
        end
        xml.CKYC_INQ do
          if sealed
            xml.SESSION_KEY sealed[:session_key]
            xml.PID sealed[:pid]
          else
            xml.ERROR spec[:error]
          end
        end
      end
    end.doc
  end
end

module CersaiCkycFakeWorld
  def cersai_ckyc
    @cersai_ckyc ||= CersaiCkycFake.new.install
  end

  def ckyc_test_signing_pair(pair = "fund-test")
    { signing_private_key: CersaiCkycFixtures.key_pem(pair), signing_cert_pem: CersaiCkycFixtures.cert_pem(pair) }
  end
end
World(CersaiCkycFakeWorld)

After do
  Ckyc::Cersai::Registry.certificate_override = nil
end
