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
    # What these rules give is not an amount of money: a percentage, or a value other rules read during the run
    NOT_MONEY = %w[Percentage GenerateCustomField].freeze

    # The entry page's breakdown lists "a / (b * c)" as a, ÷ b, × c. Here each factor of a divisor is divided by,
    # so the rule in words is the rule that ran: a ÷ b ÷ c.
    class Breakdown < AccountEntryExplanation
      private

      def flatten_product(node, op, out)
        node = unwrap(node)
        return out << [node, op] unless node.type == :send && %i[* /].include?(node.children[1]) && node.children.size == 3

        flatten_product(node.children[0], op, out)
        divided = (node.children[1] == :/) ^ (op == :divide)
        flatten_product(node.children[2], divided ? :divide : :multiply, out)
      end
    end

    def initialize(facts, entry)
      @facts = facts
      @entry = entry
      @explanation = Breakdown.new(entry)
    end

    def call
      { amount: @facts.amount(@entry.name, @entry.amount_cents), rule_in_words: rule_in_words, terms: terms,
        # Adding a rate to amounts of money proves nothing
        terms_add_up: (@explanation.reconciles? if @explanation.root.children.none? { |node| rate_rule(node) }), note: @explanation.leaf_reason || (terms.empty? ? "The run recorded no working for this entry" : nil),
        view_link: "/account_entries/#{@entry.id}" }.compact
    end

    def terms = @terms ||= children(@explanation.root, MAX_DEPTH)

    # "(Committed amount − Waived amount) × Fee rate ÷ 365"
    def rule_in_words
      # The fund-level entry that was split is listed as a term, but unless the rule names it, it is no part of the sum
      nodes = @explanation.root.children.reject { |node| node.kind == :source && @explanation.formula.to_s.exclude?("fund_account_entry") }
      return nil if nodes.empty?

      words = additive? || nodes.one? ? sum_words(nodes) : product_words(nodes)
      nodes.size > MAX_TERMS ? "#{words} …" : words
    end

    private

    def additive? = defined?(@additive) ? @additive : (@additive = @explanation.additive?)

    # ── Words ────────────────────────────────────────────────────────────────

    # A sum inside the terms is written out with its own signs, which already carry any minus in front of it
    def sum_words(nodes)
      nodes.first(MAX_TERMS).each_with_index.map do |node, index|
        minus = node.subtracted? && node.kind != :sum
        sign = minus ? "− " : "+ "
        sign = index.zero? ? sign.delete_prefix("+ ") : " #{sign}"
        # "a + (− b)" for a sum that starts with a minus, so no two signs meet
        "#{sign}#{node.kind == :sum && index.positive? ? "(#{words(node)})" : words(node)}"
      end.join
    end

    def product_words(nodes)
      nodes.first(MAX_TERMS).each_with_index.map do |node, index|
        "#{OPERATORS.fetch(node.op, ' × ') unless index.zero?}#{factor(node)}"
      end.join
    end

    # Brackets wherever leaving them out would say another rule: a sum that is multiplied or divided, and a
    # product that something is divided by
    def factor(node)
      text = words(node)
      return "(#{text})" if node.kind == :sum || (node.kind == :product && node.divisor?)

      node.subtracted? ? "(− #{text})" : text
    end

    # A sum or product with no name of its own is written out; anything else goes by its name
    def words(node)
      return sum_words(node.children) if node.kind == :sum && node.children.any?
      return product_words(node.children) if node.kind == :product && node.children.any?

      RunFacts.words(node.label)
    end

    # ── Terms and their values ───────────────────────────────────────────────

    def children(node, depth)
      node.children.first(MAX_TERMS).map do |child|
        { term: words(child).truncate(120), value: value(child), subtracted: child.subtracted? || nil, divided_by: child.divisor? || nil, note: note(child),
          made_of: (children(child, depth - 1).presence if depth > 1 && child.composite?) }.compact
      end
    end

    def value(node)
      number = node.numeric_value
      return RunFacts.percent(number) if number && rate_rule(node)&.rule_type == "Percentage"
      return @facts.money(number) if number && money?(node)
      return ActiveSupport::NumberHelper.number_to_rounded(number, precision: 6, strip_insignificant_zeros: true, delimiter: ",") if number

      # A record or a list says nothing as text
      text = node.value.to_s
      text.blank? || text.start_with?("#<", "{", "[") ? nil : text.truncate(60)
    end

    # The breakdown takes everything a rule reads by name for money. That is wrong for a percentage and for a
    # value worked out only for other rules (a fee rate), and so for whatever is worked out from them.
    def money?(node)
      return false if rate_rule(node)
      return node.money? unless reads_rate?(node)

      # A name or source in cents is money whatever it is made of
      return true if node.kind == :local && AccountEntryExplanation::MONEY_SOURCE.match?(node.expression.to_s)
      return node.children.all? { |child| money?(child) } if node.children.none?(&:op)

      # Money times a rate is money; money times money, or divided by it, is not
      multiplied, divided = node.children.partition { |child| !child.divisor? }
      multiplied.one? { |child| money?(child) } && divided.none? { |child| money?(child) }
    end

    def reads_rate?(node) = node.children.any? { |child| rate_rule(child) || reads_rate?(child) }

    # The rule behind a term, when what it gives is not money
    def rate_rule(node)
      field = node.expression.to_s[/\A@(\w+)\z/, 1]
      formula = if field then rules_by_field[field]
                elsif %i[entry aggregate missing earlier].include?(node.kind) then @facts.formula_for(node.name || node.label)
                end
      formula if formula && NOT_MONEY.include?(formula.rule_type)
    end

    # { "fee_rate_pct" => its formula }: a rule reads another's figure by this form of its name
    def rules_by_field
      @rules_by_field ||= @facts.formula_by_name.transform_keys { |name| FundFormula.to_varable_name(name) }
    end

    def note(node)
      return node.note unless rate_rule(node)&.rule_type == "GenerateCustomField"

      # It never has an entry, so "no entry of this name" would send the reader looking for one
      "Worked out during the run for other formulas to use, and shown as the run held it. If it is an amount of money, it is in the currency's smallest unit"
    end
  end
end
