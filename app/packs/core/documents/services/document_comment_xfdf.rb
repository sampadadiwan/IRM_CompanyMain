# Checks and cleans the XFDF of ONE review-comment annotation sent by the viewer, before it is stored
# (D7). The browser is untrusted: it could claim another author, send an annotation kind we do not
# store (a link, a stamp image), a huge payload or an XML entity. Only what this returns is ever
# stored or served to other readers.
#
#   result = DocumentCommentXfdf.call(xfdf: params[:xfdf], annotation_id: "a1b2", author_key: "u4512")
#   result.ok?           # => true
#   result.xfdf          # => cleaned XFDF, author rewritten to u4512
#   result.page_number   # => 4 (XFDF pages are 0-based)
#   result.in_reply_to   # => nil, or the Id of the comment a reply answers
#
# Worked examples E35, E43, X14-X18 - openspec/changes/pdf-viewer-enhancements/business-rules.md
class DocumentCommentXfdf
  MAX_BYTES = 20.kilobytes
  MAX_TEXT = 5000
  # Highlights, and sticky notes / replies (a reply is a <text> with inreplyto)
  ALLOWED_ELEMENTS = %w[highlight text].freeze
  # Formatting copies of the text and drawn appearances are not needed to show a comment, and
  # rich text is the one part WebViewer could render as markup (E43)
  STRIPPED_CHILDREN = %w[contents-richtext apparance].freeze
  XFDF_NS = "http://ns.adobe.com/xfdf/".freeze

  Result = Struct.new(:xfdf, :page_number, :in_reply_to, :error, keyword_init: true) do
    def ok?
      error.nil?
    end
  end

  def self.call(xfdf:, annotation_id:, author_key:)
    new(xfdf.to_s, annotation_id.to_s, author_key).call
  end

  def initialize(xfdf, annotation_id, author_key)
    @xfdf = xfdf
    @annotation_id = annotation_id
    @author_key = author_key
  end

  def call
    # 1. Size, before parsing anything (X17)
    return failure("This comment is too large.") if @xfdf.bytesize > MAX_BYTES

    # 2. Parse strictly: no DTD loading, no entity expansion, no network (X18)
    doc = parse
    # A DOCTYPE is never part of WebViewer's XFDF; refusing it rules out entity tricks entirely
    return failure("This comment could not be read.") if doc.nil? || doc.internal_subset

    # 3. Exactly one annotation under <annots> (X15)
    annots = doc.xpath("//*[local-name()='annots']/*")
    return failure("This comment could not be read.") unless annots.size == 1

    annot = annots.first
    # 4. Only highlights and notes / replies are stored (X14)
    return failure("This kind of comment is not supported.") unless ALLOWED_ELEMENTS.include?(annot.name)
    # 5. It is the annotation the request names (X15)
    return failure("This comment could not be read.") unless annot["name"].present? && annot["name"] == @annotation_id

    # 6. On a real page (XFDF pages start at 0)
    page = Integer(annot["page"], exception: false)
    return failure("This comment could not be read.") if page.nil? || page.negative?

    # 7. Text length (E35)
    text = annot.at_xpath("./*[local-name()='contents']")&.text.to_s
    return failure("Comments can be at most #{ActiveSupport::NumberHelper.number_to_delimited(MAX_TEXT)} characters.") if text.length > MAX_TEXT

    # 8. Clean: the author is always the signed-in user (X16); drop rich text and appearances
    annot["title"] = @author_key
    annot.xpath("./*").each { |child| child.remove if STRIPPED_CHILDREN.include?(child.name) }

    Result.new(xfdf: wrap(annot), page_number: page + 1, in_reply_to: annot["inreplyto"].presence)
  end

  private

  # Nokogiri's defaults already refuse network access and do not substitute entities; NONET and
  # no DTDLOAD are stated explicitly, and any parse error rejects the comment.
  def parse
    Nokogiri::XML(@xfdf) do |config|
      config.strict.nonet
    end
  rescue Nokogiri::XML::SyntaxError
    nil
  end

  # A minimal XFDF document holding just this annotation, as the viewer's importAnnotations expects
  def wrap(annot)
    builder = Nokogiri::XML::Builder.new(encoding: "UTF-8") do |xml|
      xml.xfdf(xmlns: XFDF_NS, "xml:space" => "preserve") do
        xml.annots
      end
    end
    out = builder.doc
    out.at_xpath("//*[local-name()='annots']").add_child(annot.dup)
    # No pretty-printing: the document is xml:space="preserve", so added indentation would be content
    out.to_xml(save_with: Nokogiri::XML::Node::SaveOptions::AS_XML)
  end

  def failure(message)
    Result.new(error: message)
  end
end
