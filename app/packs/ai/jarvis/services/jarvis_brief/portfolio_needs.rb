# frozen_string_literal: true

# "Portfolio - needs attention": the companies companies_needing_attention would list first, with its own reasons, so the brief and the answer
# to "which companies should I worry about?" never differ. Left out for a firm with no portfolio companies.
module JarvisBrief
  class PortfolioNeeds
    COLUMNS = %w[Company Points Reasons].freeze
    LIMIT = 5
    # One failed check is ordinary; two or more is worth a line in the morning
    WORTH_SAYING = 2

    def self.call(ctx) = new(ctx).call

    def initialize(ctx) = @ctx = ctx

    def call
      return if @ctx.scoped(Investor).portfolio_companies.none?

      # All of them, then the first five: counted after the limit, "with 4 more" was said however many there were
      found = PortfolioAttention.new(user: @ctx.user, limit: 200).call
      # An investor, or too many trades to read at once: the brief goes on without this section
      return if found.is_a?(Hash)

      worst = found.select { |row| row[:row_type] == "company" && row[:points] >= WORTH_SAYING }
      return if worst.empty?

      title = worst.size > LIMIT ? "Portfolio - needs attention (first #{LIMIT} of #{worst.size})" : "Portfolio - needs attention"
      @ctx.table(:needs, title, COLUMNS, worst.first(LIMIT).map { |row| table_row(row) })
      names = worst.pluck(:portfolio_company)
      others = names.drop(1)
      also = " #{others.first(2).push(*("#{others.size - 2} more" if others.size > 2)).to_sentence} #{others.one? ? 'does' : 'do'} too." if others.any?
      @ctx.flag("medium", "Portfolio", "#{names.first} needs attention: #{first_reason(worst.first)}.#{also}",
                short: "#{names.first} needs attention#{" with #{worst.size - 1} more" if worst.many?}", key: "portfolio_attention",
                actions: [["Open #{names.first}", @ctx.paths.investor_path(worst.first[:portfolio_company_id])]])
      @ctx.ask("Which portfolio companies should I worry about?")
    end

    private

    def table_row(row)
      { cells: [row[:portfolio_company], row[:points].to_s, row[:reasons]], link: @ctx.paths.investor_path(row[:portfolio_company_id]), tone: "warn" }
    end

    def first_reason(row)
      words = row[:reasons].split("; ").first
      # Mid-sentence, but "EBITDA" stays as it is
      words.match?(/\A[A-Z][a-z]/) ? words.sub(/\A./, &:downcase) : words
    end
  end
end
