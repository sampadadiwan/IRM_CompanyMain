# frozen_string_literal: true

# What the boards of all our companies have asked their management for, in one list (board_requests).
#
# Why it exists (Dec 27, 2026): "which boards have asked for a recovery plan" and "what worries keep coming up across our boards" need every
# company's minutes. promises_and_results reads one company, and nine calls for one question is more than an assistant makes.
#
# The newest board papers of each company still held are read, and picked out by their wording alone (PortfolioPaperWords):
#   request    a sentence that asks management for something ("Management was asked to present a recovery plan")
#   follow up  one matter of a list the board wants progress on ("report progress against: fuel price swings; customer concentration")
#   concern    what the board "noted with concern"
# One row for the same matter however often it came up, with how many meetings asked. Unusual wording is missed, so the last row names the companies
# whose papers were read and gave nothing, and those with no board paper: silence is never "their board is happy". Short quotes only; nothing is stored.
class PortfolioBoardRequests < PortfolioCompanyReading
  include AssistantDocumentAccess
  include PortfolioPaperWords

  QUOTE_LENGTH = 240
  DEFAULT_MEETINGS = 4
  MAX_MEETINGS = 8
  # Each paper takes about a tenth of a second to read
  MAX_PAPERS = 60
  # How many are looked at for the newest ones, across every company
  MAX_CANDIDATES = 600
  MAX_ROWS = 60
  BOARD_PAPER = "LOWER(documents.name) LIKE '%board%' OR LOWER(documents.name) LIKE '%minutes%'"
  CONCERN = /\bnot(?:ed|es) with concern\b|\bexpressed (?:\w+ )?concerns?\b|\b(?:is|was|were) concerned (?:that|about|by)\b/i
  # "… to report progress against: one matter; another"
  MATTERS = /\b(?:progress|update|report)\b[^:]*:\s*(?<list>.+)\z/i
  OTHERS = "others"

  # @param meetings [Integer, nil] how many of each company's newest board papers are read
  def initialize(meetings: nil, **)
    super(**)
    @meetings = (meetings.presence || DEFAULT_MEETINGS).to_i.clamp(1, MAX_MEETINGS)
  end

  private

  # Text of papers, not prices or KPIs: the firm's KPI reports must be open to this user
  def rows
    raise Refused, "The firm's KPI reports are not open to you, and the board papers are filed with them." unless Pundit.policy(@user, KpiReport).index?

    @read = Hash.new { |all, id| all[id] = [] }
    @unreadable = []
    said = papers.flat_map { |id, document| statements(id, document) }
    found = said.group_by { |one| [one[:company_id], one[:kind], (one[:kind] == "concern" ? nil : same_words(one[:words]))] }.values.map { |same| row(same) }
    found = found.sort_by { |row| [-row[:times_asked], row[:portfolio_company], row[:request]] }
    found.first(MAX_ROWS) + [others(found)]
  end

  # ---- Which papers ----------------------------------------------------------------------------------------------------------------

  # The newest board papers of each company, those this user may open. Every company's in one query
  # @return [Array<Array(Integer, Document)>]
  def papers
    # Companies share what can be read in one answer: with forty of them it is the latest meeting of each
    each_company = [@meetings, MAX_PAPERS / @companies.size].min.clamp(1, @meetings)
    @fewer = each_company if each_company < @meetings
    chosen = candidates.group_by { |document| document.owner.portfolio_company_id }.flat_map do |id, filed|
      # One paper for a meeting: a second copy of the same minutes is not a second time of asking
      filed.uniq { |document| [document.owner.as_of, document.name] }.lazy.select { |document| document_visible?(document) }.first(each_company).map { |document| [id, document] }
    end
    @not_reached = chosen.drop(MAX_PAPERS).map(&:first).uniq
    chosen.first(MAX_PAPERS)
  end

  def candidates
    reports = Pundit.policy_scope(@user, KpiReport).unscope(:order).actuals.where(portfolio_company_id: @companies.keys)
    Pundit.policy_scope(@user, Document).unscope(:order).where(owner_type: "KpiReport", owner_id: reports.select(:id)).where(BOARD_PAPER)
          .joins("INNER JOIN kpi_reports board_reports ON board_reports.id = documents.owner_id").includes(:folder, :owner)
          .order("board_reports.as_of DESC, documents.name, documents.id").limit(MAX_CANDIDATES).to_a.reject(&:import_archive?)
  end

  # ---- What was said ----------------------------------------------------------------------------------------------------------------

  def statements(id, document)
    pages = AssistantDocumentText.call(document)
    unless pages
      @unreadable << "#{@companies[id]}, #{document.name}"
      return []
    end

    @read[id] << document
    found = paper_blocks(pages).flat_map { |block| sentences(block) }.flat_map { |sentence| kinds(sentence) }
    found.map { |kind, words| { company_id: id, kind:, words:, document: } }
  end

  def kinds(sentence)
    found = []
    found << ["concern", sentence] if sentence.match?(CONCERN)
    if sentence.match?(REQUEST)
      matters = sentence[MATTERS, :list]&.split(";").to_a.map { |matter| matter.squish.delete_suffix(".") }.compact_blank
      # "asked for the following: …" with nothing to split is the request itself
      found.concat(matters.many? ? matters.map { |matter| ["follow up", matter] } : [["request", sentence]])
    end
    found
  end

  def row(same)
    newest = same.max_by { |one| one[:document].owner.as_of }
    dates = same.map { |one| one[:document].owner.as_of.to_date }.uniq.sort
    id = newest[:company_id]
    { portfolio_company: @companies[id], portfolio_company_id: id, kind: newest[:kind], request: newest[:words].truncate(QUOTE_LENGTH), times_asked: dates.size,
      meetings_read: @read[id].map { |document| document.owner.as_of }.uniq.size, first_asked_for: dates.first.iso8601, last_asked_for: dates.last.iso8601,
      documents: same.map { |one| one[:document].name }.uniq.join("; "), note: note(dates, id), view_link: "/documents/#{newest[:document].id}", row_type: "company" }
  end

  # Dropped by the board, or answered: the papers do not say which
  def note(dates, id)
    latest = @read[id].map { |document| document.owner.as_of.to_date }.max
    "Not asked again in the latest papers read, for #{day(latest)}: they do not say why." if latest > dates.last
  end

  # Who was read and gave nothing, who has no board paper here, and what was not looked at
  def others(found)
    quiet = @read.keys - found.pluck(:portfolio_company_id)
    # A company whose only paper could not be read has one all the same: it is named with those
    none = @companies.keys - @read.keys - @not_reached - @companies.select { |_id, name| @unreadable.any? { |words| words.start_with?("#{name}, ") } }.keys
    words = [("No request found by its wording in the board papers of #{names(quiet)}: search them with find_in_company_documents before saying there is none." if quiet.any?),
             ("No board paper is filed with the KPI reports of #{names(none)}." if none.any?), ("Not read, too many companies at once: #{names(@not_reached)}." if @not_reached.any?),
             ("Only the #{@fewer} newest for each company #{@fewer == 1 ? 'was' : 'were'} read: pass fund_id, sector or fewer companies for more." if @fewer),
             ("Could not be read (a scan, or a file with no text): #{@unreadable.join('; ')}." if @unreadable.any?),
             ("Only #{MAX_ROWS} of #{found.size} are listed." if found.size > MAX_ROWS), "Companies sold are left out."].compact
    { portfolio_company: "Other companies", kind: nil, request: nil, times_asked: nil, note: words.join(" "), row_type: OTHERS }
  end

  def names(ids) = ids.map { |id| @companies[id] }.to_sentence.delete_suffix(".")
end
