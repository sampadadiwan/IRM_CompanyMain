# frozen_string_literal: true

# What the rows of a list are about, in names a person knows. "DealInvestor Bharat Pension Trust" does not say which deal, and
# "KpiReport 2956" says nothing. The records are loaded once for the whole list: one query for each kind of record and its fund, deal or investor.
#
# @example
#   names = RecordNames.new(notes)
#   names.for(note) # => { about: "DealInvestor Bharat Pension Trust", investor: "Bharat Pension Trust", deal: "Project Monsoon", fund: nil }
class RecordNames
  NOTHING = { about: nil, investor: nil, deal: nil, fund: nil }.freeze

  # What is loaded with each kind of record, so that naming it reads nothing more
  WITH = {
    "DealInvestor" => :deal, "CapitalCommitment" => :fund, "CapitalRemittance" => %i[fund capital_call], "CapitalDistributionPayment" => %i[fund capital_distribution],
    "CapitalCall" => :fund, "CapitalDistribution" => :fund, "KpiReport" => :portfolio_company, "PortfolioInvestment" => %i[fund investment_instrument],
    "ComplianceDuty" => { fund_compliance_pack: %i[fund compliance_pack_version] }, "Loan" => :fund, "FinancialStatement" => :fund,
    "SideLetterObligation" => { side_letter: { capital_commitment: %i[fund investor] } }, "InvestorKyc" => :investor
  }.freeze

  # @param type [String, nil] an owner_type as stored
  # @return [Class, nil] nil for a type that cannot be read: its class is gone, or it is one of the allocation engine's SQLite copies, which have no
  #   connection outside an allocation run and fail on the first query
  def self.class_for(type)
    klass = type.to_s.safe_constantize
    klass if klass.is_a?(Class) && klass < ApplicationRecord && !(klass <= ApplicationRecordSqlite)
  end

  # @return [String] a record in words: "Task 862" when it has no words of its own, never "#<Task:0x...>"
  def self.words_for(record)
    words = record.to_s
    words.blank? || words.start_with?("#<") ? "#{record.class.name.titleize} #{record.id}" : words
  end

  # @param rows [Array<ApplicationRecord>] rows with owner_type and owner_id
  # @param known [ApplicationRecord, nil] a record already loaded that many of the rows are on; it is not read again
  def initialize(rows, known: nil)
    @rows = rows
    @known = known
  end

  # @return [ApplicationRecord, nil] the record a row is filed on, already loaded
  def owner_of(row) = owners[[row.owner_type, row.owner_id]]

  # @return [Hash] about, investor, deal and fund; what does not apply is nil
  def for(row)
    return NOTHING if row.owner_id.nil?

    # What such a type points at cannot be looked up, so it is not said to be gone either
    return NOTHING.merge(about: "#{row.owner_type} #{row.owner_id}") unless self.class.class_for(row.owner_type)

    owner = owner_of(row)
    return NOTHING.merge(about: "a record that no longer exists (#{row.owner_type})") unless owner

    { about: "#{row.owner_type} #{title(owner)}", investor: investor(owner), deal: deal(owner), fund: fund(owner) }
  end

  private

  def owners
    @owners ||= @rows.select(&:owner_id).group_by(&:owner_type).each_with_object({}) do |(type, rows), found|
      klass = self.class.class_for(type)
      next unless klass

      ids = rows.map(&:owner_id).uniq
      if @known && WITH[type].nil? && type == @known.class.polymorphic_name && ids.delete(@known.id)
        found[[type, @known.id]] = @known
        next if ids.empty?
      end
      scope = klass.where(id: ids)
      scope = scope.includes(WITH[type]) if WITH[type]
      scope.to_a.each { |owner| found[[type, owner.id]] = owner }
    end
  end

  def title(owner)
    case owner
    when CapitalCommitment then "#{owner.investor_name}, folio #{owner.folio_id}"
    when CapitalRemittance then "#{owner.investor_name}, #{owner.capital_call&.name}"
    when CapitalDistributionPayment then "#{owner.investor_name}, #{owner.capital_distribution&.title}"
    when PortfolioInvestment then "#{owner.portfolio_company_name}, #{owner.investment_instrument}, bought or sold on #{I18n.l(owner.investment_date)}"
    when KpiReport then "#{owner.portfolio_company&.investor_name}, period to #{I18n.l(owner.as_of.to_date)}"
    when ComplianceDuty, CapitalCall, Deal, Fund, Loan then owner.name
    else self.class.words_for(owner)
    end
  end

  def investor(owner)
    return owner.investor_name if owner.respond_to?(:investor_name)

    owner.side_letter&.capital_commitment&.investor&.investor_name if owner.is_a?(SideLetterObligation)
  end

  def deal(owner)
    owner.is_a?(Deal) ? owner.name : (owner.deal&.name if owner.is_a?(DealInvestor))
  end

  def fund(owner)
    case owner
    when Fund then owner.name
    when ComplianceDuty then owner.fund_compliance_pack&.fund&.name
    when SideLetterObligation then owner.side_letter&.capital_commitment&.fund&.name
    when CapitalCommitment, CapitalRemittance, CapitalDistributionPayment, CapitalCall, CapitalDistribution, PortfolioInvestment, Loan, FinancialStatement then owner.fund&.name
    end
  end
end
