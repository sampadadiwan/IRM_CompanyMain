# ⑥ Lines a filed Form D up with what CapHive holds. A material difference makes the filing "Differs"; the rest is shown
# as information. It says what differs, never what to do about it.
# Worked examples H10, E18–E22, X8 — openspec/changes/us-spv-filings/business-rules.md
class FormDComparison
  EXEMPTION_CODES = { "506b" => "06b", "506c" => "06c" }.freeze
  IC_CODES = { "3c1" => "3C.1", "3c7" => "3C.7" }.freeze
  # An offering amount this far apart is material
  AMOUNT_TOLERANCE = BigDecimal("0.10")
  # Rule 506(b) allows 35 investors who are not accredited
  NON_ACCREDITED_LIMIT = 35

  # @return [Array<Hash>] { field, sec, ours, result }; result is match, differs, info or skipped
  def self.call(...)
    new(...).call
  end

  def initialize(filing:, form:, filed_on:)
    @filing = filing
    @fund = filing.fund
    @setting = @fund.spv_setting
    @offering = @fund.spv_offering
    @form = form
    @filed_on = filed_on
  end

  def call
    [cik, name, exemption, ic_exemption, first_sale, offering_amount, non_accredited, amount_sold, investors, filed_on_time]
  end

  private

  def row(field, sec, ours, result)
    { "field" => field, "sec" => sec.to_s, "ours" => ours.to_s, "result" => result }
  end

  def judged(field, sec, ours, same)
    row(field, sec, ours, same ? "match" : "differs")
  end

  def cik
    # Either the main issuer or a co-issuer on the same form
    judged("Issuer CIK", @form.ciks.map { |cik| ten_digits(cik) }.join(", "), ten_digits(@offering.cik), @form.ciks.include?(@offering.cik.to_i))
  end

  # Shown the same way on both sides, as the SEC writes it
  def ten_digits(cik)
    cik.to_s.rjust(10, "0")
  end

  def name
    judged("Issuer name", @form.issuer_name, @fund.name, plain(@form.issuer_name) == plain(@fund.name))
  end

  # "Northstar SPV I, L.L.C." and "NORTHSTAR SPV I LLC" are the same name
  def plain(name)
    name.to_s.downcase.delete(".").gsub(/[^a-z0-9]+/, " ").strip
  end

  def exemption
    return row("Federal exemption", "", "Not held", "skipped") if @setting.nil?

    claimed = EXEMPTION_CODES.select { |_, code| @form.exemptions.include?(code) }.keys
    judged("Federal exemption", labels(claimed, SpvTerms::EXEMPTIONS), @setting.exemption_label, claimed.include?(@setting.exemption))
  end

  def ic_exemption
    return row("Company Act exemption", "", "Not held", "skipped") if @setting.nil?

    claimed = IC_CODES.select { |_, code| @form.exemptions.include?(code) }.keys
    judged("Company Act exemption", labels(claimed, SpvTerms::IC_EXEMPTIONS), @setting.ic_exemption_label, claimed.include?(@setting.ic_exemption))
  end

  def labels(keys, names)
    keys.map { |key| names[key] }.join(", ").presence || "None claimed"
  end

  def first_sale
    judged("First sale date", @form.first_sale_on ? day(@form.first_sale_on) : "Yet to occur", day(@fund.first_sale_date),
           @form.first_sale_on == @fund.first_sale_date)
  end

  # E19, E20 — more than 10% apart, measured on the filed figure
  def offering_amount
    ours = @offering.offering_amount
    sec = @form.offering_amount
    # Nothing to compare: no figure on one side, or an SPV not kept in dollars
    return row("Total offering amount", sec ? dollars(sec) : "Indefinite", ours&.format || "Not entered", "skipped") if ours.nil? || sec.nil? || !usd?

    judged("Total offering amount", dollars(sec), dollars(ours.to_d), (ours.to_d - sec).abs <= sec * AMOUNT_TOLERANCE)
  end

  def non_accredited
    count = @form.non_accredited.to_i
    # CapHive holds no such count, so only the legal limit is checked
    row("Non-accredited investors", count, "Limit #{NON_ACCREDITED_LIMIT}", count > NON_ACCREDITED_LIMIT ? "differs" : "match")
  end

  def amount_sold
    row("Amount sold", @form.amount_sold ? dollars(@form.amount_sold) : "", @fund.committed_amount.format, "info")
  end

  # E18 — a new investor alone needs no amendment
  def investors
    row("Investors", @form.investors, SpvSale.current.where(fund_id: @fund.id).joins(:capital_commitment).distinct.count("capital_commitments.investor_id"), "info")
  end

  # E21
  def filed_on_time
    late = @filing.late_days(@filed_on)
    sec = late.positive? ? "Filed #{ActionController::Base.helpers.pluralize(late, 'day')} late" : day(@filed_on)
    row("Filed", sec, @filing.due_on ? "Due #{day(@filing.due_on)}" : "", "info")
  end

  def usd?
    @fund.currency == "USD"
  end

  def dollars(amount)
    Money.from_amount(amount, "USD").format
  end

  # Stored text, so one fixed format whoever reads it later
  def day(date)
    I18n.l(date, format: :email, locale: :en)
  end
end
