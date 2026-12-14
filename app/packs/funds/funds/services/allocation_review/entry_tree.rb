module AllocationReview
  # One entry's working as plain data: the terms of its rule, each with the value the run recorded, in words a
  # reader knows. The same breakdown as the entry page's "How this was worked out" (AccountEntryExplanation);
  # nothing is calculated again, and the rule's program text is never included.
  class EntryTree
    COLUMNS = %i[id name entry_type reporting_date amount_cents folio_id fund_id entity_id capital_commitment_id explanation
                 fund_formula_id parent_type parent_id generated cumulative].freeze
    MAX_TERMS = 12
    MAX_DEPTH = 2
    OPERATORS = { divide: " ÷ ", multiply: " × " }.freeze

    def initialize(facts, entry)
      @facts = facts
      @entry = entry
      @explanation = AccountEntryExplanation.new(entry)
    end

    def call
      { amount: @facts.amount(@entry.name, @entry.amount_cents), rule_in_words: rule_in_words, terms: terms,
        terms_add_up: @explanation.reconciles?, note: @explanation.leaf_reason || (terms.empty? ? "The run recorded no working for this entry" : nil),
        view_link: "/account_entries/#{@entry.id}" }.compact
    end

    def terms = @terms ||= children(@explanation.root, MAX_DEPTH)

    # "Committed amount × Fee rate ÷ 365"
    def rule_in_words
      nodes = @explanation.root.children.first(MAX_TERMS)
      return nil if nodes.empty?

      nodes.each_with_index.map { |node, index| "#{joined_by(node, first: index.zero?)}#{label(node)}" }.join
    end

    private

    # What stands before a term: nothing before the first (unless it is taken away), then + − × ÷
    def joined_by(node, first:)
      return node.subtracted? ? "− " : "" if first
      return OPERATORS.fetch(node.op, " × ") unless additive?

      node.subtracted? ? " − " : " + "
    end

    def additive? = defined?(@additive) ? @additive : (@additive = @explanation.additive?)

    def children(node, depth)
      node.children.first(MAX_TERMS).map do |child|
        { term: label(child), value: value(child), subtracted: child.subtracted? || nil, divided_by: child.divisor? || nil, note: child.note,
          made_of: (children(child, depth - 1).presence if depth > 1 && child.composite?) }.compact
      end
    end

    # A label may hold a field's technical name; a reader (and the chat's answer check) needs words
    def label(node) = RunFacts.words(node.label).truncate(80)

    def value(node)
      number = node.numeric_value
      return @facts.money(number) if number && node.money?
      return ActiveSupport::NumberHelper.number_to_rounded(number, precision: 6, strip_insignificant_zeros: true, delimiter: ",") if number

      # A record or a list says nothing as text
      text = node.value.to_s
      text.blank? || text.start_with?("#<", "{", "[") ? nil : text.truncate(60)
    end
  end
end
