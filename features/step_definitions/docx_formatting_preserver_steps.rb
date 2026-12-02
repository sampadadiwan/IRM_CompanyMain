# Steps for features/documents/docx_formatting_preserver.feature
# (openspec/changes/fix-docx-preserver-list-style/report.md#verification)
#
# Builds small Word files at runtime whose numbered list is shaped like the client's Consent template,
# runs the DOCX post-processor (or a whole commitment generation) on them, and reads the indents back.

module DocxFormattingPreserverSteps
  W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
  XML_HEAD = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'.freeze
  NUMBERING_CT = "application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml".freeze
  STYLES_CT = "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml".freeze
  DOCUMENT_CT = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml".freeze
  REL_NS = "http://schemas.openxmlformats.org/officeDocument/2006/relationships".freeze

  # One list level: w:lvl with an optional w:pPr/w:ind
  def dfp_level(ilvl, left: nil, hanging: nil)
    ind = left ? "<w:pPr><w:ind w:left=\"#{left}\" w:hanging=\"#{hanging}\"/></w:pPr>" : ""
    "<w:lvl w:ilvl=\"#{ilvl}\"><w:start w:val=\"1\"/><w:numFmt w:val=\"decimal\"/><w:lvlText w:val=\"%#{ilvl.to_i + 1})\"/>#{ind}</w:lvl>"
  end

  # The list the template's paragraphs use, by shape:
  #   :style_linked  - list 37 -> abstractNum 44 (numStyleLink <style>) -> style -> list 7 -> abstractNum 142 (the levels)
  #   :missing_style - list 37 -> abstractNum 44 (numStyleLink <style>), and no such style in the file
  #   :ordinary      - list 1 -> abstractNum 0, level 0 defined in place (with or without an indent)
  def dfp_list(shape, style: "ImportedStyle26", left: 720, hanging: 360)
    @dfp_style = style
    case shape
    when :style_linked
      @dfp_num_id = "37"
      @dfp_numbering = "<w:abstractNum w:abstractNumId=\"142\"><w:styleLink w:val=\"#{style}\"/>#{dfp_level(0, left:, hanging:)}</w:abstractNum>" \
                       "<w:abstractNum w:abstractNumId=\"44\"><w:numStyleLink w:val=\"#{style}\"/></w:abstractNum>" \
                       '<w:num w:numId="7"><w:abstractNumId w:val="142"/></w:num>' \
                       '<w:num w:numId="37"><w:abstractNumId w:val="44"/></w:num>'
      @dfp_styles = "<w:style w:type=\"numbering\" w:customStyle=\"1\" w:styleId=\"#{style}\"><w:name w:val=\"#{style}\"/>" \
                    '<w:pPr><w:numPr><w:numId w:val="7"/></w:numPr></w:pPr></w:style>'
    when :missing_style
      @dfp_num_id = "37"
      @dfp_numbering = "<w:abstractNum w:abstractNumId=\"44\"><w:numStyleLink w:val=\"#{style}\"/></w:abstractNum>" \
                       '<w:num w:numId="37"><w:abstractNumId w:val="44"/></w:num>'
      @dfp_styles = ""
    when :ordinary
      @dfp_num_id = "1"
      @dfp_numbering = "<w:abstractNum w:abstractNumId=\"0\">#{dfp_level(0, left:, hanging:)}</w:abstractNum>" \
                       '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
      @dfp_styles = ""
    end
    @dfp_paragraphs = []
  end

  # A numbered paragraph in that list, level 0, with the given direct indent attributes (none -> no w:ind)
  def dfp_paragraph(text, **ind)
    attrs = ind.map { |k, v| "w:#{k}=\"#{v}\"" }.join(" ")
    ind_xml = ind.empty? ? "" : "<w:ind #{attrs}/>"
    @dfp_paragraphs << "<w:p><w:pPr><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"#{@dfp_num_id}\"/></w:numPr>#{ind_xml}</w:pPr>" \
                       "<w:r><w:t>#{text}</w:t></w:r></w:p>"
  end

  # Writes the .docx (with the parts and relationships Word, Sablon and LibreOffice expect) and returns its path
  def dfp_write_docx
    @dfp_dir ||= Rails.root.join("tmp", "dfp", SecureRandom.hex(6)).to_s
    FileUtils.mkdir_p(@dfp_dir)
    path = File.join(@dfp_dir, "template.docx")
    entries = {
      "[Content_Types].xml" => "#{XML_HEAD}<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">" \
                               '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' \
                               '<Default Extension="xml" ContentType="application/xml"/>' \
                               "<Override PartName=\"/word/document.xml\" ContentType=\"#{DOCUMENT_CT}\"/>" \
                               "<Override PartName=\"/word/styles.xml\" ContentType=\"#{STYLES_CT}\"/>" \
                               "<Override PartName=\"/word/numbering.xml\" ContentType=\"#{NUMBERING_CT}\"/></Types>",
      "_rels/.rels" => "#{XML_HEAD}<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" \
                       "<Relationship Id=\"rId1\" Type=\"#{REL_NS}/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
      "word/_rels/document.xml.rels" => "#{XML_HEAD}<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" \
                                        "<Relationship Id=\"rId1\" Type=\"#{REL_NS}/styles\" Target=\"styles.xml\"/>" \
                                        "<Relationship Id=\"rId2\" Type=\"#{REL_NS}/numbering\" Target=\"numbering.xml\"/></Relationships>",
      "word/styles.xml" => "#{XML_HEAD}<w:styles xmlns:w=\"#{W_NS}\">#{@dfp_styles}</w:styles>",
      "word/numbering.xml" => "#{XML_HEAD}<w:numbering xmlns:w=\"#{W_NS}\">#{@dfp_numbering}</w:numbering>",
      "word/document.xml" => "#{XML_HEAD}<w:document xmlns:w=\"#{W_NS}\"><w:body>#{@dfp_paragraphs.join}</w:body></w:document>"
    }
    FileUtils.rm_f(path)
    Zip::OutputStream.open(path) do |zip|
      entries.each do |name, content|
        zip.put_next_entry(name)
        zip.write(content)
      end
    end
    @dfp_path = path
  end

  def dfp_xml(part)
    Zip::File.open(@dfp_path) { |zip| Nokogiri::XML(zip.read(part)) }
  end

  def dfp_ns
    { "w" => W_NS }
  end

  # [left, hanging] of a w:ind element (nil for a missing attribute), or nil when there is no w:ind
  def dfp_ind(ind)
    ind && [ind["w:left"], ind["w:hanging"]]
  end

  def dfp_paragraph_ind(text)
    para = dfp_xml("word/document.xml").xpath("//w:body/w:p", dfp_ns).find { |p| p.xpath(".//w:t", dfp_ns).map(&:text).join == text }
    raise "No paragraph #{text.inspect}" unless para

    dfp_ind(para.at_xpath("w:pPr/w:ind", dfp_ns))
  end

  def dfp_level_ind(abstract_id, ilvl)
    dfp_ind(dfp_xml("word/numbering.xml").at_xpath("//w:abstractNum[@w:abstractNumId='#{abstract_id}']/w:lvl[@w:ilvl='#{ilvl}']/w:pPr/w:ind", dfp_ns))
  end
end
World(DocxFormattingPreserverSteps)

# ── The Word template ────────────────────────────────────────────────────────

Given("a Word template whose list takes its levels from list style {string} with level 0 indented left {int} hanging {int}") do |style, left, hanging|
  dfp_list(:style_linked, style:, left:, hanging:)
end

Given("a Word template whose list takes its levels from list style {string} that is not in the file") do |style|
  dfp_list(:missing_style, style:)
end

Given("a Word template with an ordinary list whose level 0 is indented left {int} hanging {int}") do |left, hanging|
  dfp_list(:ordinary, left:, hanging:)
end

Given("a Word template with an ordinary list whose level 0 has no indent") do
  dfp_list(:ordinary, left: nil)
end

Given("the list has items {string} and {string} indented left {int} with no hanging") do |first, second, left|
  dfp_paragraph(first, left:)
  dfp_paragraph(second, left:)
end

Given("the list has an item {string} with no indent of its own") do |text|
  dfp_paragraph(text)
end

# ── Running it ───────────────────────────────────────────────────────────────

When("the formatting preserver runs on the Word template") do
  dfp_write_docx
  @dfp_error = nil
  DocxFormattingPreserver.apply!(@dfp_path)
rescue StandardError => e
  @dfp_error = e
end

Given("the fund has a {string} template {string} made from the Word template") do |tag, name|
  dfp_write_docx
  Document.create!(name:, owner_tag: tag, template: true, owner: @fund, entity_id: @fund.entity_id, user: @user,
                   folder: @fund.document_folder, file: File.new(@dfp_path, "r"))
end

# X1: the generator fails the way the Consent template did, before writing anything
Given("generating a commitment document raises {string}") do |message|
  allow(CapitalCommitmentDocGenerator).to receive(:new).and_raise(NoMethodError, message)
end

# Swap the Rails logger for one writing to a string; the After hook puts the original back
Given("the Rails log is captured") do
  @dfp_log = StringIO.new
  @dfp_saved_logger ||= Rails.logger
  Rails.logger = ActiveSupport::Logger.new(@dfp_log).tap { |l| l.level = :info }
end

# ── Results ──────────────────────────────────────────────────────────────────

Then("the formatting preserver finished without an error") do
  expect(@dfp_error).to be_nil, -> { "#{@dfp_error.class}: #{@dfp_error&.message}\n#{@dfp_error&.backtrace&.first(5)&.join("\n")}" }
end

Then("items {string} and {string} are still indented left {int} with no hanging") do |first, second, left|
  [first, second].each { |text| expect(dfp_paragraph_ind(text)).to eq([left.to_s, nil]) }
end

Then("item {string} is indented left {int} hanging {int}") do |text, left, hanging|
  expect(dfp_paragraph_ind(text)).to eq([left.to_s, hanging.to_s])
end

Then("level 0 of list definition {string} is indented left {int} hanging {int}") do |abstract_id, left, hanging|
  expect(dfp_level_ind(abstract_id, "0")).to eq([left.to_s, hanging.to_s])
end

Then("list definition {string} still has no levels of its own") do |abstract_id|
  expect(dfp_xml("word/numbering.xml").xpath("//w:abstractNum[@w:abstractNumId='#{abstract_id}']/w:lvl", dfp_ns)).to be_empty
end

Then("the generation reported no errors") do
  expect(@tkv_errors).to be_empty
end

Then("the generation reported an error containing {string}") do |text|
  expect(@tkv_errors).to include(a_string_including(text))
end

Then("the Rails log has an error line naming {string} with a backtrace") do |error_class|
  lines = @dfp_log.string.lines
  error_at = lines.index { |l| l.include?("[DocGenJob]") && l.include?(error_class) }
  expect(error_at).not_to be_nil, -> { "No [DocGenJob] #{error_class} line in:\n#{@dfp_log.string}" }
  expect(lines[error_at + 1].to_s).to match(/\.rb:\d+/)
end

After do
  Rails.logger = @dfp_saved_logger if @dfp_saved_logger
  FileUtils.rm_rf(@dfp_dir) if @dfp_dir
end
