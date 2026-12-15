module AllocationReview
  # Entry names as they were read, found again whatever case a rule or another period writes them in: one fund may
  # hold both "Portfolio Sold" and "Portfolio sold", and MySQL takes them for one name.
  module EntryNames
    # A name as the entries spell it; nil when none of them has it
    def spelled(name)
      read_names
      spellings[key(name)]
    end

    # The name behind "@net_income"
    def by_field(field)
      @by_field ||= begin
        read_names
        spellings.values.index_by { |name| FundFormula.to_varable_name(name) }
      end
      @by_field[field]
    end

    private

    def key(name) = name.to_s.downcase
    def spellings = @spellings ||= {}

    # { name => cents } kept by the name in small letters, the spelling remembered
    def noted(totals)
      totals.each_with_object({}) do |(name, cents), kept|
        spellings[key(name)] ||= name
        kept[key(name)] = kept[key(name)].to_d + cents
      end
    end
  end
end
