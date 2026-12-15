module AllocationReview
  # The entries one rule reads, and how much each brought into the figure. Read from the rule's text, so it holds
  # for any fund's formulas. The window says what is set side by side: two periods (MoveWindow), or a feeder fund
  # and its folios in the master fund (LinkedWindow).
  #
  # Rules read in three ways, and each has its own measure:
  #   :change   a figure of the period: how it changed
  #   :running  a running total kept for each portfolio company: how that changed
  #   :added    a name totalled over time, or a closing balance (opening balance plus the period's movements): what
  #             was added in between. This quarter's fee may equal last quarter's, and is still what the total grew by
  class MoveInputs
    Input = Struct.new(:name, :cents, :measure)
    RUNNING_HELPERS = %w[since_inception year_to_date].freeze
    # Totals the engine writes for a figure, named after it
    RUNNING_PREFIX = /\A(?:YTD|Since Inception) /
    OPENING = "@start_date".freeze
    MAX_WORDS = 6

    def initialize(facts, window)
      @facts = facts
      @window = window
    end

    # @param measure [Symbol] how the figure itself was reached
    # @return [Array<Input>] the inputs that moved, the largest first; percentages are left out, not being money
    def call(name, measure: :change)
      formula = @facts.formula_for(name)
      return [] unless formula

      found = engine_total?(name) ? [] : read_by(formula, name, measure)
      # "YTD Fees" is the total of "Fees", whatever the rule that is found for it says
      found = moved([RunFacts.without_prefix(name)], :added) if found.empty? && name.match?(RUNNING_PREFIX)
      found.sort_by { |input| -input.cents.abs }.uniq(&:name)
    end

    # The rule in words, so that no formula text has to be shown: "Total Sources of funds − Total Application of
    # funds" for a sum, else the figures it reads
    def in_words(name)
      formula = @facts.formula_by_name[name]
      return nil unless formula

      scan = scan_of(formula)
      signed = scan.signs.filter_map { |source, sign| (read = name_read_by(source, scan)) && [read, sign] }
      return signed.each_with_index.map { |(read, sign), index| "#{sign.negative? ? '− ' : ('+ ' if index.positive?)}#{read}" }.join(" ") if scan.additive && signed.any? && signed.size == scan.signs.size

      reads = plain_reads(formula, scan).filter_map { |read| @window.spelled(read) }.uniq - [name]
      reads.any? ? "Worked out from #{reads.first(MAX_WORDS).to_sentence}#{' and others' if reads.size > MAX_WORDS}" : nil
    end

    # The figure this one copies from the period before: an opening balance is the last closing balance
    def carried_from(name) = opening_names(name).filter_map { |opened| @window.spelled(opened) || @facts.resolve(opened) }.find { |opened| !same?(opened, name) }

    # Figures the rule reads as they stood on some other day
    def read_at_other_dates(name)
      formula = @facts.formula_by_name[name]
      return [] unless formula

      scan_of(formula).named_reads.reject { |read| read.same_period? || read.date_source.to_s.strip == OPENING }
                      .map { |read| { figure: read.name, as_at: RunFacts.words(read.date_source.to_s.delete("@").tr(".", " ")) } }.uniq
    end

    # Percentages the rule reads: they are not followed, so they are named
    def percentages(name)
      formula = @facts.formula_by_name[name]
      formula ? plain_reads(formula, scan_of(formula)).filter_map { |input| @window.spelled(input) || input if @facts.percentage?(input) }.uniq : []
    end

    private

    # "@net_income", or the helper call that reads a name, as that name
    def name_read_by(source, scan)
      return @window.by_field(source.delete_prefix("@")) if source.start_with?("@")

      (scan.helper_calls + scan.named_reads).find { |read| read.source == source }&.name
    end

    def engine_total?(name) = name.match?(RUNNING_PREFIX) && !@facts.formula_by_name.key?(name)

    def read_by(formula, name, measure)
      scan = scan_of(formula)
      text = formula.formula.to_s
      totalled, running = totalled_reads(text, scan)
      plain = plain_reads(formula, scan) - totalled - running
      openings = plain.select { |input| opening_names(input).any? { |opened| same?(opened, name) } }
      rolls_forward = openings.any? || opening_names(name).any? { |opened| same?(opened, name) }
      # What a sum was made of in the period is what its terms were in the period; a product is explained by changes
      terms = rolls_forward || (measure == :added && scan.additive) ? :added : :change
      [[totalled, :added], [running, :running], [plain - openings, terms]].flat_map { |names, how| moved(names.reject { |input| same?(input, name) }, how) }
    end

    def moved(names, measure)
      names.filter_map do |written|
        name = @window.spelled(written)
        # A running total may be kept for a name that has no figure of its own in the period
        name ||= written if measure == :running
        next if name.nil? || @facts.percentage?(name)

        cents = @window.moved(name, measure)
        Input.new(name, cents, measure) if cents.abs >= @facts.rounding(name)
      end
    end

    def same?(one, other) = one.to_s.casecmp?(other.to_s)

    # Names read as they stood when the period began
    def opening_names(name)
      formula = @facts.formula_by_name[name]
      formula ? scan_of(formula).named_reads.select { |read| read.date_source.to_s.strip == OPENING }.map(&:name) : []
    end

    # [names totalled over more than the period, names whose running totals are read]
    def totalled_reads(text, scan)
      named = (scan.name_filters + literal_names(text)).uniq
      totalled = scan.helper_calls.select { |call| RUNNING_HELPERS.include?(call.helper) }.filter_map(&:name)
      return [totalled, named] if text.match?(/cumulative:\s*true|\.cumulative\b/)

      [text.include?(OPENING) ? totalled : totalled | named, []]
    end

    def plain_reads(formula, scan)
      text = formula.formula.to_s
      fields = scan.field_names.filter_map { |field| @window.by_field(field) }
      named = scan.helper_calls.filter_map(&:name) + scan.name_filters + literal_names(text) + scan.named_reads.select(&:same_period?).map(&:name)
      types = scan.helper_calls.filter_map(&:entry_type) + text.scan(/entry_type:\s*["']([^"']+)["']/).flatten
      (fields + named + @window.names_of_types(types)).uniq
    end

    # total_amount(…, name: "Catch Up")
    def literal_names(text) = text.scan(/\bname:\s*["']([^"']+)["']/).flatten
    def scan_of(formula) = (@scans ||= {})[formula.id] ||= FormulaReferenceScanner.new(formula.formula).call
  end
end
