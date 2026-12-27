# frozen_string_literal: true

module AllocationReview
  # The condition a rule ends in, in words: "only when profit is above hurdle, otherwise nil". A working lists the terms of the branch that
  # applied, and left this out: a carry that is due only above a hurdle read as a plain percentage (Dec 27, 2026).
  # The rule is read as text, never evaluated, and its text is not returned.
  class RuleCondition
    COMPARED = { :> => "is above", :>= => "is at least", :< => "is below", :<= => "is at most", :== => "is", :!= => "is not" }.freeze
    # Said the other way round, for a rule that gives nil when the condition is met
    OPPOSITE = { :> => :<=, :>= => :<, :< => :>=, :<= => :>, :== => :!=, :!= => :== }.freeze
    # Words of the program that say nothing to a reader
    NOISE = /\A(?:compute|get|calculate)_|_cents\z/

    def initialize(formula)
      @formula = formula.to_s
    end

    # @return [String, nil] nothing when the rule does not end in a comparison with nil on one side
    def words
      last = ending
      return unless last&.type == :if

      test, yes, no = last.children
      return unless comparison?(test) && nothing?(yes) != nothing?(no)

      "only when #{compared(test, opposite: nothing?(yes))}, otherwise nil"
    end

    private

    def ending
      parser = Parser::CurrentRuby.new
      parser.diagnostics.consumer = ->(_) {}
      node = parser.parse(Parser::Source::Buffer.new("(rule)", source: @formula))
      node = node.children.last while node.is_a?(Parser::AST::Node) && %i[begin kwbegin].include?(node.type)
      node if node.is_a?(Parser::AST::Node)
    rescue Parser::SyntaxError, EncodingError
      nil
    end

    def comparison?(node)
      node = inside(node)
      node.is_a?(Parser::AST::Node) && node.type == :send && COMPARED.key?(node.children[1]) && node.children.size == 3
    end

    def nothing?(node)
      node = inside(node)
      node.nil? || node.type == :nil || (%i[int float].include?(node.type) && node.children[0].zero?)
    end

    def inside(node)
      node = node.children.first while node.is_a?(Parser::AST::Node) && node.type == :begin && node.children.one?
      node
    end

    def compared(node, opposite:)
      left, operator, right = inside(node).children
      "#{side(left)} #{COMPARED[opposite ? OPPOSITE[operator] : operator]} #{side(right)}"
    end

    # "Portfolio FMV" for a figure read by name; "hurdle" for compute_hurdle(…)
    def side(node)
      node = inside(node)
      return node.children[0].to_s if %i[int float str].include?(node.type)
      return node.children[0].to_s.delete("@").tr("_", " ") if %i[lvar ivar].include?(node.type)
      return "a figure worked out in the rule" unless node.type == :send && node.children[1].to_s.match?(/\A[a-z]/)

      named = node.children[2]
      named.is_a?(Parser::AST::Node) && named.type == :str ? named.children[0] : node.children[1].to_s.gsub(NOISE, "").tr("_", " ")
    end
  end
end
