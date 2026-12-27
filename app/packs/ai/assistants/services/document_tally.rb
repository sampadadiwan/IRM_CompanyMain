# frozen_string_literal: true

# How many documents there are of each kind (find_documents, view count): by the kind of record they are on, investor, folder, person or signing.
# Counted by the database from the documents DocumentFinder says this user may open; no document is loaded.
class DocumentTally
  GROUPS = %w[record_kind investor folder person signing].freeze
  MAX_GROUPS = 50
  ALL = "All together"
  KINDS = RecordFamily::WORDS.merge(
    "Investor" => "investors and portfolio companies", "Fund" => "funds", "Deal" => "deals", "FinancialStatement" => "financial statements and locked accounts",
    "PortfolioInvestment" => "our investments (purchases and sales)", "CapitalCommitment" => "investors' commitments", "DealInvestor" => "investors' rows on deals"
  ).freeze

  # @param finder [DocumentFinder]
  def initialize(user:, finder:, group_by: nil)
    @user = user
    @finder = finder
    @group_by = group_by.presence || "record_kind"
  end

  # @return [Array<Hash>, Hash] a row for each group, the largest first, then one for all; or { error: }
  def call
    return { error: "`#{@group_by}` is not one of: #{GROUPS.join(', ')}." } unless GROUPS.include?(@group_by)
    return by_investor if @group_by == "investor"

    counted = public_send(:"by_#{@group_by}").sort_by { |name, number| [-number, name] }
    rows = counted.first(MAX_GROUPS).map { |name, number| { counted_by: name, documents: number, note: nil } }
    rows << { counted_by: ALL, documents: @finder.total, note: notes(counted) }
  end

  def by_record_kind = documents.group(:owner_type).count.each_with_object(Hash.new(0)) { |(type, number), sums| sums[kind(type)] += number }

  def by_folder
    counts = documents.group(:folder_id).count
    paths = Folder.where(id: counts.keys).pluck(:id, :full_path).to_h
    counts.each_with_object(Hash.new(0)) { |(id, number), sums| sums[paths[id] || "no folder"] += number }
  end

  def by_person
    counts = documents.group(:user_id).count
    names = User.where(id: counts.keys).pluck(:id, :first_name, :last_name).to_h { |id, *parts| [id, parts.join(" ").squish] }
    counts.each_with_object(Hash.new(0)) { |(id, number), sums| sums[names[id] || "not recorded"] += number }
  end

  def by_signing
    signed = documents.where(DocumentFinder::SIGNED).count
    waiting = documents.where("NOT #{DocumentFinder::SIGNED}").where(DocumentFinder::WAITING, yes: true).count
    { "signed" => signed, "waiting for a signature" => waiting, "not signed" => @finder.total - signed - waiting }
  end

  private

  def documents = @finder.documents

  def kind(type) = type.nil? ? "no record" : KINDS.fetch(type) { type.titleize.downcase.pluralize }

  def notes(counted)
    words = [@finder.limited_to, "Files kept for the assistants' own set-up are left out, and so are deleted documents."]
    words << "#{counted.size - MAX_GROUPS} smaller groups are not shown." if counted.size > MAX_GROUPS
    words.compact.join(" ")
  end

  # Every investor of the fund, those with no document too: "who has nothing filed" is the question
  def by_investor
    fund = @finder.family&.record
    return { error: "Counting by investor needs the fund: record_type \"Fund\" and its record_id." } unless fund.is_a?(Fund)
    return { error: "Only a company admin can count documents by investor: this user may open some of them, and a count of those would read as the whole." } unless @finder.admin?

    ids = Pundit.policy_scope(@user, CapitalCommitment).unscope(:order, :select).where(fund_id: fund.id).distinct.pluck(:investor_id)
    # The other filters stay (a tag, a name); the documents are looked for on each investor: in this fund, and its own (its KYCs, its rows on deals)
    counts = RecordFamily.count_by_investor(@finder.of_the_firm.documents, ids, fund:)
    summary(fund, Investor.where(id: ids).pluck(:id, :investor_name).map { |id, name| [name, counts[id].to_i] }.sort_by { |name, number| [-number, name] })
  end

  def summary(fund, list)
    with, without = list.partition { |_name, number| number.positive? }
    { fund: fund.name, investors_in_the_fund: list.size, investors_with_a_document: with.size, investors_with_none: without.size,
      documents_of_each: with.first(MAX_GROUPS).map { |name, number| "#{name}: #{number}" }, names_with_none: without.first(MAX_GROUPS).map(&:first),
      more_names_not_listed: (true if [with.size, without.size].max > MAX_GROUPS),
      counted_on: "the investor, its commitment and payments in this fund, its KYCs and its rows on deals; not its other funds" }.compact
  end
end
