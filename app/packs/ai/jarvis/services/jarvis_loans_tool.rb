# frozen_string_literal: true

# `loans`: Jarvis's one lookup for a debt fund's loans. It picks one of the loan lookups by `about` and passes the answer on, as `explain` does
# (JarvisExplainTool, which this builds on: same money and dates in words, same handling of errors). One declaration and not fourteen, because
# every declaration is sent to the voice model with each session.
#
# Access is the underlying lookup's: only those McpToolRegistry offers this user today, read through the user's Pundit scope. The declaration
# itself is given only to a user who can see at least one loan. That is asked once, when a session's declarations are built, never per question.
#
# The arguments, their descriptions and what is required are the lookups' own, read from the MCP ontology: nothing is listed twice here.
module JarvisLoansTool
  NAME = "loans"

  # about => the lookup that answers it, what is already decided for it (`with`), its main list (`list`), and when to pick it.
  # `keeps` is an answer about one thing, whose list keeps its own name: a loan's decisions are not "the rows"
  ABOUT = {
    "list" => { tool: "list_loans", list: "loans", when: "which loans are overdue, in default, on watch, waiting for approval, or all, with what is outstanding" },
    "one_loan" => { tool: "get_loan", list: "credit_decisions", keeps: true, when: "one loan's terms, what is still open on draft terms, draws, position, covenants and decisions" },
    "payments" => { tool: "list_loan_payments", list: "payments", when: "payments due, late or paid, in a date range" },
    "why_payment" => { tool: "explain_loan_payment", list: "payments", when: "why one payment is its amount, or why a borrower owes it" },
    "receipts" => { tool: "list_loan_receipts", list: "receipts", when: "money received and what it settled" },
    "income" => { tool: "get_loan_income", list: "loans", when: "interest earned, received and still to come, by month" },
    "attention" => { tool: "list_loan_attention", list: "items", when: "what needs attention, most urgent first, and whether the daily loan run went through" },
    "why_not" => { tool: "why_no_loan_action", list: "reasons", keeps: true, when: "why something can't be done on a loan" },
    "period_close" => { tool: "get_loan_period_close", list: "stopped_by", keeps: true, when: "what stops the next period close; for when a period was closed and by whom, pass its last day as period_to (the last closed one ends the day before the open one begins)" },
    "own_borrowing" => { tool: "get_fund_borrowing", list: "facilities", keeps: true, when: "the fund's own bank line: drawn, free, repay by" },
    "book" => { tool: "loan_book", list: %w[borrowers loans floating_loans],
                when: "the book as a whole, by view: lent since the start, shares, left to draw, value against owed, maturities, losses, a change of rate" },
    "payment_record" => { tool: "loan_payment_record", list: "borrowers", when: "who keeps paying late, who never did" },
    "covenants" => { tool: "loan_covenants_and_decisions", with: { "view" => "covenants" }, drop: %w[show], list: "covenants", when: "tests coming, missing results, breaches, waivers, room left" },
    "decisions" => { tool: "loan_covenants_and_decisions", with: { "view" => "decisions" }, drop: %w[sort], list: "decisions", when: "credit decisions, who asked and who decided" },
    "cash_plan" => { tool: "loan_cash_plan", list: "months", when: "money due in by month against money to lend and the fund's own repayments" }
  }.freeze

  INTRO = "Look up the loans a debt fund has made to borrowers. Use it for any question about loans, borrowers, lending or the fund's bank line. " \
          "Leave fund_id out when only one fund has loans. Find loan_id with about list and the borrower's name. Say amounts and dates as they are returned: they are already " \
          "in the words to say. Never add amounts in different currencies, and never work out interest, shares or days yourself. A total is only the one returned. " \
          "For three or more rows, say the main one and call show_table. It only reads: to change something, use suggest_plan if you have it and it lists that action. Otherwise say that it is done on the loan's page. " \
          "For the fund's saved loan ratios (running yield, loss rate, at risk) use list_fund_ratios. about: "
  # Ids and links are for finding and opening a record; they are not said
  LINK_TAB = /\?.*\z/

  class Tool < JarvisExplainTool::Tool
    # @param offered [Array<String>] the MCP lookups this user is offered today
    def initialize(user, entity, session, offered)
      super
      @name = NAME
      @abouts = ABOUT.select { |_, spec| offered.include?(spec[:tool]) }.keys
    end

    def description = INTRO + @abouts.map { |about| "#{about} = #{ABOUT.fetch(about)[:when]}" }.join("; ")

    # Every argument of the lookups offered, each named once, with the kinds that take it
    def parameters_schema
      takers = Hash.new { |hash, key| hash[key] = [] }
      @abouts.each { |about| params_of(about).each { |name, spec| takers[name] << [about, spec] } }
      properties = takers.transform_values { |uses| property(uses) }
      { "type" => "object", "properties" => { "about" => { "type" => "string", "enum" => @abouts, "description" => "What to look up" }, **properties }, "required" => ["about"] }
    end

    # @return [String, nil] why it cannot be answered, in words the model can act on (nothing is used up)
    def check(args)
      about = args["about"].to_s
      return "about must be one of: #{@abouts.join(', ')}" unless @abouts.include?(about)

      taken = params_of(about).keys
      unknown = args.keys - ["about", *taken]
      return "about #{about} does not take #{unknown.join(', ')}. It takes: #{taken.join(', ')}" if unknown.any?

      given, problem = limited(about, args)
      return problem if problem

      missing = (definition(about).required_params - ABOUT.fetch(about)[:with].to_h.keys).select { |key| given[key].blank? }
      return if missing.empty?

      return only_fund.last if missing == ["fund_id"]

      "about #{about} needs #{missing.join(' and ')}.#{' Find the loan with about list first.' if missing.include?('loan_id')}"
    end

    def execute(**args)
      args = args.stringify_keys
      about = args["about"]
      spec = ABOUT.fetch(about)
      given, problem = limited(about, args)
      return { "error" => problem, "rows" => [] } if problem

      data = run(spec[:tool], given.merge(spec[:with].to_h))
      return { "error" => data["error"].to_s, "rows" => [] } if data["error"].present?

      list = Array(spec[:list]).find { |key| data[key].is_a?(Array) && data[key].any? && data[key].all?(Hash) }
      # The main list is called rows, as in any lookup: the runner then counts its rows, not the whole answer as one
      spoken = said(list && !spec[:keeps] ? data.except(list).merge("rows" => data[list]) : data)
      { "data" => spoken, "rows" => list ? table_rows(data[list]) : [], "figures" => figures(data) }
    end

    private

    def definition(about) = McpOntology.tool(ABOUT.fetch(about)[:tool])

    # What the lookup takes, less what `about` has decided
    def params_of(about)
      spec = ABOUT.fetch(about)
      definition(about).input_schema[:properties].deep_stringify_keys.except(*spec[:with].to_h.keys, *spec[:drop])
    end

    # The same name can mean something else to another lookup (status of a loan, of a payment), so each meaning is given with its kinds
    def property(uses)
      meanings = uses.group_by { |_, spec| in_our_names(spec["description"].to_s.squish) }.map { |words, same| [same.map(&:first).join(", "), words] }
      # An enum is kept only when one lookup takes the name
      uses.first.last.slice("type", "format", *("enum" if uses.one?)).merge("description" => meanings.map { |abouts, words| "#{abouts}: #{words}" }.join(" | "))
    end

    # The descriptions name lookups Jarvis reaches through `about`
    def in_our_names(words) = words.gsub(/\b(list_loans|list_loan_payments)\b/) { |tool| "about #{ABOUT.key(ABOUT.values.find { |spec| spec[:tool] == tool })}" }

    # ---- Which fund, and "This page" -----------------------------------------------------------------------------------------

    # The arguments with the page's fund or loan put in, or the firm's only debt fund when the lookup must have one
    # @return [Array(Hash, String)] [arguments, nil] or [nil, why not]
    def limited(about, args)
      given = args.except("about").reject { |_, value| value.nil? || value == "" }
      if @page_scope
        given, problem = on_the_page(params_of(about).keys, given)
        return [nil, problem] if problem
      end
      given = given.merge("fund_id" => only_fund.first.id) if needs_fund?(about, given) && only_fund.first
      [given, nil]
    end

    # Income is for a loan or for a fund, and its lookup asks for one of the two
    def needs_fund?(about, given) = given["fund_id"].blank? && (definition(about).required_params.include?("fund_id") || (about == "income" && given["loan_id"].blank?))

    # As JarvisPageScope does for the lookups it knows: the page's record is put in, and another record is refused, never swapped
    def on_the_page(taken, given)
      id = @page_scope["id"].to_i
      key = { "Fund" => "fund_id", "Loan" => "loan_id" }[@page_scope["type"].to_s]
      return [nil, JarvisPageScope.refusal_for(@page_scope)] if key.nil?

      other = [nil, JarvisPageScope.other_record_refusal(@page_scope)]
      return other if given[key].present? && given[key].to_i != id
      # One loan or purchase was named: it must be the page's own
      return on_page_records?(given) ? [given, nil] : other if given.values_at("loan_id", "portfolio_investment_id").any?(&:present?)
      return [nil, JarvisPageScope.refusal_for(@page_scope)] if taken.exclude?(key)

      # Asked about the page's loan, the fund beside it adds nothing and some lookups take only one of the two
      [(key == "loan_id" ? given.except("fund_id") : given).merge(key => id), nil]
    end

    def on_page_records?(given)
      { "loan_id" => "Loan", "portfolio_investment_id" => "PortfolioInvestment" }.all? do |key, type|
        next true if given[key].blank?

        record, = McpRecordLookup.find(@user, type, given[key])
        # One that can't be found is left to the lookup, which says so
        record.nil? || on_page?(record)
      end
    end

    # @return [Array(Fund, String)]
    def only_fund = @only_fund ||= LoanLookup.fund_for(LoanBookTool, @user, nil)

    # ---- What is said and drawn ----------------------------------------------------------------------------------------------

    # The loan lookups write money as { amount:, currency: }
    def money?(value) = value.is_a?(Hash) && value.keys.sort == %w[amount currency]

    def said(value)
      return super unless money?(value)

      # A small amount is said in full, as in the other lookups
      JarvisSpokenMoney.say(BigDecimal(value["amount"].to_s), value["currency"], style: rules.amount_style, decimals: rules.spoken_decimals)
    end

    # Every row with the same columns: money as the tables write it, lists of amounts side by side, nothing else that is nested
    def table_rows(list)
      rows = list.map { |row| row.transform_values { |value| cell(value) }.compact.merge("view_link" => row["view_link"].to_s.sub(LINK_TAB, "").presence).compact }
      columns = rows.flat_map(&:keys).uniq
      rows.map { |row| columns.index_with { |column| row[column] } }
    end

    def cell(value)
      return FundLedgerFormat.money((BigDecimal(value["amount"].to_s) * 100).round, value["currency"]) if money?(value)
      return value.map { |inner| cell(inner) }.join(", ") if value.is_a?(Array) && value.any? && value.all? { |inner| money?(inner) || plain?(inner) }

      value if plain?(value)
    end
  end

  module_function

  # @param offered [Array<String>] names of the MCP lookups the user is offered
  # @param session [JarvisSession, nil] nil while the declarations are built: only then is it asked whether there is a loan to talk about
  # @return [Hash{String => Tool}] empty for a user who can't be answered about loans
  def for(user:, entity:, session:, offered:)
    # No query at all for a firm without debt funds, an investor or an advisor
    return {} unless ABOUT.each_value.any? { |spec| offered.include?(spec[:tool]) }
    return {} if session.nil? && !any_loan?(user)

    { NAME => Tool.new(user, entity, session || JarvisSession.new(created_at: Time.current), offered) }
  end

  # One SELECT 1 … LIMIT 1, through the user's own scope
  def any_loan?(user) = Pundit.policy_scope(user, Loan).exists?
end
