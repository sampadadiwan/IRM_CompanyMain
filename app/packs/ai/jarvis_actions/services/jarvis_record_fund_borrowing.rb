# frozen_string_literal: true

# Money a fund drew on its own borrowing facility, as the Record draw popup saves it (FundBorrowingRecorder)
class JarvisRecordFundBorrowing < JarvisAction
  KEY = "record_fund_borrowing"
  LABEL = "Record money a fund borrowed"
  ABOUT = "records money a fund drew on a facility it already has."
  FIELDS = [
    Field.new(name: "fund_id", type: "id", label: "Fund", about: "the fund's id from a lookup", required: true),
    Field.new(name: "amount", type: "number", label: "Amount drawn", about: "in the facility's currency, in full", required: true),
    Field.new(name: "drawn_on", type: "date", label: "Date drawn", about: "YYYY-MM-DD", required: true),
    Field.new(name: "due_on", type: "date", label: "Repay by", about: "YYYY-MM-DD, only if said"),
    Field.new(name: "lender", type: "line", label: "Lender", about: "only when the fund has more than one facility")
  ].freeze
  def self.risk = "records money borrowed"
  def self.offered_to?(user) = JarvisLoanAction.offered_to?(user)
  def self.page_of(record, _inputs) = record.fund

  def problem
    return "That fund was not found, or you can't open it." unless fund
    return "#{fund.name} has no borrowing facility yet. Add it on the fund's Borrowing page first." if facilities.empty?
    return "#{fund.name} has more than one facility: #{names(facilities.map(&:lender_name))}. Say which lender." unless facility
    return "You can't record borrowing for #{fund.name}." unless policy_allows?(facility, :record?)

    result = trial { record(FundFacility.find(facility.id)) }
    "#{result.error}." unless result.ok?
  end

  def preview
    { "icon" => "cash", "tone" => "amber", "title" => "Record #{cash(cents)} borrowed by #{fund.name}", "desc" => "From #{facility.lender_name}, on #{day(inputs['drawn_on'])}",
      "changes" => [{ "label" => "Available", "before" => cash(available), "after" => cash(available - cents) }],
      "notes" => [("To be repaid by #{day(inputs['due_on'])}." if inputs["due_on"]), "This records the money. It does not move it."].compact,
      "sources" => [source(fund.name, LOOKED_UP), source(facility.lender_name, LOOKED_UP), source("Amount and date", HEARD)] }
  end

  def apply
    result = record(facility)
    raise Failed, "#{result.error}." unless result.ok?

    result.record
  end

  def figures = { "facility" => facility.id, "available" => available.to_s }

  # One draw on a fund's facility per plan: the second is judged by what the first leaves
  def subject = "FundBorrowing:#{inputs['fund_id']}"

  private

  def fund = defined?(@fund) ? @fund : (@fund = find_record("fund_id", Fund))

  def facilities = @facilities ||= Pundit.policy_scope!(user, FundFacility).where(fund_id: fund.id).order(:id).to_a

  def facility
    @facility ||= begin
      found = inputs["lender"] ? facilities.select { |row| row.lender_name.casecmp?(inputs["lender"]) } : facilities
      found.first if found.one?
    end
  end

  def cents = (inputs["amount"].to_d * 100).round

  def available = facility.limit_cents - facility.drawn_cents

  def cash(amount) = FundLedgerFormat.money(amount, facility.currency)

  def record(for_facility)
    FundBorrowingRecorder.draw(for_facility, { drawn_on: inputs["drawn_on"].to_date, due_on: inputs["due_on"]&.to_date, amount_cents: cents, client_token: SecureRandom.uuid }, user:)
  end
end
