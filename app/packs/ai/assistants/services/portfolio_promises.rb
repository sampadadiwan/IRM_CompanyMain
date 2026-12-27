# frozen_string_literal: true

# What a company's board asked for and what its management said it would do, beside what the figures showed next (promises_and_results).
#
# Two kinds are picked out of the papers filed with its KPI reports, by their wording alone:
#   board request   a sentence that asks management for something ("Management was asked to present a recovery plan")
#   company plan    the points listed under a heading about what comes next ("What we are focused on next quarter")
# A plan that names a KPI and a number ("holding contribution margin above 31%") is set against that KPI for the next period, one row for each time
# it was said. The rest are counted: said at three meetings is worth knowing.
#
# It never says that a promise was kept or broken, and unusual wording is missed: the first row says which papers were read. Short quotes only.
class PortfolioPromises
  QUOTE_LENGTH = 240
  MAX_ROWS = 40
  REQUEST = /\b(?:management|the founders?|the ceo|the company) (?:was|were|is|has been) (?:asked|requested|directed) to\b|\b(?:asked|requested|directed) (?:the )?(?:management|founders?|company|ceo) (?:to|for)\b/i
  # A short line about what comes next, standing as the heading of a list
  PLANS = /\A(?:\d+\.\s*)?(?:what we are focused on|(?:our )?focus\b|priorities|(?:\w+ )?outlook|next quarter|turnaround priorities|plans? for|key priorities|targets?\b)/i
  HEADING_LENGTH = 70
  NUMBERED = /\A\d+\.\s+\S/
  BULLET = /\A\s*[•·▪◦*–-]\s+/
  # "… contribution margin above 31%"
  TARGET = /(?<before>(?:[\w&%-]+\s+){1,5})(?<word>above|below|over|under|at least|at most|to|of)\s+(?:rs\.?\s*|₹\s*)?(?<number>\d[\d,]*(?:\.\d+)?)\s*(?<unit>%|percent|crores?|cr|million|mn|lakhs?)?/i
  SLACK = 15
  # What a deck, a letter and an outlook slide put between the same two halves of one plan
  JOINING = %w[to address and the a of].freeze

  # @param as_of [String, nil] only what was said in the papers of this period end
  # @param reader [PortfolioPaperReader, nil] one that has read the papers already
  def initialize(user:, portfolio_company_id:, as_of: nil, reader: nil)
    @user = user
    @company_id = portfolio_company_id
    @as_of = as_of.presence
    @reader = reader
    @results = {}
  end

  # @return [Array<Hash>, Hash] what was said, newest first, or { error: }
  def call
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return [] unless Pundit.policy(@user, KpiReport).index?

    @company = AssistantRecordAccess.find(@user, Pundit.policy_scope(@user, Investor).portfolio_companies, @company_id)
    return { error: "Portfolio company not found or access denied." } unless @company

    period_end = PortfolioCompanyReading.whole_date(@as_of) if @as_of
    @reader ||= PortfolioPaperReader.new(user: @user, company: @company, period_end:)
    papers = @reader.papers
    said = papers.flat_map { |paper| statements(paper) }
    return { error: nothing_found(papers) } if said.empty?

    rows = grouped(said)
    rows.first[:papers_read] = papers.map(&:name).uniq.join("; ")
    rows.first[:note] = [rows.first[:note], @reader.not_read, ("Only the newest #{MAX_ROWS} of #{rows.size} are listed." if rows.size > MAX_ROWS)].compact.join(" ").presence
    rows.first(MAX_ROWS)
  rescue Date::Error
    { error: "as_of must be a date as YYYY-MM-DD." }
  end

  private

  def nothing_found(papers)
    return ["No paper filed with a KPI report of #{@company.investor_name} could be read.", @reader.not_read].compact.join(" ") if papers.empty?

    ["No request of the board and no plan was found by its wording in: #{papers.map(&:name).uniq.join(', ')}. Search them with find_in_company_documents before saying there is none.",
     @reader.not_read].compact.join(" ")
  end

  # ---- What was said ----------------------------------------------------------------------------------------------------------------

  # @return [Array<Hash>] { kind:, words:, paper: }
  def statements(paper)
    listing = false
    paper.pages.flat_map { |page| blocks(page) }.flat_map do |block|
      if block[:bullet]
        next listing ? [{ kind: "company plan", words: block[:text], paper: }] : []
      end

      listing = block[:text].length <= HEADING_LENGTH && block[:text].match?(PLANS)
      # Sentence by sentence: the request, without the paragraph around it
      block[:text].split(/(?<=[.!?])\s+(?=[A-Z])/).grep(REQUEST).map { |words| { kind: "board request", words:, paper: } }
    end
  end

  # Paragraphs, points and headings, each whole. The text of a PDF breaks at every line's end, and a point's next line is indented
  def blocks(page)
    page.to_s.split(/\n\s*\n/).flat_map do |chunk|
      chunk.lines.map(&:rstrip).compact_blank.each_with_object([]) do |line, found|
        bullet = line.match?(BULLET)
        text = line.sub(BULLET, "").squish
        found << { text:, bullet:, heading: line.match?(NUMBERED) && !text.end_with?(".") } and next if bullet || line.match?(NUMBERED) || !joins?(found.last, line)

        found.last[:text] = "#{found.last[:text]} #{text}"
      end
    end
  end

  def joins?(last, line)
    return false if last.nil? || last[:heading]

    last[:bullet] ? line.match?(/\A\s{2,}/) : true
  end

  # ---- What came of it --------------------------------------------------------------------------------------------------------------

  # The same words said again are one row, except a target: each is for the period after it was said
  def grouped(said)
    said = said.map { |one| one.merge(target: (target_in(one[:words]) if one[:kind] == "company plan")) }
    groups = said.group_by { |one| [one[:kind], same_words(one[:words]), (one[:paper].period_end if one[:target])] }.values
    groups.map { |same| row(same) }.sort_by { |row| [-Date.iso8601(row[:said_for]).jd, row[:kind], row[:target] ? 0 : 1] }
  end

  # "Menu refresh, to address falling sales" and "Falling sales: Menu refresh" are one plan
  def same_words(words) = (words.downcase.scan(/[a-z0-9%.]+/) - JOINING).map { |word| word.delete_suffix(".") }.uniq.sort

  def row(same)
    newest = same.max_by { |one| one[:paper].period_end }
    periods = same.map { |one| one[:paper].period_end }.uniq.sort
    { portfolio_company: @company.investor_name, portfolio_company_id: @company.id, kind: newest[:kind], words: newest[:words].truncate(QUOTE_LENGTH),
      said_for: periods.last.iso8601, first_said_for: periods.first.iso8601, times_said: periods.size, target_kpi: nil, target: nil, result_for: nil, result: nil, result_unit: nil,
      documents: same.map { |one| one[:paper].name }.uniq.join("; "), papers_read: nil, note: nil, view_link: newest[:paper].view_link }.merge(outcome(newest))
  end

  def outcome(said)
    return { note: "No figure can show this. Look for it in the later papers before saying whether it came." } unless said[:target]

    name, words = said[:target]
    after = next_period(said[:paper])
    found = results(name).find { |row| row[:as_of_date] && (Date.iso8601(row[:as_of_date]) - after).abs <= SLACK }
    base = { target_kpi: name, target: words, result_for: after.iso8601 }
    return base.merge(result: found[:value], result_unit: found[:unit]) if found&.dig(:value) && !found[:unit_doubtful]

    base.merge(note: after > Time.zone.today ? "That period has not ended yet." : "No approved figure is on record for the period after it.")
  end

  def next_period(paper) = (paper.period_end >> PortfolioPeriodGaps::MONTHS.fetch(paper.period, 3)).end_of_month

  # @return [Array(String, String), nil] the KPI and what was aimed at, "above 31%". Nil when the words before the number name no KPI of theirs
  def target_in(words)
    match = TARGET.match(words)
    return unless match

    before = match[:before].split
    name = [4, 3, 2, 1].lazy.filter_map { |n| kpi_called(before.last(n).join(" ")) if before.size >= n }.first
    [name, "#{match[:word].downcase} #{match[:number]}#{match[:unit].to_s.start_with?('%') ? '%' : " #{match[:unit]}".rstrip}"] if name
  end

  def kpi_called(words)
    known = names.find { |name| name.casecmp?(words) }
    return known if known

    # "contribution margin" is worked out where the company reports its contribution
    part = words[/\A(.+) margin\z/i, 1]
    "#{names.find { |name| name.casecmp?(part) }} margin" if part && names.any? { |name| name.casecmp?(part) }
  end

  def names
    @names ||= begin
      base = Pundit.policy_scope(@user, Kpi).unscope(:order).where(portfolio_company_id: @company.id)
      (base.left_joins(:investor_kpi_mapping).distinct.pluck("investor_kpi_mappings.standard_kpi_name") + base.distinct.pluck("kpis.name")).compact_blank.uniq(&:downcase)
    end
  end

  # Every period of one KPI, read once however many times it was a target
  def results(name)
    @results[name] ||= begin
      rows = PortfolioKpiComparison.new(user: @user, kpis: [name], portfolio_company_ids: [@company.id], periods: PortfolioKpiComparison::MAX_PERIODS, skip_unknown: true).call
      rows.is_a?(Array) ? rows : []
    end
  end
end
