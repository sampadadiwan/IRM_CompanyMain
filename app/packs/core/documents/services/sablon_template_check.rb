# The Template Check: applies rules 1–10 to a Word template's merge fields, as read by SablonFieldReader,
# and returns a TemplateCheckResult. The ONLY place the rules live - upload validation, the template
# card, generation, the backfill, the Support Assistant, the automatic fix and the Fix Me agent all call
# it (design D2).
#
# The rules follow the merge engine's own behaviour (Sablon 0.4.3):
# - field handlers are tried in order insertion (^=), each, conditional, image, comment - so a "=" in
#   front of a block field makes it an insertion and the section is never formed (rule 1);
# - a field no handler claims (a bare name, :unless, :elseif…) prints its «…» text (rules 2, 3);
# - Sablon reads only fields matching MergeField::KEY_PATTERN (rule 4);
# - a section of several paragraphs / table rows deletes the paragraph / row holding its start and end
#   fields (the "control line"), so text there never prints (rule 10) and a second block field there is
#   detached from the document (rule 9).
# Design: add-sablon-template-check, card ③. Worked examples H3, E9–E24, X4 (business-rules.md § 2).
class SablonTemplateCheck
  RULES = {
    1 => { title: "Equals sign on a block field", stops: false },
    2 => { title: "Unknown or misspelt keyword", stops: false },
    3 => { title: "Field with no = and no keyword", stops: false },
    4 => { title: "Field the merge engine cannot read", stops: false },
    5 => { title: "Typed «…» text, not a merge field", stops: false },
    6 => { title: "Section with no end", stops: true },
    7 => { title: "Section end with no start", stops: false },
    8 => { title: "Sections cross, or an end does not match its start", stops: true },
    9 => { title: "Two block fields on one line", stops: true },
    10 => { title: "Text on a line the merge engine removes", stops: false }
  }.freeze

  # The keywords the merge engine accepts (sablon/processor/document/field_handlers.rb)
  KEYWORDS = [":if", ":if(predicate)", ":elsif", ":elsIf", ":else", ":endIf", ":each(item)", ":endEach",
              "@name:start", "@name:end", "comment", "endComment"].freeze

  # Each pattern is anchored, so a field is a block field only when its whole tail is the keyword
  IF = /\A([^ ]+):if(?:\(([^)]+)\))?\z/
  ELSIF = /\A([^ ]+):els[iI]f(?:\(([^)]+)\))?\z/
  ELSE = /\A([^ ]+):else\z/
  END_IF = /\A([^ ]+):endIf\z/
  EACH = /\A([^ ]+):each\(([^ ]+)\)\z/
  END_EACH = /\A([^ ]+):endEach\z/
  IMAGE_START = /\A@([^ ]+):start\z/
  IMAGE_END = /\A@([^ ]+):end\z/

  # A tail that looks like a keyword but is not one the engine accepts (rule 2): word → correct keyword,
  # or nil when there is no automatic correction (E10–E12)
  MISSPELT = { "elseif" => ":elsif", "else_if" => ":elsif", "elsif" => ":elsif", "endif" => ":endIf",
               "end_if" => ":endIf", "endeach" => ":endEach", "end_each" => ":endEach", "if" => ":if",
               "else" => ":else", "unless" => nil, "endunless" => nil, "end" => nil }.freeze
  MISSPELT_TAIL = /\A([^ ]+):([A-Za-z_]+)(\([^)]*\))?\z/

  # Which section family a start / end field opens or closes
  START_FAMILY = { if: :if, each: :each, image_start: :image, comment: :comment }.freeze
  END_FAMILY = { end_if: :if, end_each: :each, image_end: :image, end_comment: :comment }.freeze

  # A block field classified: kind, section name, and the expression as the engine should see it
  Classified = Struct.new(:kind, :name, :expression, :equals, :misspelt, :correction, keyword_init: true)

  # A section being paired: its kind, start field, the fields that split it (elsif/else) and its end
  Group = Struct.new(:id, :kind, :name, :end_expression, :section_fields, :closed, keyword_init: true)

  # Checks a file (path or IO). An unreadable file gives status "unreadable" (X1, X3, E7).
  def self.call_file(io_or_path)
    call(SablonFieldReader.call(io_or_path))
  rescue SablonFieldReader::Unreadable => e
    TemplateCheckResult.unreadable(e.message)
  end

  # Checks what SablonFieldReader read
  def self.call(reading)
    new(reading).call
  end

  # One expression on its own - rules 1–3 only (the Fix Me agent's insert tool, design D13). Returns a
  # Problem or nil.
  def self.expression_problem(expression)
    checker = new(nil)
    checker.send(:expression_problems, expression.to_s, nil, nil).first
  end

  # The expression as the engine should see it: "=" added to a bare name, removed from a block field,
  # a fixable misspelling corrected (the fixer's rule 5 uses it for typed «…» text)
  def self.corrected_expression(expression)
    checker = new(nil)
    checker.send(:final_expression, checker.classify(expression.to_s))
  end

  def initialize(reading)
    @reading = reading
    @problems = []
  end

  def call
    # Rules 1–4: each field on its own
    @reading.valid_fields.each { |field| @problems.concat(expression_problems(field.expression, field.where, field)) }
    @reading.invalid_fields.each { |field| @problems << unreadable_field_problem(field) }
    # Rule 5: typed «…» text
    @reading.literals.each { |literal| @problems << literal_problem(literal) }
    # Rules 6–8: pairing, per part (Sablon merges each part on its own); rules 9–10: control lines
    groups = @reading.valid_fields.group_by(&:part).flat_map { |_part, fields| pair_sections(fields) }
    control_line_problems(groups)
    # Which problems really stop generation: the engine's view of the fields as written (E63, E64)
    apply_engine_stops(@reading.valid_fields.group_by(&:part))

    TemplateCheckResult.new(problems: @problems.sort_by { |p| problem_order(p) }, summary: summary(groups))
  end

  # How the engine will treat an expression - with the "=" removed and a fixable misspelling corrected,
  # which is how pairing sees it (E12: :endif pairs once corrected)
  def classify(expression)
    equals = expression.start_with?("=")
    rest = equals ? expression.delete_prefix("=") : expression
    kind, name = block_kind(rest)
    return Classified.new(kind:, name:, expression: rest, equals:) if kind

    # A keyword-looking tail the engine does not accept
    if (m = rest.match(MISSPELT_TAIL)) && MISSPELT.key?(m[2].downcase)
      correction = MISSPELT[m[2].downcase]
      # Keep a predicate - :elseIf(any?) → :elsif(any?)
      corrected = correction && "#{m[1]}#{correction}#{m[3] if correction.in?([':if', ':elsif'])}"
      kind, name = corrected ? block_kind(corrected) : [nil, m[1]]
      return Classified.new(kind: kind || :misspelt, name: name || m[1], expression: corrected || rest, equals:,
                            misspelt: m[2], correction:)
    end

    Classified.new(kind: equals ? :value : :bare, expression: rest, equals:)
  end

  private

  # :if, :elsif, :else, :end_if, :each, :end_each, :image_start, :image_end, :comment, :end_comment
  def block_kind(expr)
    return [:comment, "comment"] if expr == "comment"
    return [:end_comment, "comment"] if expr == "endComment"

    { IF => :if, ELSIF => :elsif, ELSE => :else, END_IF => :end_if, EACH => :each, END_EACH => :end_each,
      IMAGE_START => :image_start, IMAGE_END => :image_end }.each do |pattern, kind|
      m = expr.match(pattern)
      return [kind, m[1]] if m
    end
    nil
  end

  # Rules 1, 2 and 3 for one expression
  def expression_problems(expression, where, field)
    c = classify(expression)
    # What the fixer writes: the expression as the engine should see it
    locator = { field:, expression: final_expression(c) }
    problems = []

    # Rule 1 — "=" on a block field: the engine prints it instead of forming the section (H3)
    problems << problem(1, expression, where, 'Delete the "=" at the start', fixable: true, locator:) if c.equals && c.kind != :value

    # Rule 2 — a keyword the engine does not accept (E10–E12)
    if c.misspelt
      fix = if c.correction
              "Use #{c.correction}"
            elsif c.misspelt.casecmp?("unless")
              "Use the opposite condition with :if (there is no :unless)"
            else
              "Use one of #{KEYWORDS.join(' ')}"
            end
      problems << problem(2, expression, where, fix, fixable: c.correction.present?, locator:)
    end

    # Rule 3 — no "=" and no keyword: prints the «…» text (E13)
    problems << problem(3, expression, where, 'Add "=" at the start', fixable: true, locator:) if c.kind == :bare

    problems
  end

  # A value or bare field gets a leading "="; a block field loses it (and a fixable misspelling)
  def final_expression(classified)
    classified.kind.in?(%i[value bare]) ? "=#{classified.expression}" : classified.expression
  end

  # Rule 4 — a MERGEFIELD the engine cannot read. Only a missing \* MERGEFORMAT switch is fixed
  # automatically; a space or quote in the name needs a person (E14, E15).
  def unreadable_field_problem(field)
    name = field.instruction.to_s.strip.sub(/\AMERGEFIELD\s+/, "").sub(/\s*\\\*\s*MERGEFORMAT\s*\z/, "").strip
    switch_only = name.match?(/\A[^\s"]+\z/)
    fix = if switch_only
            'Insert it again as a merge field (Insert › Quick Parts › Field › MergeField) so it gets the \* MERGEFORMAT switch'
          else
            "Remove the spaces and quotes from the name, then insert it again as a merge field"
          end
    problem(4, field.label, field.where, fix, fixable: switch_only,
                                              locator: { field:, expression: switch_only && final_expression(classify(name)) })
  end

  # Rule 5 — text typed as «…» (E16). Fixable when the name has no space and sits in one text run.
  def literal_problem(literal)
    fixable = literal.text_node.present? && literal.inner.match?(/\A\S+\z/)
    problem(5, literal.inner, literal.where,
            "Delete the typed text and insert a real merge field (Insert › Quick Parts › Field › MergeField)",
            fixable:, locator: { literal: })
  end

  # Rules 6, 7, 8 — pairs starts and ends the way the engine's OperationConstruction consumes them.
  # Returns the closed groups (the sections that will form).
  def pair_sections(fields)
    stack = []
    groups = []
    fields.each do |field|
      c = classify(field.expression)
      # A field with an uncorrectable keyword is claimed by no handler; it takes no part in pairing
      next if c.kind.in?(%i[value bare misspelt])

      case c.kind
      when :if, :each, :image_start, :comment
        # A start opens a section
        family = START_FAMILY[c.kind]
        stack << Group.new(id: groups.size + stack.size, kind: family, name: c.name, section_fields: [field],
                           end_expression: end_expression(family, c.name), closed: false)
      when :elsif, :else
        pair_middle(stack, field, c)
      else
        closed = pair_end(stack, field, c)
        groups << closed if closed
      end
    end

    # Rule 6 — a start left open: the engine raises "Could not find end field" (E17)
    stack.each do |group|
      start = group.section_fields.first
      @problems << problem(6, start.expression, start.where,
                           "Add «#{group.end_expression}» where the section should end", fixable: false,
                                                                                         locator: { field: start })
    end
    groups
  end

  # The end field the engine looks for (EachLoopHandler / ConditionalHandler / ImageHandler / CommentHandler)
  def end_expression(family, name)
    case family
    when :if then "#{name}:endIf"
    when :each then "#{name}:endEach"
    when :image then "@#{name}:end"
    else "endComment"
    end
  end

  # :elsif / :else belong to the open :if of the same name
  def pair_middle(stack, field, classified)
    top = stack.last
    if top && top.kind == :if && top.name == classified.name
      # E62 — the engine finds the branch with a regex built from the condition name, unescaped
      # (Sablon ConditionalHandler): "x?:else" never matches /(x?):else/, so the branch is not seen
      if sablon_sees_branch?(top.name, classified)
        top.section_fields << field
      else
        @problems << problem(2, field.expression, field.where,
                             "The merge engine cannot match this branch to «#{top.section_fields.first.expression}»: " \
                             "the condition name contains #{regex_characters(top.name)}. Use a condition without them, " \
                             "or two separate :if sections", fixable: false, locator: { field: })
      end
    elsif stack.any? { |g| g.kind == :if && g.name == classified.name }
      # E19 — an inner section is still open: the engine never sees this field as part of its section
      @problems << problem(8, field.expression, field.where,
                           "Close «#{top.section_fields.first.expression}» before «#{field.expression}»", fixable: false,
                                                                                                          locator: { field: })
    else
      # E18 — nothing to belong to: prints as text
      @problems << problem(7, field.expression, field.where, "Delete it, or add the matching «#{classified.name}:if» before it",
                           fixable: false, locator: { field: })
    end
  end

  # "Stops generation" follows the engine, not the corrected pairing (design D5):
  # - rules 6 and 8 stop only when the engine raises for that part's fields as written (E63: "=x:if" with
  #   no end is a value field to the engine; the FATCA file generates, wrongly, and is a warning);
  # - rule 9 stops only when every field on the line is a block field as written;
  # - a part where the engine raises with no such problem (E64: "x:if … x:endif") gets its misspelt
  #   keyword problems marked as stopping, since they are what the engine trips on.
  def apply_engine_stops(fields_by_part)
    raising = fields_by_part.filter_map { |part, fields| part if SablonEngineSimulation.raises?(fields.map(&:expression)) }

    @problems.each do |p|
      case p.rule
      when 6, 8 then p.stops_generation = raising.include?(problem_part(p))
      when 9 then p.stops_generation = p.locator[:control_fields].all? { |f| engine_block_field?(f.expression) }
      end
    end

    raising.each do |part|
      in_part = @problems.select { |p| problem_part(p) == part }
      next if in_part.any? { |p| p.rule.in?([6, 8]) && p.stops_generation }

      in_part.select { |p| p.rule == 2 }.each { |p| p.stops_generation = true }
    end
  end

  # The part (document, header, footer) a problem's field sits in
  def problem_part(problem)
    loc = problem.locator || {}
    (loc[:field] || Array(loc[:control_fields]).first)&.part
  end

  # A field the engine treats as a block start or end as written: no "=", and a keyword it accepts
  def engine_block_field?(expression)
    return false if expression.start_with?("=")

    classify(expression).misspelt.nil?
  end

  # Sablon's own test for an :elsif / :else branch of the condition `name` (field_handlers.rb, 0.4.3):
  # the name is pasted into the pattern as it is, so regex characters in it change what matches
  def sablon_sees_branch?(name, classified)
    pattern = if classified.kind == :else
                /(#{name}):else/
              else
                /(#{name}):els[iI]f(?:\(([^)]+)\))?/
              end
    pattern.match?(classified.expression)
  rescue RegexpError
    false
  end

  # The characters of `name` that a regex reads as operators ("." matches itself too, so it is left out)
  def regex_characters(name)
    name.scan(/[?*+()\[\]{}|^$\\]/).uniq.map { |c| "\"#{c}\"" }.join(", ")
  end

  # An end field closes the open section it names. Returns the closed group.
  def pair_end(stack, field, classified)
    expression = classified.expression
    top = stack.last
    family = END_FAMILY[classified.kind]

    if top && top.end_expression == expression
      # The normal case
      top.section_fields << field
      top.closed = true
      stack.pop
    elsif (index = stack.rindex { |g| g.end_expression == expression })
      # E19 — sections cross: this end arrives while an inner section is still open
      inner = top.section_fields.first.expression
      @problems << problem(8, expression, field.where, "Close «#{inner}» before «#{expression}»", fixable: false,
                                                                                                  locator: { field: })
      # Only the crossed section is closed: the inner one still pairs with its own end
      stack.delete_at(index)
      nil
    elsif top && top.kind == family
      # E20 — an end whose name differs from the open start
      @problems << problem(8, expression, field.where,
                           "«#{expression}» does not match the open section «#{top.section_fields.first.expression}» — make the names the same",
                           fixable: false, locator: { field: })
      stack.pop
      nil
    else
      # E18 — an end with no start prints as text
      @problems << problem(7, expression, field.where, "Delete it, or add the matching start before it", fixable: false,
                                                                                                         locator: { field: })
      nil
    end
  end

  # Rules 9 and 10 — the control lines of sections that span several paragraphs or table rows
  def control_line_problems(groups)
    lines = {}
    groups.each do |group|
      # Image sections remove only their fields (ImageBlock), never a line
      next if group.kind == :image

      group.section_fields.each_cons(2) do |start_field, end_field|
        line_kind = section_kind(start_field, end_field)
        next if line_kind == :inline

        # Both ends of a multi-line section sit on control lines
        [start_field, end_field].each do |field|
          node = line_kind == :row ? field.row : field.paragraph&.node
          next unless node

          entry = lines[node] ||= { kind: line_kind, node:, groups: Set.new, fields: [], first: field }
          entry[:groups] << group.id
          entry[:fields] << field unless entry[:fields].include?(field)
        end
      end
    end

    lines.each_value { |entry| line_problems(entry) }
  end

  # InlineParagraphBlock (same paragraph), RowBlock (different table rows) or ParagraphBlock
  def section_kind(start_field, end_field)
    return :inline if start_field.paragraph == end_field.paragraph
    return :row if start_field.row && end_field.row && start_field.row != end_field.row

    :paragraph
  end

  def line_problems(entry)
    fields_on_line = line_paragraphs(entry).flat_map(&:fields)
    text = line_paragraphs(entry).map(&:text).join(" ")
    labels = entry[:fields].map { |f| "«#{f.expression}»" }.join(", ")
    where = text.strip.presence || entry[:first].where
    where = "…#{where[-SablonFieldReader::WHERE_LENGTH..]}" if where.length > SablonFieldReader::WHERE_LENGTH
    paragraph = entry[:kind] == :paragraph
    # Every line problem names its block fields (rule 9's stop test reads them, also for a table row); only a
    # paragraph line has a node the fixer can split
    locator = { control_fields: entry[:fields] }
    locator[:line] = entry[:node] if paragraph

    # Rule 9 — fields of two different sections share the line: the second is detached (H3, E36)
    if entry[:groups].size > 1
      @problems << problem(9, entry[:fields].map(&:expression).join(" "), where,
                           "Put each of #{labels} on a line of its own", fixable: paragraph, locator:)
    end

    # Rule 10 — anything else on the line is removed with it (H3, E24, E33)
    other_fields = fields_on_line - entry[:fields]
    return unless text.gsub(/[[:punct:][:space:]]/, "").present? || other_fields.any?

    fix = if paragraph
            "Move #{labels} to a line of its own — this line is removed when documents are generated"
          else
            "Move #{labels} to a table row of its own — this row is removed when documents are generated (table row: fix it in Word)"
          end
    @problems << problem(10, entry[:fields].map(&:expression).join(" "), where, fix, fixable: paragraph, locator:)
  end

  # The paragraphs making up a control line (one paragraph, or every paragraph of a table row)
  def line_paragraphs(entry)
    return [@reading.paragraph_for(entry[:node])].compact if entry[:kind] == :paragraph

    entry[:node].xpath(".//w:p", SablonFieldReader::NS).filter_map { |p| @reading.paragraph_for(p) }
  end

  def problem(rule, field, where, fix, fixable:, locator: nil)
    TemplateCheckResult::Problem.new(rule:, field:, where:, fix:, stops_generation: RULES.dig(rule, :stops),
                                     auto_fixable: fixable, locator:)
  end

  # Problems in document order, then rule
  def problem_order(problem)
    loc = problem.locator || {}
    order = loc[:field]&.order || loc[:literal]&.order || loc[:control_fields]&.first&.order || 0
    [order, problem.rule]
  end

  # Values, conditions and loops - the card's summary line (H2)
  def summary(groups)
    kinds = @reading.valid_fields.map { |f| classify(f.expression).kind }
    { "values" => kinds.count(:value), "conditions" => groups.count { |g| g.kind == :if },
      "loops" => groups.count { |g| g.kind == :each } }
  end
end
