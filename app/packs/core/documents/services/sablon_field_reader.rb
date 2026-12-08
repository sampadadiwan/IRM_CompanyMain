# Reads a Word (.docx) template the way the merge engine (Sablon 0.4.3) reads it, and hands the Template
# Check rules (SablonTemplateCheck) and the record check (TemplateRecordCheck) everything they need:
#
# - every merge field Sablon will process (its expression, part, paragraph, table row, the text just
#   before it) - found with Sablon's own field classes and KEY_PATTERN, so "is this a field?" has the
#   same answer here as at generation time (design D1);
# - every MERGEFIELD instruction Sablon will NOT read (rule 4: a space/quote in the name, no
#   \* MERGEFORMAT switch);
# - text typed as «...» outside any field (rule 5);
# - each paragraph's text outside fields, and the document's words outside fields (the automatic fix's
#   word gate, design D6).
#
# Only the parts Sablon processes are read: word/document.xml, word/header*.xml, word/footer*.xml.
# Design: add-sablon-template-check, card ②. Worked examples E9–E24 (business-rules.md § 2).
class SablonFieldReader
  W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
  NS = { "w" => W_NS }.freeze

  # Parts Sablon merges (Sablon::Processor::Document runs on the body, headers and footers)
  PART_PATTERN = %r{\Aword/(document|header\d*|footer\d*)\.xml\z}

  # A larger file is reported as unreadable rather than parsed (E7; design Security item 7)
  MAX_BYTES = 25 * 1024 * 1024

  # Up to this many characters of the text before a field are kept as its "where"
  WHERE_LENGTH = 60

  # Raised when the file is not a Word document we can read (X1, X3) or is too large (E7)
  class Unreadable < StandardError; end

  # One merge field. `nodes` are the XML nodes making up the field (the fixer edits them); `valid` is
  # false for a MERGEFIELD instruction Sablon ignores (rule 4).
  Field = Struct.new(:expression, :instruction, :valid, :simple, :nodes, :part, :paragraph, :row, :order,
                     :where, keyword_init: true) do
    # The text a person would recognise: the expression, else the raw instruction
    def label
      expression || instruction.to_s.strip.sub(/\AMERGEFIELD\s+/, "")
    end
  end

  # One paragraph: its node, its table row (if any), its text outside fields and the fields in it
  Paragraph = Struct.new(:node, :part, :row, :text, :fields, :index, keyword_init: true)

  # Text typed as «...» outside any field. `text_node` is set only when the whole «...» sits in one
  # <w:t>, which is what the fixer needs to replace it (rule 5).
  Literal = Struct.new(:text, :inner, :part, :paragraph, :text_node, :where, :order, keyword_init: true)

  attr_reader :parts, :fields, :invalid_fields, :literals, :paragraphs

  # Opens a .docx (a path, or an IO such as a Tempfile) and reads it
  def self.call(io_or_path)
    new(open_parts(io_or_path))
  end

  # Returns { part name => Nokogiri document } for the parts Sablon merges. Raises Unreadable for a
  # file that is too large, not a zip, or has no word/document.xml.
  def self.open_parts(io_or_path)
    # A path is read from disk; an IO is read into memory
    bytes = io_or_path.is_a?(String) || io_or_path.is_a?(Pathname) ? File.binread(io_or_path.to_s) : io_or_path.read
    raise Unreadable, "too large to check (over 25 MB)" if bytes.bytesize > MAX_BYTES

    parts = {}
    # Zip entries are read by name only - never extracted to a path taken from the file (Security item 7)
    Zip::File.open_buffer(StringIO.new(bytes)) do |zip|
      zip.entries.map(&:name).grep(PART_PATTERN).sort_by { |name| part_sort_key(name) }.each do |name|
        parts[name] = Nokogiri::XML(zip.read(name))
      end
    end
    raise Unreadable, "The file is not a readable Word document" unless parts.key?("word/document.xml")

    parts
  rescue Zip::Error, ArgumentError, EOFError
    # X1 — a text file renamed .docx; X3 — a zip with no document body
    raise Unreadable, "The file is not a readable Word document"
  end

  # The body first, then headers, then footers - the order a person reads the problems in
  def self.part_sort_key(name)
    rank = if name == "word/document.xml" then 0
           elsif name.include?("header") then 1
           else 2
           end
    [rank, name]
  end

  # `parts` = { part name => Nokogiri document }; the fixer passes documents it is editing
  def initialize(parts)
    @parts = parts
    @fields = []
    @invalid_fields = []
    @literals = []
    @paragraphs = []
    @paragraph_by_node = {}
    @order = 0
    parts.each { |name, xml| scan_part(name, xml) }
    find_literals
  end

  # Value and block fields Sablon will process, in document order
  def valid_fields
    @fields
  end

  # Every word outside merge fields (and outside typed «...» text), in document order. The automatic fix
  # is accepted only if this list is the same before and after (design D6, X9).
  def words_outside_fields
    @paragraphs.flat_map { |para| self.class.words(para.text) }
  end

  # The words of one piece of text, with typed «...» tokens left out (rule 5 turns those into fields)
  def self.words(text)
    text.to_s.gsub(/«[^«»]*»/, " ").split(/\s+/).reject(&:empty?)
  end

  # The Paragraph for a <w:p> node
  def paragraph_for(node)
    @paragraph_by_node[node]
  end

  private

  # One pass over a part in document order: paragraphs' outside text, and every field's position
  def scan_part(name, xml)
    # Text inside a simple field (<w:fldSimple>) is the field's display text, not document text
    simple_text = xml.xpath("//w:fldSimple//w:t", NS).to_set
    # Depth of open complex fields: text while > 0 belongs to a field
    depth = 0

    # XPath union returns nodes in document order
    xml.xpath("//w:p | //w:fldChar | //w:t | //w:tab | //w:br | //w:cr | //w:fldSimple", NS).each do |node|
      case node.name
      when "p"
        # A paragraph starts: register it (its text fills in as its runs are visited)
        register_paragraph(name, node)
      when "fldChar"
        case node["w:fldCharType"]
        when "begin"
          add_complex_field(name, node)
          depth += 1
        when "end"
          depth -= 1 if depth.positive?
        end
      when "fldSimple"
        add_simple_field(name, node)
      when "t"
        # Text outside every field is document text
        next if depth.positive? || simple_text.include?(node)

        paragraph_of(node)&.text&.<<(node.content)
      else
        # Tabs and breaks separate words
        paragraph_of(node)&.text&.<<(" ") unless depth.positive?
      end
    end
  end

  def register_paragraph(part, node)
    row = node.ancestors.find { |a| a.name == "tr" }
    para = Paragraph.new(node:, part:, row:, text: +"", fields: [], index: @paragraphs.size)
    @paragraphs << para
    @paragraph_by_node[node] = para
  end

  # The nearest enclosing paragraph of a node
  def paragraph_of(node)
    p_node = node.ancestors.find { |a| a.name == "p" }
    p_node && @paragraph_by_node[p_node]
  end

  # A complex field (begin … end): built exactly as Sablon's MailMerge#build_complex_field does - the
  # begin run and its following siblings up to the one holding the end marker - then asked Sablon's own
  # ComplexField#valid? / #expression.
  def add_complex_field(part, begin_node)
    run = begin_node.parent
    nodes = [run]
    current = run
    # Walk siblings until one holds the end marker (Sablon skips a field with no end)
    while current && current.xpath(".//w:fldChar[@w:fldCharType='end']", NS).empty?
      current = current.next_element
      nodes << current
    end
    return unless nodes.last

    sablon_field = Sablon::Parser::MailMerge::ComplexField.new(nodes)
    add_field(part, begin_node, sablon_field, own_instruction(nodes), nodes, simple: false)
  end

  # The field's own code - its instrText before its own "separate", leaving out any field nested in it
  # (Sablon joins them all, which is why it skips an outer field holding another field)
  def own_instruction(nodes)
    depth = 0
    text = +""
    nodes.each do |node|
      node.xpath(".//w:fldChar | .//w:instrText", NS).each do |n|
        if n.name == "instrText"
          text << n.content if depth == 1
        elsif n["w:fldCharType"] == "begin"
          depth += 1
        elsif n["w:fldCharType"] == "separate" && depth == 1
          return text
        elsif n["w:fldCharType"] == "end"
          depth -= 1
        end
      end
    end
    text
  end

  # A simple field (<w:fldSimple w:instr="...">)
  def add_simple_field(part, node)
    sablon_field = Sablon::Parser::MailMerge::SimpleField.new(node)
    add_field(part, node, sablon_field, node["w:instr"].to_s, [node], simple: true)
  end

  # Records a field Sablon will process, or a MERGEFIELD whose own code it cannot read (rule 4: a space
  # or quote in the name, no \* MERGEFORMAT switch). A field Sablon skips only for its structure - no
  # shown text, or another field nested in its result - prints what Word shows and is not a problem.
  # Other Word fields (PAGE, TOC, REF, …) are not merge fields and are left alone.
  def add_field(part, anchor, sablon_field, instruction, nodes, simple:)
    valid = sablon_field.valid?
    return unless valid || instruction.match?(/\A\s*MERGEFIELD\b/)
    return if !valid && instruction.match?(Sablon::Parser::MailMerge::MergeField::KEY_PATTERN)

    para = paragraph_of(anchor)
    field = Field.new(expression: (sablon_field.expression if valid), instruction:, valid: valid ? true : false,
                      simple:, nodes:, part:, paragraph: para, row: para&.row, order: (@order += 1),
                      where: where_for(part, para))
    para&.fields&.<<(field)
    (valid ? @fields : @invalid_fields) << field
  end

  # "Where" a field is: the paragraph's text before it, else the end of the previous paragraph with text.
  # Header and footer fields say so (E23).
  def where_for(part, para)
    text = para&.text.to_s.strip
    if text.empty?
      previous = @paragraphs[0...(para&.index || @paragraphs.size)].rfind { |p| p.part == part && p.text.strip.present? }
      text = previous&.text.to_s.strip
    end
    text = "…#{text[-WHERE_LENGTH..]}" if text.length > WHERE_LENGTH
    prefix = { "header" => "Header: ", "footer" => "Footer: " }.find { |k, _| part.include?(k) }&.last
    "#{prefix}#{text.presence || '(start of the document)'}"
  end

  # Text typed as «...» outside every field (rule 5). Found per paragraph so a «...» split across runs is
  # still reported; only one held in a single <w:t> can be fixed automatically.
  def find_literals
    @paragraphs.each do |para|
      para.text.scan(/«([^«»]+)»/).flatten.each do |inner|
        token = "«#{inner}»"
        text_node = para.node.xpath(".//w:t", NS).find { |t| t.content.include?(token) && outside_field?(t) }
        @literals << Literal.new(text: token, inner:, part: para.part, paragraph: para, text_node:,
                                 where: where_for(para.part, para), order: (@order += 1))
      end
    end
  end

  # A <w:t> is outside a field when it is not inside a fldSimple and not between a begin and an end
  def outside_field?(text_node)
    return false if text_node.ancestors.any? { |a| a.name == "fldSimple" }

    run = text_node.ancestors.find { |a| a.name == "r" }
    depth = 0
    # Count the field markers before this run in its paragraph
    run&.parent&.element_children&.each do |sibling|
      break if sibling == run

      sibling.xpath(".//w:fldChar", NS).each do |fc|
        depth += 1 if fc["w:fldCharType"] == "begin"
        depth -= 1 if fc["w:fldCharType"] == "end"
      end
    end
    depth <= 0
  end
end
