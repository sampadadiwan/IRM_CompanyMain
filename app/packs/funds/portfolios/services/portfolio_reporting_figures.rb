# The reporting figures a fund's allocation run stored for a portfolio report's end date, as template fields per fund:
# `reporting` (the company's own figures) and `reporting_fund` (the fund's figures, read as KycDocGenerator reads them).
#
# Built once per company report or consolidated run; each of the two reads runs once, on first use, for every fund and
# company at once, so a report never reads per fund or per company. E14, E15
class PortfolioReportingFigures
  COLUMNS = %i[id fund_id parent_id name entry_type amount_cents reporting_date].freeze

  # @param entity_id [Integer] the companies' entity
  # @param fund_ids [Array<Integer>] the funds the report shows
  # @param company_ids [Array<Integer>] the portfolio companies the report shows
  # @param end_date [Date] the report's end date; only figures dated exactly this day count. E6, E7
  def initialize(entity_id:, fund_ids:, company_ids:, end_date:)
    @entity_id = entity_id
    @fund_ids = fund_ids
    @company_ids = company_ids
    @end_date = end_date
  end

  # The company's own figures in the fund, always a struct, empty when there are none. H1, E1, E2, E13
  def company(fund, portfolio_company)
    self.class.struct(self.class.fields(company_rows.fetch([fund.id, portfolio_company.id], []), fund))
  end

  # The fund's figures, company figures included and added over the companies, as in a KYC document. H2, E4, E5, E13
  def fund(fund)
    self.class.struct(self.class.fields(fund_rows.fetch(fund.id, []), fund))
  end

  # Rows in id order become one field each per name and type, the amounts added together; the field is named as KYC names
  # it. Two types sharing a field name: the one recorded last is kept. E10, E11, E16
  def self.fields(rows, fund)
    rows.group_by { |row| [row.name, row.entry_type] }.each_with_object({}) do |((name, entry_type), group), fields|
      entry = AccountEntry.new(name:, entry_type:, amount_cents: group.sum(&:amount_cents), fund:, reporting_date: group.first.reporting_date)
      fields[entry.template_field_name] = TemplateDecorator.decorate(entry)
    end
  end

  # Each field added over several `reporting` structs (one per company); a struct without the field adds nothing. H5, E12
  def self.total(structs)
    totals = {}
    structs.each do |struct|
      struct.object.to_h.each do |key, decorated|
        entry = decorated.object
        totals[key.to_s] ||= AccountEntry.new(name: entry.name, entry_type: entry.entry_type, amount_cents: 0, fund: entry.fund,
                                              reporting_date: entry.reporting_date)
        totals[key.to_s].amount_cents += entry.amount_cents
      end
    end
    struct(totals.transform_values { |entry| TemplateDecorator.decorate(entry) })
  end

  def self.struct(fields)
    TemplateDecorator.decorate(OpenStruct.new(fields))
  end

  private

  # Fund-level reporting figures recorded for the companies: not split per investor, the parent is the company. H1, E2, E3, E8
  def company_rows
    @company_rows ||= reporting_rows.where(parent_type: "Investor", parent_id: @company_ids, capital_commitment_id: nil)
                                    .group_by { |row| [row.fund_id, row.parent_id] }
  end

  # All fund-level reporting figures of the funds, as KycDocGenerator#add_reporting_entries reads them. H2, E3, E5, E8
  def fund_rows
    @fund_rows ||= reporting_rows.fund_entries.group_by(&:fund_id)
  end

  def reporting_rows
    AccountEntry.where(entity_id: @entity_id, fund_id: @fund_ids, rule_for: "Reporting", reporting_date: @end_date)
                .order(:id).select(*COLUMNS)
  end
end
