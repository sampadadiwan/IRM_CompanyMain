# Builds small Word (.docx) templates for the Template Check features and QA
# (openspec/changes/add-sablon-template-check, lld Test Plumbing). Lives under test/fixtures, not
# features/, so Cucumber does not load it into every worker (it is required by the step file).
#
# Each line is one paragraph:
#   "Dear {=capital_commitment.investor_name},"     text with a merge field (Word's complex field)
#   "{simple:=fund.name}"                             a simple field (<w:fldSimple>)
#   "{raw:MERGEFIELD Qty_in_words}"                   a field with exactly this code (rule 4)
#   "{split:=x:if}"                                   a field whose code spans three runs (E41)
#   "Name: «=fund.name»"                              typed «…» text, not a field (rule 5)
#   "header: Page {=x:if}"                            a paragraph in the page header
#   "num: Date: {x:endIf}"                            a numbered paragraph
#   "row: Total | {rows:each(r)}"                     a table row (consecutive rows form one table)
module DocxTemplateBuilder
  W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
  R = "http://schemas.openxmlformats.org/officeDocument/2006/relationships".freeze

  module_function

  # Writes the .docx to `path` and returns the path
  def write(path, lines)
    body = []
    header = []
    numbered = false
    table_rows = []
    flush_table = lambda do
      body << "<w:tbl><w:tblPr><w:tblW w:w=\"0\" w:type=\"auto\"/></w:tblPr>#{table_rows.join}</w:tbl>" if table_rows.any?
      table_rows = []
    end

    lines.each do |line|
      if line.start_with?("row: ")
        cells = line.delete_prefix("row: ").split(" | ")
        table_rows << "<w:tr>#{cells.map { |c| "<w:tc><w:tcPr><w:tcW w:w=\"3000\" w:type=\"dxa\"/></w:tcPr>#{paragraph(c)}</w:tc>" }.join}</w:tr>"
        next
      end
      flush_table.call
      if line.start_with?("header: ")
        header << paragraph(line.delete_prefix("header: "))
      elsif line.start_with?("num: ")
        numbered = true
        body << paragraph(line.delete_prefix("num: "), numbered: true)
      else
        body << paragraph(line)
      end
    end
    flush_table.call

    entries = {
      "[Content_Types].xml" => content_types(header.any?, numbered),
      "_rels/.rels" => %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="#{R}/officeDocument" Target="word/document.xml"/></Relationships>),
      "word/_rels/document.xml.rels" => document_rels(header.any?, numbered),
      "word/document.xml" => document_xml(body, header.any?)
    }
    entries["word/header1.xml"] = %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:hdr xmlns:w="#{W}" xmlns:r="#{R}">#{header.join}</w:hdr>) if header.any?
    entries["word/numbering.xml"] = numbering_xml if numbered

    FileUtils.mkdir_p(File.dirname(path))
    Zip::OutputStream.open(path) do |zip|
      entries.each do |name, content|
        zip.put_next_entry(name)
        zip.write(content)
      end
    end
    path
  end

  # One <w:p>: text runs, fields and typed «…» text
  def paragraph(text, numbered: false)
    ppr = numbered ? '<w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr></w:pPr>' : ""
    runs = text.split(/(\{[^{}]+\})/).reject(&:empty?).map do |piece|
      piece.start_with?("{") && piece.end_with?("}") ? field(piece[1..-2]) : text_run(piece)
    end
    "<w:p>#{ppr}#{runs.join}</w:p>"
  end

  def text_run(text)
    %(<w:r><w:t xml:space="preserve">#{CGI.escapeHTML(text)}</w:t></w:r>)
  end

  # A merge field, in one of the forms above
  def field(spec)
    if spec.start_with?("simple:")
      expr = spec.delete_prefix("simple:")
      return %(<w:fldSimple w:instr=" MERGEFIELD #{CGI.escapeHTML(expr)} \\* MERGEFORMAT ">#{text_run("«#{expr}»")}</w:fldSimple>)
    end

    if spec.start_with?("raw:")
      code = spec.delete_prefix("raw:")
      instr = [code]
      shown = code.sub(/\AMERGEFIELD\s+/, "").delete('"')
    elsif spec.start_with?("split:")
      expr = spec.delete_prefix("split:")
      instr = [" MERGEFIELD ", expr, " \\* MERGEFORMAT "]
      shown = expr
    else
      instr = [" MERGEFIELD #{spec} \\* MERGEFORMAT "]
      shown = spec
    end
    instr_runs = instr.map { |part| %(<w:r><w:instrText xml:space="preserve">#{CGI.escapeHTML(part)}</w:instrText></w:r>) }.join
    %(<w:r><w:fldChar w:fldCharType="begin"/></w:r>#{instr_runs}<w:r><w:fldChar w:fldCharType="separate"/></w:r>) \
      "#{text_run("«#{shown}»")}<w:r><w:fldChar w:fldCharType=\"end\"/></w:r>"
  end

  def document_xml(body, header)
    header_ref = header ? '<w:headerReference w:type="default" r:id="rId10"/>' : ""
    %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="#{W}" xmlns:r="#{R}"><w:body>#{body.join}<w:sectPr>#{header_ref}<w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="708" w:footer="708" w:gutter="0"/></w:sectPr></w:body></w:document>)
  end

  def content_types(header, numbered)
    overrides = [%(<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>)]
    overrides << %(<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>) if header
    overrides << %(<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>) if numbered
    %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>#{overrides.join}</Types>)
  end

  def document_rels(header, numbered)
    rels = []
    rels << %(<Relationship Id="rId10" Type="#{R}/header" Target="header1.xml"/>) if header
    rels << %(<Relationship Id="rId11" Type="#{R}/numbering" Target="numbering.xml"/>) if numbered
    %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">#{rels.join}</Relationships>)
  end

  def numbering_xml
    %(<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:numbering xmlns:w="#{W}"><w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/></w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>)
  end
end
