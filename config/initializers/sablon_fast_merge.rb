# Faster mail merge, same output.
#
# Sablon 0.4.4 repeats whole-document work while it fills a template, so an ILPA notice (500 fields) spent
# 9-14 s of CPU here:
#   1. MergeField#replace / #ancestors ask Nokogiri for `ancestors(".//w:p")`, which finds EVERY paragraph of
#      the document just to pick the one the field is in - once per field
#   2. every small search re-reads and re-registers all (~30) namespaces of the document
#   3. each row of a loop re-scans the whole document for empty table cells, though the final pass does it anyway
#   4. each loop scans the whole document for picture ids, even when its rows hold no picture
#
# Only HOW nodes are found changes: which fields are read, their values and the XML written are the same. The
# field values come from the same Statement#evaluate / TemplateDecorator code as before.
#
# SABLON_FAST_MERGE=0 (then a Sidekiq restart) switches back to the gem's own code.
# Applied only to the Sablon version it was compared against; on any other version the gem runs as shipped.
module SablonFastMerge
  SABLON_VERSION = "0.4.4".freeze
  # The two ancestor searches Sablon makes, and the element each one looks for
  ANCESTOR_NAMES = { ".//w:p" => "p", ".//w:tr" => "tr" }.freeze
  FIELD_NODES = ".//*[local-name()='fldSimple' or local-name()='fldChar']".freeze
  PICTURE_IDS = ".//*[local-name()='docPr' or local-name()='cNvPr']".freeze

  def self.enabled?
    ENV.fetch("SABLON_FAST_MERGE", "1") != "0"
  end

  # { "w" => uri } as the document's root declares it, worked out once per document. nil when switched off or
  # when the document has no w: prefix - callers then use the gem's own code.
  def self.namespace_for(node)
    return unless enabled?

    doc = node.document
    unless doc.instance_variable_defined?(:@sablon_fast_ns)
      uri = doc.root&.namespaces&.[]("xmlns:w")
      doc.instance_variable_set(:@sablon_fast_ns, uri && { "w" => uri })
    end
    doc.instance_variable_get(:@sablon_fast_ns)
  end

  # node.ancestors(selector).first, by walking up the parents. The topmost ancestor never matches: Nokogiri
  # searches BELOW it (".//"), so it is left out here too.
  def self.nearest_ancestor(node, selector)
    name = ANCESTOR_NAMES[selector]
    ns = name && namespace_for(node)
    return node.ancestors(selector).first unless ns

    current = node.parent
    while current && !current.document?
      parent = current.parent
      return current if parent && current.name == name && current.namespace&.href == ns["w"]

      current = parent
    end
    nil
  end

  # Shared by both kinds of field
  module MergeFieldPatch
    private

    def replace_field_display(node, content, env)
      return super unless SablonFastMerge.enabled?

      paragraph = SablonFastMerge.nearest_ancestor(node, ".//w:p")
      display_node = get_display_node(node)
      content.append_to(paragraph, display_node, env)
      display_node.remove
    end

    def get_display_node(node)
      ns = SablonFastMerge.namespace_for(node)
      ns ? node.at_xpath(".//w:t", ns) : super
    end
  end

  module ComplexFieldPatch
    # Same state as the gem's: @block_reference_count (MergeField#initialize), @nodes, @raw_expression
    def initialize(nodes)
      ns = SablonFastMerge.namespace_for(nodes.first)
      if ns
        @block_reference_count = 0
        @nodes = nodes
        @raw_expression = nodes.flat_map { |n| n.xpath(".//w:instrText", ns).map(&:content) }.join
      else
        super
      end
    end

    def remove_parent(selector)
      return super unless SablonFastMerge.enabled?

      remove_or_decrement_ref(SablonFastMerge.nearest_ancestor(@nodes.first, selector))
    end

    # Every caller takes .first (Processor::Document::Block.parent)
    def ancestors(*args)
      return super unless SablonFastMerge.enabled? && ANCESTOR_NAMES.key?(args.first)

      [SablonFastMerge.nearest_ancestor(@nodes.first, args.first)].compact
    end

    private

    def separate_node
      ns = SablonFastMerge.namespace_for(@nodes.first)
      return super unless ns

      @nodes.detect { |n| n.at_xpath(".//w:fldChar[@w:fldCharType='separate']", ns) }
    end
  end

  module SimpleFieldPatch
    def remove_parent(selector)
      return super unless SablonFastMerge.enabled?

      remove_or_decrement_ref(SablonFastMerge.nearest_ancestor(@node, selector))
    end

    def ancestors(*args)
      return super unless SablonFastMerge.enabled? && ANCESTOR_NAMES.key?(args.first)

      [SablonFastMerge.nearest_ancestor(@node, args.first)].compact
    end
  end

  module ParserPatch
    # One search for the field nodes instead of visiting every node of the document in Ruby
    def parse_fields(xml)
      return super unless SablonFastMerge.enabled?

      nodes = xml.xpath(FIELD_NODES, {}).to_a
      # The gem visits children before their parent, a search the other way round. That only shows when a
      # simple field holds other fields, so such a document keeps the gem's order.
      return super if nodes.any? { |n| n.name == "fldSimple" && n.at_xpath(FIELD_NODES, {}) }

      nodes.filter_map do |node|
        field = if node.name == "fldSimple"
                  Sablon::Parser::MailMerge::SimpleField.new(node)
                elsif node["w:fldCharType"] == "begin"
                  build_complex_field(node)
                end
        field if field&.valid?
      end
    end

    private

    # The runs from the field's begin mark to its end mark
    def build_complex_field(node)
      ns = SablonFastMerge.namespace_for(node)
      return super unless ns

      current = node.parent
      field_nodes = [current]
      while current && !current.at_xpath(".//w:fldChar[@w:fldCharType='end']", ns)
        current = current.next_element
        field_nodes << current
      end
      # nil last: no end mark, so not a field
      Sablon::Parser::MailMerge::ComplexField.new(field_nodes) if field_nodes.last
    end
  end

  module DocumentPatch
    private

    # Fill empty table cells once, when the whole part is done, not again for each loop row: the search always
    # covers the whole document, so the last pass finds every cell the earlier ones would have
    def cleanup(xml_node)
      return if SablonFastMerge.enabled? && !xml_node.document?

      super
    end
  end

  module LoopPatch
    private

    # Renumbering pictures needs the document's highest id; rows without a picture have nothing to renumber
    def update_unique_ids(env, content)
      return if SablonFastMerge.enabled? && content.none? { |node| node.at_xpath(PICTURE_IDS, {}) }

      super
    end
  end
end

# Sablon is a gem, loaded once by Bundler (never reloaded), so prepending at boot is enough
if Sablon::VERSION == SablonFastMerge::SABLON_VERSION
  Sablon::Parser::MailMerge::MergeField.prepend(SablonFastMerge::MergeFieldPatch)
  Sablon::Parser::MailMerge::ComplexField.prepend(SablonFastMerge::ComplexFieldPatch)
  Sablon::Parser::MailMerge::SimpleField.prepend(SablonFastMerge::SimpleFieldPatch)
  Sablon::Parser::MailMerge.prepend(SablonFastMerge::ParserPatch)
  Sablon::Processor::Document.prepend(SablonFastMerge::DocumentPatch)
  Sablon::Statement::Loop.prepend(SablonFastMerge::LoopPatch)
else
  Rails.logger.warn("[sablon] fast merge not applied: checked against Sablon #{SablonFastMerge::SABLON_VERSION}, running #{Sablon::VERSION}")
end
