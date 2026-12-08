# Builds the runs of a Word complex merge field - begin / instrText / separate / display / end - the
# exact structure Word itself writes for «=...» merge fields and the only form Sablon's ComplexField
# parser (sablon/parser/mail_merge.rb) recognizes.
#
# Shared by DocxWorkspace (the Fix Me agent's insert tool) and SablonTemplateFixer (rule 5: a typed
# «...» turned into a real field). Design: add-sablon-template-check, card ⑥.
class DocxFieldBuilder
  W_NS = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze

  # The instruction Sablon's MergeField::KEY_PATTERN accepts: the name, then the \* MERGEFORMAT switch
  def self.instruction(expression)
    " MERGEFIELD #{expression} \\* MERGEFORMAT "
  end

  # Returns the five sibling <w:r> nodes, bound to `doc`. `run_properties` (a <w:rPr> node, optional) is
  # copied onto every run so the field keeps the formatting of the text it replaces.
  def self.runs(doc, expression, display_text = "«#{expression}»", run_properties: nil)
    # Each run gets its own copy of the run properties
    build = lambda do |child|
      run = Nokogiri::XML::Node.new("w:r", doc)
      run.add_child(run_properties.dup) if run_properties
      run.add_child(child)
      run
    end

    # begin / separate / end markers
    fld_char = ->(type) { Nokogiri::XML::Node.new("w:fldChar", doc).tap { |n| n["w:fldCharType"] = type } }

    # The instruction, with its spaces kept
    instr_text = Nokogiri::XML::Node.new("w:instrText", doc)
    instr_text["xml:space"] = "preserve"
    instr_text.content = instruction(expression)

    # The text Word shows for the field
    display = Nokogiri::XML::Node.new("w:t", doc)
    display["xml:space"] = "preserve"
    display.content = display_text

    [build.call(fld_char.call("begin")), build.call(instr_text), build.call(fld_char.call("separate")),
     build.call(display), build.call(fld_char.call("end"))]
  end
end
