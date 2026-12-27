# frozen_string_literal: true

# `explain`: Jarvis's one lookup for "why is it that?" and "what is left to do?" about the fund side: a ratio, an investor's call amount, a
# notice, a distribution payment, an investor's balance, a whole call or distribution. The working is done by the Support Assistant's own
# explain / diagnose / why_no lookups (all arithmetic in Ruby, from stored records); this only picks one by `about` and passes the answer on.
#
# One lookup and not seventeen because every declaration is sent to the voice model with each session: that many descriptions is what makes it
# choose badly. The underlying lookups are unchanged and are still not on Jarvis's own list.
#
# Access is the underlying lookup's: it is run only if McpToolRegistry offers it to this user today (role and area switches), and it reads
# through the user's Pundit scope. "This page" is applied here (JarvisPageScope can only force a filter into a lookup it knows): every
# record named must be the page's record or belong to it.
#
# What the model hears has its money in the firm's spoken words and its dates written out, wherever they stand in the text: "₹2,00,00,000.00"
# becomes "2 crore rupees" and "05/06/2026" becomes "5 June 2026". The table keeps the exact figures.
#
# @see docs/modules/ai/jarvis/jarvis_40_cfo_ops_questions.md
module JarvisExplainTool
  NAME = "explain"

  # about => the lookup that answers it, and its arguments as this tool names them. `any` is what must be given: one of these sets, whole.
  ABOUT = {
    "fund_ratio" => { tool: "explain_fund_ratio", args: %w[fund_id name end_date folio_id investor_name], any: [%w[fund_id name]] },
    "investor_against_fund" => { tool: "compare_folio_with_fund", args: %w[fund_id name end_date folio_id investor_name], any: [%w[fund_id name investor_name], %w[fund_id name folio_id]] },
    "missing_ratio" => { tool: "why_no_fund_ratio", args: %w[fund_id name end_date folio_id investor_name], any: [%w[fund_id name]] },
    "ratio_change" => { tool: "explain_ratio_change", args: %w[fund_id name from_date to_date folio_id investor_name], any: [%w[fund_id name]] },
    "call_amount" => { tool: "explain_remittance_amount", args: %w[capital_remittance_id capital_call_id investor_name folio_id],
                       any: [%w[capital_remittance_id], %w[capital_call_id investor_name], %w[capital_call_id folio_id]] },
    "missing_from_call" => { tool: "why_no_remittance", args: %w[capital_call_id investor_name folio_id], any: [%w[capital_call_id investor_name], %w[capital_call_id folio_id]] },
    "notice" => { tool: "explain_notice_status", args: %w[capital_remittance_id capital_distribution_payment_id notice],
                  any: [%w[capital_remittance_id], %w[capital_distribution_payment_id]] },
    "distribution_amount" => { tool: "explain_distribution_payment", args: %w[capital_distribution_payment_id capital_distribution_id investor_name folio_id],
                               any: [%w[capital_distribution_payment_id], %w[capital_distribution_id investor_name], %w[capital_distribution_id folio_id]] },
    "missing_from_distribution" => { tool: "why_no_distribution_payment", args: %w[capital_distribution_id investor_name folio_id],
                                     any: [%w[capital_distribution_id investor_name], %w[capital_distribution_id folio_id]] },
    "investor_balance" => { tool: "explain_commitment_balance", args: %w[capital_commitment_id], any: [%w[capital_commitment_id]] },
    "capital_call" => { tool: "diagnose_capital_call", args: %w[capital_call_id], any: [%w[capital_call_id]] },
    "capital_distribution" => { tool: "diagnose_capital_distribution", args: %w[capital_distribution_id], any: [%w[capital_distribution_id]] },
    "missing_units" => { tool: "why_no_units", args: %w[capital_remittance_id], any: [%w[capital_remittance_id]] },
    "units_not_redeemed" => { tool: "why_no_units_redeemed", args: %w[capital_distribution_payment_id], any: [%w[capital_distribution_payment_id]] },
    # Neither preview saves anything: who would be called or paid what, if the call or distribution were made
    "call_preview" => { tool: "preview_capital_call", args: %w[fund_id percentage amount], any: [%w[fund_id percentage], %w[fund_id amount]] },
    "distribution_preview" => { tool: "preview_capital_distribution", args: %w[fund_id income face_value_for_redemption], any: [%w[fund_id income], %w[fund_id face_value_for_redemption]] },
    "approval" => { tool: "who_approved", args: %w[capital_call_id capital_distribution_id], any: [%w[capital_call_id], %w[capital_distribution_id]] }
  }.freeze

  # The record each id names (McpRecordLookup types)
  RECORDS = { "fund_id" => "Fund", "capital_call_id" => "CapitalCall", "capital_remittance_id" => "CapitalRemittance",
              "capital_distribution_id" => "CapitalDistribution", "capital_distribution_payment_id" => "CapitalDistributionPayment",
              "capital_commitment_id" => "CapitalCommitment" }.freeze
  # The lists of an answer that make a table, the most telling first
  TABLES = %w[lines differences working effects irr_steps findings remittances investors capped largest units steps recipients candidates].freeze
  # Links are for the screen, `inputs` names lookups Jarvis does not have
  NOT_SAID = %w[view_link inputs].freeze
  # "₹2,00,00,000.00", "-$4,200.50", "S$10.00" inside a sentence. A plain number is not money
  MONEY = /(?<sign>-)?(?<symbol>US\$|S\$|A\$|C\$|[₹$€£¥])\s?(?<minus>-)?(?<number>\d[\d,]*(?:\.\d+)?)/
  DATE = %r{\b\d{1,4}/\d{1,2}/\d{1,4}\b}
  ISO_DATE = /\b\d{4}-\d{2}-\d{2}\b/
  # Below this an amount is said as it is written: in the words for large amounts a unit price of 90.33 and one of 90.72 sound the same
  SAID_IN_WORDS_FROM = 1_000
  NUMBER = /\d[\d,]*(?:\.\d+)?/

  class Tool
    attr_reader :name

    # @param offered [Array<String>] the MCP lookups this user is offered today
    def initialize(user, entity, session, offered)
      @name = NAME
      @user = user
      @entity = entity
      @session = session
      @abouts = ABOUT.select { |_, spec| offered.include?(spec[:tool]) }.keys
      @page_scope = nil
    end

    def available? = @abouts.any?

    def description = JarvisToolDeclarations::EXPLAIN[:description]

    # Only the kinds this user can be answered on are named
    def parameters_schema
      schema = JarvisToolDeclarations::EXPLAIN[:parameters].deep_stringify_keys
      schema.merge("properties" => schema["properties"].merge("about" => schema["properties"]["about"].merge("enum" => @abouts)))
    end

    # The runner hands over the session's "This page" limit
    def bind(page_scope:) = @page_scope = page_scope

    # @return [String, nil] why it cannot be answered, in words the model can act on (nothing is used up)
    def check(args)
      about = args["about"].to_s
      return "about must be one of: #{@abouts.join(', ')}" unless @abouts.include?(about)

      spec = ABOUT.fetch(about)
      unknown = args.keys - ["about", *spec[:args]]
      return "about #{about} does not take #{unknown.join(', ')}. It takes: #{spec[:args].join(', ')}" if unknown.any?
      return "about #{about} needs #{spec[:any].map { |set| set.join(' and ') }.join(', or ')}. Find the id with a lookup first." unless
        spec[:any].any? { |set| set.all? { |key| args[key].present? } }

      record_problem(args)
    end

    def execute(**args)
      args = args.stringify_keys
      data = run(ABOUT.fetch(args["about"])[:tool], inner_args(args))
      return { "error" => data["error"].to_s, "rows" => [] } if data["error"].present?

      { "data" => said(data), "rows" => table_rows(data), "figures" => figures(data) }
    end

    private

    # Every record named must exist for this user and, with "This page" on, be the page's own
    def record_problem(args)
      RECORDS.each do |key, type|
        next if args[key].blank?

        record, message = McpRecordLookup.find(@user, type, args[key])
        return "#{key}: #{message}" unless record
        return JarvisPageScope.other_record_refusal(@page_scope) if @page_scope && !on_page?(record)
      end
      nil
    end

    # The page's record itself, or one that carries its id (a remittance has a fund, a call, an investor and a commitment)
    def on_page?(record)
      type = @page_scope["type"].to_s
      model = McpRecordLookup.model_for(type)
      return record.id == @page_scope["id"].to_i if model && record.is_a?(model)

      key = "#{type.underscore}_id"
      record.respond_to?(key) && record.public_send(key).to_i == @page_scope["id"].to_i
    end

    # The notice lookup names its record by type and id; the others take these names as they are
    def inner_args(args)
      given = args.except("about").compact_blank
      return given unless args["about"] == "notice"

      key = given.key?("capital_remittance_id") ? "capital_remittance_id" : "capital_distribution_payment_id"
      { "record_type" => RECORDS.fetch(key), "record_id" => given[key], "notice" => given["notice"] }.compact
    end

    # Through the bridge, as any lookup: an unexpected error is reported there and comes back as words
    def run(tool_name, args)
      klass = McpToolRegistry.for(@user).find { |tool| tool.tool_name == tool_name }
      return { "error" => JarvisToolRunner::NOT_ALLOWED } unless klass

      raw = McpToolBridge::Tool.new(klass, { user: @user, entity: @entity }, nil).execute(**args.symbolize_keys)
      data = raw.is_a?(Hash) ? raw.deep_stringify_keys : JSON.parse(raw)
      data.is_a?(Hash) ? data : { "error" => data.to_s }
    rescue JSON::ParserError
      { "error" => "lookup failed" }
    end

    # ---- What the model hears ------------------------------------------------------------------------------------------------

    def said(value)
      case value
      when Hash then value.except(*NOT_SAID).transform_values { |inner| said(inner) }
      when Array then value.map { |inner| said(inner) }
      when String then with_dates(with_money(value))
      else value
      end
    end

    def with_money(text)
      text.gsub(MONEY) do |shown|
        match = Regexp.last_match
        currency = JarvisAnswerTable.currency_for(match[:symbol])
        amount = BigDecimal(match[:number].delete(","))
        next shown if currency.nil? || amount < SAID_IN_WORDS_FROM

        amount = -amount if match[:sign] || match[:minus]
        JarvisSpokenMoney.say(amount, currency, style: rules.amount_style, decimals: rules.spoken_decimals)
      end
    end

    # The lookups write dates in the screen's own format, which is day first for one user and month first for another
    def with_dates(text)
      text.gsub(DATE) { |shown| written(shown, I18n.t("date.formats.default")) }.gsub(ISO_DATE) { |shown| written(shown, "%Y-%m-%d") }
    end

    def written(shown, format)
      JarvisInstruction.date_words(Date.strptime(shown, format))
    rescue Date::Error
      shown
    end

    def rules = @rules ||= JarvisHouseRule.for_session(@session)

    # ---- What the screen draws -----------------------------------------------------------------------------------------------

    # The answer's main list, each row with the same columns (a table's columns are its first row's). With no list, the answer's own values
    def table_rows(data)
      list = TABLES.filter_map { |key| data[key] }.find { |value| value.is_a?(Array) && value.any? && value.all?(Hash) }
      rows = (list || [data]).map { |row| row.except("inputs").select { |_, value| plain?(value) } }
      columns = rows.flat_map(&:keys).uniq
      columns.empty? ? [] : rows.map { |row| columns.index_with { |column| row[column] } }
    end

    def plain?(value) = value.nil? || value == true || value == false || value.is_a?(String) || value.is_a?(Numeric)

    # Every number in the answer, for the check of what Jarvis says against what was looked up. Dates and links are not figures
    def figures(data)
      numbers = []
      walk = lambda do |value|
        case value
        when Hash then value.except(*NOT_SAID).each_value(&walk)
        when Array then value.each(&walk)
        when Numeric then numbers << value.to_f
        when String then value.gsub(DATE, " ").gsub(ISO_DATE, " ").scan(NUMBER) { |number| numbers << number.delete(",").to_f }
        end
      end
      walk.call(data)
      numbers.uniq.first(JarvisLookup::MAX_FIGURES)
    end
  end

  # @param offered [Array<String>] names of the MCP lookups the user is offered
  # @return [Hash{String => Tool}] empty when none of them can be answered
  def self.for(user:, entity:, session:, offered:)
    tool = Tool.new(user, entity, session, offered)
    tool.available? ? { NAME => tool } : {}
  end
end
