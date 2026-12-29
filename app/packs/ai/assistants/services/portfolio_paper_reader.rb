# frozen_string_literal: true

# Reads the papers one portfolio company filed with its KPI reports, once, for the lookups that work from their text: PortfolioPaperCheck and
# PortfolioPromises. PortfolioBoardPack hands the same reader to both, so that no file is opened twice.
#
# Only papers this user may open (DocumentPolicy#show?). The text is read, used and dropped: nothing is stored, and what leaves is what those two
# classes pick out of it.
class PortfolioPaperReader
  include AssistantDocumentAccess
  include PortfolioCompanyPapers

  # Reading a PDF takes up to half a second
  MAX_PAPERS = 12
  # How many are looked through for the newest periods' papers
  MAX_CANDIDATES = 100
  Paper = Struct.new(:name, :period_end, :period, :pages, :view_link, keyword_init: true)

  attr_reader :unreadable

  # @param company [Investor] already checked as one the user may see
  # @param period_end [Date, nil] only the papers of this period
  def initialize(user:, company:, period_end: nil)
    @user = user
    @company = company
    @period_end = period_end
    @unreadable = []
    @more = false
  end

  # @return [Array<Paper>] newest period first, only those with text
  def papers
    @papers ||= chosen.filter_map do |document|
      pages = AssistantDocumentText.call(document)
      if pages.nil?
        @unreadable << document.name
        next
      end
      Paper.new(name: document.name, period_end: paper_period(document), period: document.owner.period.to_s.downcase, pages:, view_link: "/documents/#{document.id}")
    end
  end

  # What was not looked at: "nothing differs" may only be said of what was read
  def not_read
    papers
    words = []
    words << "Could not be read (a scan, or a kind of file with no text): #{@unreadable.join(', ')}." if @unreadable.any?
    words << "Only the #{MAX_PAPERS} newest papers were read: pass as_of for an older period." if @more
    words.join(" ").presence
  end

  private

  def chosen
    filed = filed_papers(period_end: @period_end).where(owner_type: "KpiReport").includes(:folder, :owner).order(created_at: :desc, id: :desc).limit(MAX_CANDIDATES).to_a
    # A paper filed with a budget holds what is planned: its figures are not set against what happened
    filed.select! { |document| document.owner&.tag_list == "Actual" && !document.import_archive? }
    open = visible_documents(filed).sort_by { |document| [-paper_period(document).jd, document.name, document.id] }
    @more = open.size > MAX_PAPERS
    open.first(MAX_PAPERS)
  end
end
