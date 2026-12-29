# ② Where to fix each failing name: the record behind the figure, for a reader who may open it. Looked up for all the
# names at once — two queries per type, none per row — and the page the link opens still checks its own policy.
#
#   Arun Mehta below the minimum      → the fund's commitments, filtered to Arun → "Open commitment"
#   Acme Foods over the concentration → the fund's investments, filtered to Acme → "Open investments"
#   Zen Labs with no IC note          → that investment's documents              → "Upload document" (E40)
#   a loan, for someone without loans → no link, and why (X13)
#   Arun's commitment, now deleted    → "Deleted since this run" (X12)
#
# Worked examples H15, E40, X12, X13 — openspec/changes/compliance-trust-and-daily-use/business-rules.md
class ComplianceFixLinks
  # modal: opens in the page's remote_modal frame
  Link = Struct.new(:label, :path, :icon, :tip, :modal, keyword_init: true)

  # Failing type → the records that prove it still exists: [model, the column a failing id is found in]
  RECORDS = {
    "investor" => ["CapitalCommitment", :investor_id], "commitments" => ["CapitalCommitment", :id],
    "investee" => ["PortfolioInvestment", :portfolio_company_id], "sector" => ["PortfolioInvestment", :sector],
    "portfolio_investments" => ["PortfolioInvestment", :id], "investor_kycs" => ["InvestorKyc", :id],
    "borrower" => ["Loan", :portfolio_company_id], "rating" => ["Loan", :rating], "seniority" => ["Loan", :seniority], "loans" => ["Loan", :id],
    "facility" => ["FundFacility", :id], "draw" => ["FundBorrowing", :id], "fund_borrowings" => ["FundBorrowing", :id]
  }.freeze

  LOAN_TYPES = %w[borrower rating seniority loans facility draw fund_borrowings].freeze

  # rows: ComplianceFailures rows · working: the result's working, which names the document input of a facts check
  def initialize(user, fund, rows, working: {})
    @user = user
    @fund = fund
    @rows = rows
    @working = working || {}
  end

  def for(row)
    return document_link(row) if row.code.present? || row.document_id.present?
    return nil unless openable?(row)

    record_link(row)
  end

  # X12: nothing left behind the name. A type this list does not know is never called deleted
  def deleted?(row)
    RECORDS.key?(row.type.to_s) && existing[row.type.to_s].exclude?(row.id.to_s)
  end

  private

  def routes = Rails.application.routes.url_helpers

  def openable?(row) = RECORDS.key?(row.type.to_s) && visible[row.type.to_s].include?(row.id.to_s)

  def record_link(row)
    case row.type.to_s
    when "investor"
      link("Open commitment", routes.capital_commitments_path(fund_id: @fund.id, filter: true, q: { investor_id_eq: row.id }), "This investor’s commitment to the fund")
    when "commitments" then link("Open commitment", routes.capital_commitment_path(row.id), "The commitment this check read")
    when "investee"
      link("Open investments", routes.portfolio_investments_path(fund_id: @fund.id, filter: true, q: { portfolio_company_id_eq: row.id }), "The fund’s investments in this company")
    when "sector"
      link("Open investments", routes.portfolio_investments_path(fund_id: @fund.id, filter: true, q: { sector_eq: row.id }), "The fund’s investments in this sector")
    when "portfolio_investments" then link("Open investment", routes.portfolio_investment_path(row.id), "The investment this check read")
    when "investor_kycs" then link("Open KYC", routes.investor_kyc_path(row.id), "The KYC this check read")
    when "loans" then link("Open loan", routes.loan_path(row.id), "The loan this check read")
    when "borrower", "rating", "seniority" then link("Open loans", routes.fund_loans_path(@fund), "The fund’s loans")
    else link("Open borrowings", routes.fund_fund_facilities_path(@fund), "What the fund itself owes")
    end
  end

  # A document check: what is wrong with the document decides the button
  def document_link(row)
    if @working["document_input"].present? && row.document_id
      reading = readings[row.document_id.to_i]
      return link("Open facts", routes.document_reading_path(reading), "Check what was read, then confirm it", icon: "file-text") if reading
      return nil unless editor?

      link("Enter facts", routes.new_document_reading_path(document_id: row.document_id, input_key: @working["document_input"]), "Type in what the document says", icon: "edit")
    elsif row.code == "not_signed" && row.document_id
      return nil unless editor?

      link("Mark signed", routes.new_document_signoff_path(document_id: row.document_id), "Record the date this paper copy was signed", icon: "signature", modal: true)
    elsif openable?(row)
      # E40: the record's own page is where its documents are uploaded
      opened = record_link(row)
      row.code == "missing" ? link("Upload document", opened.path, "Add the missing document on this record", icon: "upload") : opened
    end
  end

  def editor? = ComplianceAccess.editor?(@user)

  def link(label, path, tip, icon: "external-link", modal: false) = Link.new(label:, path:, tip:, icon:, modal:)

  def ids_by_type
    @ids_by_type ||= @rows.group_by { |r| r.type.to_s }.transform_values { |rows| rows.map(&:id) }
  end

  # The names whose records are still there, whoever may see them
  def existing
    @existing ||= found { |model, _type| model.all }
  end

  # The names whose records this reader may open
  def visible
    @visible ||= found do |model, type|
      # X13: loans have their own switch and roles on top of the fund's
      LOAN_TYPES.include?(type) && !loans_allowed? ? model.none : Pundit.policy_scope!(@user, model)
    end
  end

  def loans_allowed?
    @loans_allowed ||= LoanPolicy.new(@user, Loan.new(fund: @fund, entity_id: @fund.entity_id)).index?
  end

  # { "investor" => Set["12", "31"] }: one query per type, inside this fund (or this firm, for records without a fund)
  def found
    Hash.new { |h, type| h[type] = Set.new }.merge(
      ids_by_type.slice(*RECORDS.keys).to_h do |type, ids|
        name, column = RECORDS.fetch(type)
        model = name.constantize
        home = model.column_names.include?("fund_id") ? { fund_id: @fund.id } : { entity_id: @fund.entity_id }
        [type, yield(model, type).where(home).where(column => ids).unscope(:order).distinct.pluck(column).to_set(&:to_s)]
      end
    )
  end

  # The newest reading of each document for this check's input
  def readings
    @readings ||= DocumentReading.where(entity_id: @fund.entity_id, document_id: @rows.filter_map(&:document_id), input_key: @working["document_input"])
                                 .group(:document_id).maximum(:id)
  end
end
