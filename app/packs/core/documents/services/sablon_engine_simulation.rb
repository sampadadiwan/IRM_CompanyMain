# A copy of how Sablon 0.4.3 consumes a part's merge fields (Sablon::Processor::Document::OperationConstruction
# with the default handlers, in their order: insertion /^=/, each, conditional, image, comment), run on the
# fields AS WRITTEN. It answers one question: does the engine raise "Could not find end field" for them?
#
# The Template Check pairs sections on corrected expressions so one mistake gives one problem (E12). Whether
# generation really stops, though, depends on the raw text (add-sablon-template-check, design D5; E63, E64):
# - "=x:if" with no end does not stop: the insertion handler takes it as a value;
# - "x:if … x:endif" does: the conditional handler looks for «x:endIf» and never finds it.
class SablonEngineSimulation
  class Stop < StandardError
  end

  # The handlers' start patterns (sablon/processor/document/field_handlers.rb) and the end each looks for
  EACH = /([^ ]+):each\(([^ ]+)\)/
  IF = /([^ ]+):if(?:\(([^)]+)\))?/
  IMAGE = /^@([^ ]+):start/
  COMMENT = /^comment$/

  # true when the engine raises on these expressions (one part's fields, in document order)
  def self.raises?(expressions)
    new(expressions).run
    false
  rescue Stop
    true
  end

  def initialize(expressions)
    @fields = expressions.dup
  end

  def run
    consume while @fields.any?
  end

  private

  # OperationConstruction#consume: the next field; a block handler then consumes up to its end
  def consume
    return unless (@field = @fields.shift)

    end_expression = end_for(@field)
    consume_block(end_expression) if end_expression
  end

  # OperationConstruction#consume_block / #consume_multi_block: nested blocks are consumed whole; running
  # out of fields before the exact end expression raises
  def consume_block(end_expression)
    end_field = @field
    while end_field && end_field != end_expression
      consume
      end_field = @field
    end
    raise Stop unless end_field
  end

  # The end field a block handler waits for, or nil for a field no block handler claims
  def end_for(expression)
    # The insertion handler comes first: any "=…" is a value, whatever follows
    return nil if expression.start_with?("=")

    if (m = expression.match(EACH)) then "#{m[1]}:endEach"
    elsif (m = expression.match(IF)) then "#{m[1]}:endIf"
    elsif (m = expression.match(IMAGE)) then "@#{m[1]}:end"
    elsif expression.match?(COMMENT) then "endComment"
    end
  end
end
