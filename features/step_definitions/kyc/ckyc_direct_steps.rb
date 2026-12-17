module CkycDirectSealingSteps
  def cersai_search_request(pan, pair)
    Ckyc::Cersai::Request.build(operation: :search, fi_code: "IN13819", number: "00000001", pid: { pan: },
                                signing_key: CersaiCkycFixtures.key(pair), cersai_cert: CersaiCkycFixtures.cert("cersai-test"))
  end

  def post_to_cersai(xml)
    url = URI("https://www.ckycindia.in/Search/ckycverificationservice/verify")
    @cersai_answer = Net::HTTP.post(url, xml, "Content-Type" => "application/xml").body
  end
end
World(CkycDirectSealingSteps)

Given('CERSAI is faked') do
  cersai_ckyc
end

Given('the server clock reads {string}') do |time|
  travel_to Time.zone.parse(time)
end

When('the fixed CERSAI search request is signed with the key {string}') do |pair|
  document = Ckyc::Cersai::XmlSignature.parse(File.read(CersaiCkycFixtures::DIR.join("search_request.xml")))
  @signed_request = Ckyc::Cersai::XmlSignature.sign(document, CersaiCkycFixtures.key(pair)).to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
end

Then('its signature value is the one xmlsec1 produced') do
  value = ->(xml) { Nokogiri::XML(xml).at_xpath("//*[local-name()='SignatureValue']").text.gsub(/\s/, "") }
  expect(value.call(@signed_request)).to eq(value.call(File.read(CersaiCkycFixtures::DIR.join("search_request.signed.xml"))))
end

Then('the signed request verifies with the certificate {string}') do |pair|
  expect(Ckyc::Cersai::XmlSignature.verify(Ckyc::Cersai::XmlSignature.parse(@signed_request), CersaiCkycFixtures.cert(pair))).to be(true)
end

When('a sealed search for PAN {string} signed with {string} is posted to CERSAI') do |pan, pair|
  post_to_cersai(cersai_search_request(pan, pair))
end

When('a sealed search is signed with {string}, changed by one space and posted to CERSAI') do |pair|
  post_to_cersai(cersai_search_request("ABCDE1234F", pair).sub("</HEADER>", " </HEADER>"))
end

Then('CERSAI verified the request with the certificate {string}') do |pair|
  expect(cersai_ckyc.calls.last.pair).to eq(pair)
end

Then("CERSAI's answer carries a record") do
  expect(Nokogiri::XML(@cersai_answer).at_xpath("//CKYC_INQ/PID")&.text).to be_present
end

Then('CERSAI answers {string}') do |text|
  expect(Nokogiri::XML(@cersai_answer).at_xpath("//CKYC_INQ/ERROR")&.text).to eq(text)
end

Then('CERSAI read the PAN {string} from the sealed details') do |pan|
  expect(cersai_ckyc.calls.last.pid["ID_NO"]).to eq(pan)
end

Then('CERSAI read the request time {string} from the sealed details') do |time|
  expect(cersai_ckyc.calls.last.pid["DATE_TIME"]).to eq(time)
end

Then('the posted request does not contain {string}') do |text|
  expect(cersai_ckyc.calls.last.body).not_to include(text)
end

When("CERSAI's answer is read with the key {string}") do |pair|
  @cersai_result = Ckyc::Cersai::Response.read(@cersai_answer, cersai_cert: CersaiCkycFixtures.cert("cersai-test"), private_key: CersaiCkycFixtures.key(pair))
end

Then('the answer is signed by CERSAI') do
  expect(@cersai_result.signed).to be(true)
end

Then('the opened answer holds the record {string}') do |reference_id|
  expect(@cersai_result.pid_doc.at_xpath("//CKYC_REFERENCE_ID").text).to eq(reference_id)
end

Then('the two requests carry different session keys and different sealed details') do
  bodies = cersai_ckyc.calls.map { |call| Nokogiri::XML(call.body) }
  %w[SESSION_KEY PID].each do |tag|
    values = bodies.map { |doc| doc.at_xpath("//CKYC_INQ/#{tag}").text }
    expect(values.uniq.size).to eq(2)
  end
end
