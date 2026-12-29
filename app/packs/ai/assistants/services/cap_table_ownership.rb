# frozen_string_literal: true

# Our share of a company beyond "who holds what today" (get_cap_table, view): how it moved round by round, what a new round would do to it,
# whether the cap table agrees with what our funds hold, and which companies have no cap table at all.
#
# Why it exists (Dec 27, 2026): get_cap_table answers one table at a time. "How much were we diluted in Series B?" took one lookup for each round
# and a subtraction, and "what if they raise 100 crore?" was worked out by the model from rounded percentages.
#
# The tables are CapTableReading's, so every share here is the one on the cap table screen. A cap table line belongs to a round for good, so a
# share sold later shows only if the sale was entered: as a line with a minus quantity in the round of the sale, as firms do.
# Voting rights, liquidation preferences and anti-dilution terms are in no cap table: that is said, and never worked out.
class CapTableOwnership
  # view against_holdings: what needs looking at first
  ORDER = ["does not agree", "no line marked as ours", "no cap table", "cannot be compared", "agrees"].freeze
  # One company at a time
  COMPANY_VIEWS = %w[over_rounds new_round].freeze
  # Any number of companies
  VIEWS = [*COMPANY_VIEWS, "against_holdings"].freeze
  NOT_HERE = "Voting rights, liquidation preferences and anti-dilution terms are not recorded in a cap table."
  GROUPS = { "founders" => /founder/i, "employees" => /employee|esop/i }.freeze
  MAX_COMPANIES = 60

  class Refused < StandardError; end

  def initialize(user:, view:, portfolio_company_id: nil, raise_amount: nil, pre_money: nil)
    @user = user
    @view = view
    @company_id = portfolio_company_id
    @raise_amount = raise_amount
    @pre_money = pre_money
  end

  # @return [Array<Hash>, Hash] the rows, or { error: } in words the model can act on
  def call
    # What we own and what we would pay is the firm's own business, and the Investments screen needs its own access (InvestmentPolicy#index?)
    return { error: "This is for the firm's own team." } if @user.curr_role_investor?
    return { error: "Cap tables are not open to this user." } unless Pundit.policy(@user, Investment).index?
    raise Refused, "raise_amount and pre_money are only for view new_round." if @view != "new_round" && [@raise_amount, @pre_money].any?(&:present?)

    @view == "against_holdings" ? against_holdings : for_one_company
  rescue Refused => e
    { error: e.message }
  rescue PortfolioHoldingFigures::TooMany
    { error: "That is too many purchases and sales to read at once." }
  end

  private

  def for_one_company
    raise Refused, "view #{@view} is about one company: pass portfolio_company_id." if @company_id.blank?

    @company = AssistantRecordAccess.find(@user, companies, @company_id)
    raise Refused, "Portfolio Company not found or access denied" unless @company

    @reading = CapTableReading.new(company: @company)
    raise Refused, "No cap table is recorded for #{@company.investor_name}, so our share is not known." if @reading.rounds.empty?

    @view == "new_round" ? new_round : over_rounds
  end

  def companies = Pundit.policy_scope(@user, Investor).portfolio_companies

  # ---- Round by round ---------------------------------------------------------------------------------------------------------

  def over_rounds
    own_lines = own_lines_of([@company.id])
    dates = Investment.where(portfolio_company_id: @company.id).group(:funding_round).minimum(:investment_date)
    @ever_ours = @reading.rounds.any? { |round| @reading.lines_as_at(round).any?(&:own?) }
    before = before_round = nil
    rows = @reading.rounds.each_with_index.map do |round, at|
      lines = @reading.lines_as_at(round)
      row = round_row(round, dates[round], lines, before)
      row[:note] = [round_note(row[:our_share_percent], before, lines, [round, before_round]), sum_note(lines)].compact.join(" ").presence
      # Which of our funds holds it: the names on our own lines up to this round
      row[:held_by] = by_fund(own_lines.select { |line| @reading.rounds.first(at + 1).include?(line[:round]) }, lines)
      before = lines
      before_round = round
      row
    end
    rows.last[:note] = [rows.last[:note], NOT_HERE].compact.join(" ")
    rows
  end

  def round_row(round, date, lines, before)
    ours = share_of(lines, &:own?)
    was = share_of(before, &:own?) if before
    total = units_of(lines)
    { portfolio_company: @company.investor_name, round:, round_date: date&.iso8601, our_share_percent: ours, change_in_points: (points(was, ours) if before),
      our_units: (units_of(lines.select(&:own?)) if @reading.units_in?(round)), units_in_company: (total if @reading.units_in?(round)),
      units_added: ((total - units_of(before)).round(2) if before && @reading.units_in?(round)), founders_percent: share_of(lines) { |line| group_of(line) == "founders" },
      employees_percent: share_of(lines) { |line| group_of(line) == "employees" }, others_percent: share_of(lines) { |line| group_of(line) == "others" }, held_by: nil,
      note: nil, view_link: "/investors/#{@company.id}" }
  end

  # Percentages typed in on upload are shown as typed, whatever they come to
  def sum_note(lines)
    sum = lines.sum(&:share).to_f.round(1)
    "The percentages of this round add up to #{sum}%, not 100%, so its shares need checking." if lines.any? && (sum - 100).abs > 1
  end

  # A share that fell while no unit of ours was sold was thinned by new units
  def round_note(ours, before, lines, rounds)
    was = share_of(before, &:own?) if before
    return (@ever_ours ? "We held nothing yet." : "No line in the cap table is marked as ours.") if lines.none?(&:own?) && before.to_a.none?(&:own?)
    # A round uploaded as percentages holds no units: 12 (percent) is not fewer than 6,150,000 (units)
    return if was.nil? || !was.positive? || !rounds.all? { |round| @reading.units_in?(round) }

    sold = units_of(lines.select(&:own?)) < units_of(before.select(&:own?))
    return "Our own units went down here." if sold

    "Our share fell because new units went to others: none of ours were sold." if ours < was
  end

  def group_of(line) = line.own? ? "ours" : GROUPS.find { |_name, pattern| line.category.to_s.match?(pattern) }&.first || "others"

  # The share of the table as the screen has it, unrounded
  def exact(lines, &) = lines.select(&).sum(0.to_d, &:share)

  def share_of(lines, &) = rounded(exact(lines, &))

  def rounded(share) = share.to_d.round(2).to_f

  # Between the two shares as shown, so that the three figures of a row add up
  def points(before, after) = (after.to_d - before.to_d).round(2).to_f

  def units_of(lines) = lines.sum(0.to_d, &:diluted).round(2).to_f

  # ---- Which fund holds our part --------------------------------------------------------------------------------------------------

  # The cap table screen folds our lines into one under the firm's name; the lines themselves name the fund
  # units is what a line comes to once converted, held what is held today: a convertible has both (GenerateCapTable's rule)
  # @return [Array<Hash>] { company_id:, name:, round:, units:, held: }
  def own_lines_of(company_ids)
    lines = Pundit.policy_scope(@user, Investment).unscope(:order).where(portfolio_company_id: company_ids, category: "Self")
    lines.group(:portfolio_company_id, :investor_name, :funding_round, :investment_type).pluck(:portfolio_company_id, :investor_name, :funding_round, :investment_type, Arel.sql("SUM(quantity)"), Arel.sql("SUM(instrument_quantity)"))
         .map { |company_id, name, round, type, units, instruments| { company_id:, name:, round:, units: units.to_d, held: (type == "Equity" ? units : instruments).to_d } }
  end

  # "Fund I 8.29%, Fund II 0.9%". Left out when our part comes from an upload, which these lines do not hold
  def by_fund(own, lines)
    total = lines.sum(0.to_d, &:diluted)
    return unless own.any? && total.positive? && own.sum { |line| line[:units] }.round(2) == lines.select(&:own?).sum(0.to_d, &:diluted).round(2)

    sums = own.group_by { |line| line[:name] }.transform_values { |same| same.sum { |line| line[:units] } }.reject { |_name, units| units.zero? }
    sums.sort_by { |_name, units| -units }.map { |name, units| "#{name} #{rounded(units / total * 100)}%" }.join(", ").presence
  end

  # ---- A new round ----------------------------------------------------------------------------------------------------------------

  # New money buys raise / (pre-money + raise) of the company, and everybody who does not take part keeps the rest in the same proportions
  def new_round
    raising = amount(@raise_amount, "raise_amount")
    pre = amount(@pre_money, "pre_money")
    @lines = @reading.latest_lines
    sum = @lines.sum(&:share)
    raise Refused, "The percentages of this cap table add up to #{sum.to_f.round(1)}%, so nothing can be worked out from it." if (sum - 100).abs > 1

    @kept = pre / (pre + raising)
    @raising = raising
    rows = %w[ours founders employees others].filter_map { |group| stake_row(group) }
    rows << { holder: "New investors", share_now_percent: 0.0, share_after_percent: rounded((1 - @kept) * 100), change_in_points: rounded((1 - @kept) * 100), amount_to_keep_share: nil, units_now: nil, row_type: "holder" }
    rows << round_total(raising, pre)
    # The cap table's own currency, when it has one: the amounts were given by the user, without one
    currencies = Investment.where(portfolio_company_id: @company.id).distinct.pluck(:currency).compact_blank
    rows.map { |row| { portfolio_company: @company.investor_name, currency: (currencies.first if currencies.one?) }.merge(row).merge(note: row[:note], view_link: "/investors/#{@company.id}") }
  end

  def stake_row(group)
    lines = @lines.select { |line| group_of(line) == group }
    share = exact(lines) { true }
    return ({ holder: @company.entity.name, share_now_percent: nil, share_after_percent: nil, change_in_points: nil, amount_to_keep_share: nil, units_now: nil, row_type: "ours", note: "No line in the cap table is marked as ours." } if group == "ours") if lines.empty?

    { holder: { "ours" => "#{@company.entity.name} (us)", "others" => "Other investors" }.fetch(group, group.capitalize), share_now_percent: rounded(share), share_after_percent: rounded(share * @kept),
      change_in_points: points(rounded(share), rounded(share * @kept)), amount_to_keep_share: (share / 100 * @raising).round(2).to_f, units_now: (units_of(lines) if units?), row_type: (group == "ours" ? "ours" : "holder") }
  end

  def units? = @reading.units_in?(@reading.rounds.last)

  def round_total(raising, pre)
    total = @lines.sum(0.to_d, &:diluted)
    price = (pre / total).round(2).to_f if units? && total.positive?
    { holder: "Total", share_now_percent: 100.0, share_after_percent: 100.0, change_in_points: 0.0, amount_to_keep_share: nil, units_now: (total.round(2).to_f if units?), row_type: CapTableReading::TOTAL,
      raise_amount: raising.to_f, pre_money: pre.to_f, post_money: (pre + raising).to_f, price_per_unit: price,
      note: "A what-if, from the fully diluted cap table as at #{@reading.rounds.last}. It takes all of the money to be new units, bought by others, with no change to the employee pool. " \
            "amount_to_keep_share is what each would have to put in to stay where it is; whether they have the right to is not recorded here. #{NOT_HERE}" }
  end

  def amount(given, name)
    raise Refused, "view new_round needs raise_amount and pre_money, both in full (100 crore is 1000000000) and in one currency. Ask for the one that was not given." if given.to_s.blank?

    number = Float(given.to_s, exception: false)
    raise Refused, "#{name} must be a number above 0." unless number&.finite? && number.positive?

    number.to_d
  end

  # ---- Against what our funds hold ---------------------------------------------------------------------------------------------------

  # Every company we hold or have a cap table of: our units there against the units of our funds, fund by fund
  def against_holdings
    @names = asked_companies
    held = units_held
    lines = own_lines_of(@names.keys).group_by { |line| line[:company_id] }
    tables = with_table
    ids = (held.keys | tables.to_a) & @names.keys
    raise Refused, "Nothing is held today, and there is no cap table, for what was asked." if ids.empty?

    rows = ids.map { |id| compared(id, held.fetch(id, {}), lines.fetch(id, []), tables.include?(id)) }
    # What needs looking at first, and the count of each result, so that nobody counts a cut list
    rows = rows.sort_by { |row| [ORDER.index(row[:result]), row[:portfolio_company]] }
    rows.first[:note] = [rows.first[:note], "#{rows.size} companies: #{rows.pluck(:result).tally.map { |result, count| "#{count} #{result}" }.join(', ')}."].compact.join(" ") if rows.many?
    rows.first(MAX_COMPANIES)
  end

  def asked_companies
    scope = companies.unscope(:order)
    return scope.pluck(:id, :investor_name).to_h if @company_id.blank?

    company = AssistantRecordAccess.find(@user, companies, @company_id)
    company ? { company.id => company.investor_name } : raise(Refused, "Portfolio Company not found or access denied")
  end

  # company id => { fund name => units held today }, through the user's own access to investments
  def units_held
    figures = PortfolioHoldingFigures.new(user: @user)
    today = figures.at(Time.zone.today)
    figures.holdings.values.each_with_object({}) do |holding, found|
      units = today[holding.id]&.units.to_d
      next unless units.positive? && @names.key?(holding.company_id)

      (found[holding.company_id] ||= Hash.new(0.to_d))[figures.funds[holding.fund_id].name] += units
    end
  end

  def with_table
    [Investment, ShareholderPosition].flat_map { |model| model.unscope(:order).where(portfolio_company_id: @names.keys).distinct.pluck(:portfolio_company_id) }.to_set
  end

  def compared(id, held, own, table)
    listed = own.group_by { |line| line[:name] }.transform_values { |same| same.sum { |line| line[:held] } }
    difference = listed.values.sum - held.values.sum
    result, note = verdict(held, listed, difference, table, id)
    # Set against part of what we hold, a right cap table would look wrong
    held, difference = nil if hidden.include?(id)
    { portfolio_company: @names[id], result:, our_units_in_cap_table: (listed.values.sum.to_f if own.any?), units_our_funds_hold: held&.values&.sum&.to_f, difference: (difference.to_f if own.any? && difference),
      by_fund: (by_fund_words(held, listed, table) if held), note:, view_link: "/investors/#{id}" }
  end

  def verdict(held, listed, difference, table, id)
    return ["no cap table", "No cap table is recorded, so our share of the company is not known."] unless table
    return ["cannot be compared", "You do not see every investment our funds have made in this company, so their units cannot be set against the cap table."] if hidden.include?(id)

    if listed.empty?
      return ["cannot be compared", "The cap table was uploaded whole: our line there is not split by fund, so compare it on the cap table screen."] if uploaded.include?(id)

      return ["no line marked as ours", "None of the cap table's lines is marked as the firm's own."]
    end
    return ["does not agree", "The cap table and our funds' records give different units. Neither is known to be the right one."] unless difference.zero?

    names = held.keys | listed.keys
    return ["agrees", nil] if names.all? { |name| held[name].to_d == listed[name].to_d }

    ["agrees", "The totals agree. Fund by fund they do not, or the cap table does not use the funds' names."]
  end

  # Companies in which our funds have purchases or sales this user may not see: cap table lines are the whole firm's
  def hidden
    @hidden ||= PortfolioInvestment.unscope(:order).where(portfolio_company_id: @names.keys).where.not(id: Pundit.policy_scope(@user, PortfolioInvestment).unscope(:order).select(:id))
                                   .distinct.pluck(:portfolio_company_id).to_set
  end

  def uploaded = @uploaded ||= ShareholderPosition.approved.unscope(:order).where(portfolio_company_id: @names.keys).distinct.pluck(:portfolio_company_id).to_set

  def by_fund_words(held, listed, table)
    return held.map { |name, units| "#{name}: #{units_words(units)} held" }.join("; ").presence unless table

    (listed.keys | held.keys).map { |name| "#{name}: #{units_words(listed[name])} in the cap table, #{units_words(held[name])} held" }.join("; ").presence
  end

  def units_words(units) = units.to_d.zero? ? "none" : ActiveSupport::NumberHelper.number_to_delimited(units.to_d.round(2).to_s("F").delete_suffix(".0"))
end
