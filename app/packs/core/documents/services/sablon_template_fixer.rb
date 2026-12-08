# The automatic template fix: applies the Template Check's automatically fixable problems to a COPY of a
# Word template and returns the fixed file - never touching the source path, never saving anything (the
# Support Assistant's fix tool saves, design D10). Rule-based, so the same file always gets the same fix.
#
# Operations, in order (keyword fixes first so the pairing seen by the line splits is the corrected one):
# - rules 1–4: rewrite the field's instruction (drop the "=", correct the keyword, add "=", add the
#   \* MERGEFORMAT switch) and its display text;
# - rule 5: replace typed «…» text with a real merge field (DocxFieldBuilder);
# - rules 9–10: split a control paragraph so each block field sits on a line of its own.
#
# The words never change (design D6): each line split is undone if it changes the document's words
# outside fields (X9), and the whole fix is refused if the words differ at the end (backstop).
# Design: add-sablon-template-check, card ⑥. Worked examples H9, H10, E35–E42, X9 (business-rules § 4).
class SablonTemplateFixer
  NS = SablonFieldReader::NS

  # changes: what was done, one line each; skipped: fixable problems left alone, with why;
  # remaining: problems the re-check still finds (they need a person); fixed_path: the fixed copy
  FixResult = Struct.new(:changes, :skipped, :remaining, :problems_before, :words_before, :words_after,
                         :accepted, :fixed_path, keyword_init: true) do
    def accepted?
      accepted
    end

    # How many problems the fix removed
    def fixed_count
      problems_before - remaining.size
    end
  end

  # Fixes the .docx at `path`; the fixed copy is written to `output_path`. With no `output_path` it goes to a
  # temp folder that exists only while the block runs: the result is yielded, the folder removed, and the
  # block's value returned (no template copy is left behind in /tmp).
  def self.call(path, output_path: nil, &block)
    return new(path, output_path).call if output_path
    raise ArgumentError, "give an output_path or a block" unless block

    Dir.mktmpdir("template-fix-") { |dir| yield new(path, File.join(dir, File.basename(path.to_s))).call }
  end

  def initialize(path, output_path)
    @path = path.to_s
    @output_path = output_path
    @changes = []
    @skipped = []
  end

  def call
    # The file as it is now: parsed parts, words, problems
    @parts = SablonFieldReader.open_parts(@path)
    reading = SablonFieldReader.new(@parts)
    words_before = reading.words_outside_fields
    problems = SablonTemplateCheck.call(reading).problems

    # Rules 1–4 per field, then rule 5 (H9, H10, E41, E42)
    fix_field_instructions(problems.select { |p| p.auto_fixable? && p.rule.in?([1, 2, 3, 4]) })
    literals = problems.select { |p| p.auto_fixable? && p.rule == 5 }.map { |p| p.locator[:literal] }
    literals.each { |literal| fix_literal(literal, literals) }

    # Rules 9–10 on the corrected fields - re-read so pairing sees the corrected keywords (E36)
    after_fields = SablonTemplateCheck.call(SablonFieldReader.new(@parts)).problems
    split_lines(after_fields.select { |p| p.auto_fixable? && p.rule.in?([9, 10]) })

    # Final word gate (backstop): any difference refuses the whole fix
    words_after = SablonFieldReader.new(@parts).words_outside_fields
    accepted = words_after == words_before
    write_copy if accepted

    # What a person still has to fix (E37–E39, E50)
    remaining = accepted ? SablonTemplateCheck.call_file(@output_path).problems : problems
    FixResult.new(changes: accepted ? @changes : [], skipped: @skipped, remaining:, problems_before: problems.size,
                  words_before: words_before.size, words_after: words_after.size, accepted:,
                  fixed_path: (@output_path if accepted))
  end

  private

  # One change per field, whichever of rules 1–4 it broke
  def fix_field_instructions(problems)
    problems.group_by { |p| p.locator[:field] }.each do |field, field_problems|
      new_expression = field_problems.last.locator[:expression]
      next if new_expression.blank?

      old = field.label
      rewrite_instruction(field, new_expression)
      @changes << change_text(field_problems.map(&:rule).uniq, old, new_expression)
    end
  end

  def change_text(rules, old, new_expression)
    return "Deleted the \"=\" at the start of «#{old}»" if rules == [1]
    return "Added \"=\" at the start of «#{old}»" if rules == [3]
    return "Re-inserted «#{new_expression}» as a merge field" if rules == [4]

    "Changed «#{old}» to «#{new_expression}»"
  end

  # Rewrites a field's instruction and the text Word shows for it
  def rewrite_instruction(field, expression)
    instruction = DocxFieldBuilder.instruction(expression)
    if field.simple
      field.nodes.first["w:instr"] = instruction
    else
      # E41 — the code may span several instrText runs: the first holds it all, the rest go
      instr_texts = field.nodes.flat_map { |n| n.xpath(".//w:instrText", NS).to_a }
      instr_texts.first.content = instruction
      instr_texts.drop(1).each do |node|
        run = node.parent
        node.remove
        run.remove if run.name == "r" && run.element_children.all? { |c| c.name == "rPr" }
      end
    end
    set_display_text(field, "«#{expression}»")
  end

  # The field's shown text (after "separate", or inside fldSimple): the first <w:t> gets it, others empty
  def set_display_text(field, text)
    texts = if field.simple
              field.nodes.first.xpath(".//w:t", NS).to_a
            else
              separate = field.nodes.index { |n| n.at_xpath(".//w:fldChar[@w:fldCharType='separate']", NS) }
              separate ? field.nodes[(separate + 1)..].flat_map { |n| n.xpath(".//w:t", NS).to_a } : []
            end
    return if texts.empty?

    texts.first.content = text
    texts.drop(1).each { |t| t.content = "" }
  end

  # Rule 5 — the run holding «name» becomes: text before / a real field / text after (E16)
  # `literals` are all the typed «…» being fixed: those typed in the same <w:t> as this one move to the copy
  # of its text that now holds them (two in one run, or the same one twice)
  def fix_literal(literal, literals = [literal])
    text_node = literal.text_node
    run = text_node&.ancestors&.find { |a| a.name == "r" }
    return @skipped << "«#{literal.inner}» could not be fixed safely" unless run&.parent

    before, after = text_node.content.split(literal.text, 2)
    expression = SablonTemplateCheck.corrected_expression(literal.inner)
    rpr = run.at_xpath("w:rPr", NS)
    # The pieces replace the run, in order
    pieces = []
    text_pieces = [before, after].compact_blank.map { |text| text_run(run, text) }
    pieces << text_pieces.first if before.present?
    pieces.concat(DocxFieldBuilder.runs(run.document, expression, run_properties: rpr))
    pieces << text_pieces.last if after.present?
    pieces.each { |piece| run.add_previous_sibling(piece) }
    run.remove
    # The other «…» of the same <w:t> now sit in one of the plain-text copies (never in the new field)
    (literals - [literal]).select { |other| other.text_node == text_node }.each do |other|
      other.text_node = text_pieces.filter_map { |piece| piece.at_xpath("w:t", NS) }.find { |t| t.content.include?(other.text) }
    end
    @changes << "Turned the typed text #{literal.text} into a merge field «#{expression}»"
  end

  # A copy of `run` holding just `text`
  def text_run(run, text)
    copy = run.dup
    copy.xpath("w:t", NS).each_with_index { |t, i| i.zero? ? (t.content = text) : t.remove }
    copy.at_xpath("w:t", NS)&.set_attribute("xml:space", "preserve")
    copy
  end

  # Rules 9–10 — one split per control line (a line can carry both problems)
  def split_lines(problems)
    problems.group_by { |p| p.locator[:line] }.each do |line, line_problems|
      control_fields = line_problems.flat_map { |p| p.locator[:control_fields] }.uniq
      split_line(line, control_fields)
    end
  end

  # Splits paragraph `line` into: text before / each block field / text after - each a paragraph of its
  # own with the original paragraph properties (field paragraphs without numbering: the engine deletes
  # them, E35). Text on a line belongs to the section whose field is there: a start field moves to the
  # front of the line, an end field to its back, unless another section's field is between (E36).
  def split_line(line, control_fields)
    label = line_label(line)
    # E39 is a table row (not offered); a field inside a hyperlink, tracked change or content control
    # is left for a person
    return @skipped << "The line \"#{label}\" could not be fixed safely: a field there is inside a link or tracked change" unless control_fields.all? { |f| f.nodes.first.parent == line }

    words_before = SablonFieldReader.new(@parts).words_outside_fields
    segments = ordered_segments(line, control_fields)
    new_paragraphs = build_paragraphs(line, segments)
    new_paragraphs.each { |p| line.add_previous_sibling(p) }
    line.unlink

    # X9 — the split must not change any word (e.g. "Place:«a:endIf»Mumbai" would become two words)
    if SablonFieldReader.new(@parts).words_outside_fields == words_before
      @changes << "Split the line \"#{label}\" so #{control_fields.map { |f| "«#{f.expression}»" }.join(', ')} " \
                  "#{control_fields.one? ? 'sits on a line of its own' : 'each sit on a line of their own'}"
    else
      new_paragraphs.first.add_previous_sibling(line)
      new_paragraphs.each(&:unlink)
      @skipped << "The line \"#{label}\" could not be fixed safely: splitting it would change the words"
    end
  end

  # The line's children grouped into text runs and block fields, in the order they should be written
  def ordered_segments(line, control_fields)
    field_of = {}
    control_fields.each { |f| f.nodes.each { |n| field_of[n] = f } }

    # Consecutive children of the same kind form one segment
    segments = []
    line.element_children.reject { |c| c.name == "pPr" }.each do |child|
      field = field_of[child]
      last = segments.last
      if last && last[:field] == field && (field || last[:type] == :text)
        last[:nodes] << child
      else
        segments << { type: field ? :field : :text, field:, nodes: [child] }
      end
    end

    # Starts with no end before them go first; ends with no start after them go last
    kinds = segments.map { |s| s[:field] && SablonTemplateCheck.new(nil).classify(s[:field].expression).kind }
    front = []
    middle = []
    back = []
    segments.each_with_index do |segment, i|
      kind = kinds[i]
      if kind.in?(%i[if each comment]) && kinds[0...i].none? { |k| k && !k.in?(%i[if each comment]) }
        front << segment
      elsif kind.in?(%i[end_if end_each end_comment]) && kinds[(i + 1)..].none? { |k| k && !k.in?(%i[end_if end_each end_comment]) }
        back << segment
      else
        middle << segment
      end
    end
    merge_blank_text(front + middle + back)
  end

  # Text segments with nothing visible (spaces, bookmarks) join the next segment, so no empty line is added
  def merge_blank_text(segments)
    result = []
    carry = []
    segments.each do |segment|
      if segment[:type] == :text && !visible?(segment[:nodes])
        carry.concat(segment[:nodes])
      else
        segment[:nodes] = carry + segment[:nodes]
        carry = []
        result << segment
      end
    end
    result.last[:nodes].concat(carry) if carry.any? && result.any?
    result
  end

  # Text, a drawing or another field shows on the page
  def visible?(nodes)
    nodes.any? do |n|
      n.xpath(".//w:t", NS).any? { |t| t.content.strip.present? } ||
        n.xpath(".//w:drawing | .//w:pict | .//w:object | .//w:fldChar | .//w:sym", NS).any? || n.name == "fldSimple"
    end
  end

  # One <w:p> per segment, each with a copy of the line's paragraph properties
  def build_paragraphs(line, segments)
    ppr = line.at_xpath("w:pPr", NS)
    segments.each_with_index.map do |segment, i|
      paragraph = Nokogiri::XML::Node.new("w:p", line.document)
      if ppr
        props = ppr.dup
        # A section break stays only on the last paragraph; a field's paragraph has no numbering
        props.xpath("w:sectPr", NS).each(&:remove) unless i == segments.size - 1
        props.xpath("w:numPr", NS).each(&:remove) if segment[:type] == :field
        paragraph.add_child(props)
      end
      # Copies: the original line stays whole until the split is accepted (X9 puts it back)
      segment[:nodes].each { |node| paragraph.add_child(node.dup) }
      paragraph
    end
  end

  # The line's text, short, for the change list
  def line_label(line)
    text = SablonFieldReader.new(@parts).paragraph_for(line)&.text.to_s.squish
    text.length > 40 ? "#{text[0, 40]}…" : text
  end

  # Writes every zip entry to the copy, with the edited parts re-serialised
  def write_copy
    Zip::File.open(@path) do |zip|
      Zip::OutputStream.open(@output_path) do |out|
        zip.each do |entry|
          next if entry.directory?

          out.put_next_entry(entry.name, nil, nil, Zip::Entry::DEFLATED, Zlib::DEFAULT_COMPRESSION)
          out.write(@parts.key?(entry.name) ? @parts[entry.name].to_xml(encoding: "UTF-8") : entry.get_input_stream.read)
        end
      end
    end
  end
end
