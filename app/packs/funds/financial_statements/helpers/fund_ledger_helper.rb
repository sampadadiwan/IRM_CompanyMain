# Presentation for the fund ledger screens (openspec/changes/fund-ledger-derived, mocks/polish_*.html, 2026-11-11):
# icons, help text and "what happens next" lines. Pure view helpers — no queries except where noted.
module FundLedgerHelper
  # A market term (India / US, config/locales/fund_ledger.*.yml), e.g. fl_t(:day_book) → "Day book" or "Journal report"
  def fl_t(key, **) = FundLedgerTerms.t(key, **)

  # The fixed sentences below name market terms as {tokens}: {journal} → "Journal voucher" / "Journal entry",
  # {journal_lc} → the same in lower case (abbreviations kept), {bank} → the Bank system account's label ("Bank" / "Cash").
  # Pure string work, usable outside views as FundLedgerHelper.fill(text).
  def self.fill(text)
    text.to_s.gsub(/\{(\w+)\}/) do
      key = Regexp.last_match(1)
      lower = key.end_with?("_lc")
      key = key.delete_suffix("_lc")
      term = key == "bank" ? FundLedgerSystemAccount.label("bank") : FundLedgerTerms.t(key)
      lower ? term.sub(/\A\p{Lu}(?!\p{Lu})/, &:downcase) : term
    end
  end

  def fl_fill(text) = FundLedgerHelper.fill(text)

  # kind => [icon, theme colour]: assets info, partners' capital success, liabilities and gains secondary
  SYSTEM_ACCOUNT_ICONS = {
    "bank" => %w[ti-building-bank info], "drawdown_receivable" => %w[ti-receipt info],
    "investments_cost" => %w[ti-briefcase info], "fv_adjustment" => %w[ti-chart-line info],
    "contributions" => %w[ti-user-plus success], "distributions" => %w[ti-arrow-back-up success],
    "tds_payable" => %w[ti-receipt-tax secondary], "fee_payable" => %w[ti-file-invoice secondary],
    "realised_gain" => %w[ti-trending-up secondary], "unrealised_gain" => %w[ti-chart-arrows secondary],
    "other_fees" => %w[ti-receipt-2 secondary]
  }.freeze

  # kind => what CapHive writes to that system account: [[icon, text], …] (system account form's help card)
  SYSTEM_ACCOUNT_WRITES = {
    "bank" => [["ti-cash text-success", "Collections from investors (+)"], ["ti-arrow-back-up text-danger", "Distributions paid, net of tax (−)"],
               ["ti-briefcase text-muted", "Portfolio purchases (−) and sales (+)"],
               ["ti-arrows-exchange text-muted", "Every expense or income whose offset account is the {bank_lc}"],
               ["ti-notebook text-muted", "Approved journal lines on it (e.g. fees paid)"]],
    "drawdown_receivable" => [["ti-file-invoice text-success", "Capital called from investors, and Other Fees charged with the call (+)"],
                              ["ti-cash text-danger", "Collections against those calls (−)"]],
    "investments_cost" => [["ti-shopping-cart text-success", "Cost of portfolio purchases (+)"], ["ti-tag text-danger", "Cost of what was sold (−)"]],
    "fv_adjustment" => [["ti-chart-line text-muted", "Fair value of the holdings minus their cost, from valuations"],
                        ["ti-tag text-danger", "The paper gain of holdings sold, moved out (−)"]],
    "contributions" => [["ti-file-invoice text-success", "Capital called from investors (+)"], ["ti-refresh text-success", "Reinvested distributions (+)"]],
    "distributions" => [["ti-arrow-back-up text-danger", "Distributions to investors, gross of tax withheld (−)"]],
    "tds_payable" => [["ti-receipt-tax text-success", "Tax withheld from distributions (+)"], ["ti-notebook text-danger", "Paid over to the tax authority, by {journal_lc} (−)"]],
    "fee_payable" => [["ti-file-invoice text-success", "Fees owed to the manager, and other deductions from distributions (+)"],
                      ["ti-notebook text-danger", "Fees paid, by {journal_lc} (−)"]],
    "other_fees" => [["ti-file-invoice text-success", "Other Fees charged with capital calls — stamp duty, setup fees, default interest (+)"],
                     ["ti-notebook text-danger", "Paid onward, by {journal_lc} (−)"]],
    "realised_gain" => [["ti-trending-up text-success", "Sale proceeds minus the cost of what was sold"]],
    "unrealised_gain" => [["ti-chart-arrows text-muted", "Change in fair value minus cost of the holdings still held"]]
  }.freeze

  # ⑩ "How each event is recorded" (Ledger tab): every CapHive event and the lines CapHive records for it — the
  # in-app copy of docs/modules/accounting/fund_ledger_event_mapping.md section 3.
  # An event: key (the row id), source (the Transactions page's Source filter, for "See them"), and its lines.
  # A line: [system account kind or nil, which way the account moves (:up / :down / :either / nil for "as typed"),
  #          by how much, split part or nil, the account's text for a line with no system account]
  LEDGER_EVENTS = [
    { key: "call", source: "capital_call", icon: "ti-file-invoice", event: "Capital call", from: "capital call (due date)",
      lines: [["drawdown_receivable", :up, "the amount called, and Other Fees", nil],
              ["contributions", :up, "the amount called (less the fee, when the fee goes to the manager)", nil],
              ["fee_payable", :up, "the fee, when it is collected for the manager", nil],
              ["other_fees", :up, "Other Fees (stamp duty, setup fees…)", "call_other_fees"]] },
    { key: "collection", source: "collection", icon: "ti-cash", event: "Investor pays", from: "remittance payment (payment date)",
      lines: [["bank", :up, "the amount paid", nil], ["drawdown_receivable", :down, "the amount paid", nil]] },
    { key: "distribution", source: "distribution", icon: "ti-arrow-back-up", event: "Distribution paid", from: "completed distribution payment (payment date)",
      # A distribution is two steps in CapHive (approved, then each payment completed); only the second moves money
      note: "Recorded when each payment is completed — nothing is recorded when a distribution is approved.",
      lines: [["distributions", :down, "the gross amount", "distribution_gross"], ["bank", :down, "the amount paid (net)", nil],
              ["tds_payable", :up, "the tax withheld (Tax fees)", "distribution_tax"], ["contributions", :up, "the amount reinvested", nil],
              ["fee_payable", :up, "everything else deducted (Expense fees)", "distribution_deductions"]] },
    { key: "purchase", source: "trade", icon: "ti-shopping-cart", event: "Investment bought", from: "portfolio investment (investment date)",
      lines: [["investments_cost", :up, "the cost", nil], ["bank", :down, "the cost", "purchase_bank"]] },
    { key: "sale", source: "trade", icon: "ti-tag", event: "Investment sold", from: "portfolio investment sale (investment date)",
      lines: [["bank", :up, "the proceeds", "sale_bank"], ["investments_cost", :down, "the cost of what was sold", nil],
              ["realised_gain", :up, "proceeds minus cost", nil]] },
    { key: "valuation", source: "valuation", icon: "ti-chart-line", event: "Valuation", from: "valuations, at each statement date",
      lines: [["fv_adjustment", :either, "the change in fair value over cost", nil], ["unrealised_gain", :either, "the same change", nil]] },
    { key: "entry", source: "entries", icon: "ti-file-upload", event: "Uploaded bill or income", from: "account entry, through your mapping rules",
      lines: [[nil, :either, "the entry's amount", nil, "Your expense or income account"],
              [nil, :either, "the same amount, on its offset account", nil, "{bank}, or a payable"]] },
    { key: "journal", source: "journal", icon: "ti-notebook", event: "{journal}", from: "approved journal (journal date)",
      lines: [[nil, nil, "every line as typed, e.g. a fee paid, a {tax_deposit}, carry paid to the GP", nil, "Any account"]] }
  ].freeze

  # How a line's direction reads on the card: [icon, words, theme colour]
  LEDGER_DIRECTIONS = { up: ["ti-arrow-up", "goes up", "success"], down: ["ti-arrow-down", "goes down", "danger"],
                        either: ["ti-arrows-up-down", "up or down", "secondary"], nil => ["ti-pencil", "as typed", "secondary"] }.freeze

  # A line's direction as a soft pill, e.g. "↑ goes up" in green
  def fl_event_direction(direction)
    icon, text, tint = LEDGER_DIRECTIONS.fetch(direction)
    tag.span(safe_join([tag.i(class: "ti #{icon}"), text], " "), class: "badge rounded-pill fw-normal bg-#{tint}-subtle text-#{tint} text-nowrap")
  end

  # The account cell of an event line: the system account's icon and the fund's name for it, with a tooltip saying
  # what that account holds (a line with no system account gets a neutral icon and its own text)
  def fl_event_account(kind, names, text)
    return safe_join([fl_icon_square("ti-list-details", "secondary", size: 22), tag.span(text, class: "fl-event-account fw-semibold")], " ") unless kind

    label = FundLedgerSystemAccount.label(kind)
    about = FundLedgerSystemAccount.help(kind)
    safe_join([fl_icon_square(*SYSTEM_ACCOUNT_ICONS.fetch(kind), size: 22),
               tag.span(names[kind], class: "fl-event-account fw-semibold", data: { bs_toggle: "tooltip" },
                                     title: "The #{label} system account: #{about.downcase_first}")], " ")
  end

  # Events CapHive deliberately doesn't record, and why (same card)
  LEDGER_NON_EVENTS = [
    ["ti-arrows-exchange", "Stock conversion", "No entry: the converted shares carry the cost already paid for the original ones."],
    ["ti-building-store", "Dividends or interest from portfolio companies", "Not read by the ledger: upload them as account entries or enter a journal. The statements warn when there are any."],
    ["ti-adjustments", "Commitment top-up, arrear, exchange-rate adjustment, transfer between investors", "No entry: no money moves for the fund."],
    ["ti-eye", "Display Only distribution fees", "No entry: they are shown on the notice only."]
  ].freeze

  # U8 — journal form quick-fill buttons (new payment / adjustment journals): [key, icon, debit system account, credit
  # system account, description]. A nil side is left for the user to pick (e.g. which expense a bill was for). The
  # label is the market's (fund_ledger.presets: "TDS deposited" / "Withholding tax paid over").
  #   Management fee paid → Dr Fee payable, Cr Bank — the debt goes and so does the cash
  JOURNAL_PRESETS = [
    ["fee_paid", "ti-file-invoice", "fee_payable", "bank", "Management fee paid to the manager"],
    ["tax_deposited", "ti-receipt-tax", "tds_payable", "bank", "{tax_deposit}"],
    ["other_fees_paid", "ti-receipt-2", "other_fees", "bank", "Other fees paid onward"],
    ["bill_paid", "ti-cash", nil, "bank", "Bill paid"]
  ].freeze

  # The presets this fund can use (both named system accounts set): [[key, icon, label, debit id, credit id, description]]
  def fl_journal_presets(system_ids)
    JOURNAL_PRESETS.filter_map do |key, icon, debit, credit, description|
      next if (debit && system_ids[debit].nil?) || system_ids[credit].nil?

      [key, icon, FundLedgerTerms.preset(key), debit && system_ids[debit], system_ids[credit], fl_fill(description).upcase_first]
    end
  end

  JOURNAL_KIND_ICONS = { "opening" => "ti-flag", "payment" => "ti-cash", "adjustment" => "ti-adjustments", "reversal" => "ti-arrow-back-up" }.freeze

  # The help line under the journal form's Kind field
  JOURNAL_KIND_HELP = "Payment: a bill or tax paid (the management fee, a {tax_deposit}) · Adjustment: a correction, e.g. the " \
                      "auditor's · Opening balance: once per fund, the audited Balance Sheet on the day before the {ledger_start_lc}".freeze

  # An icon in a small tinted square (theme colours only: success | info | danger | secondary); size in px
  def fl_icon_square(icon, tint, size: 28)
    tag.span(tag.i(class: "ti #{icon}"), class: "d-inline-flex align-items-center justify-content-center rounded-2 flex-shrink-0 bg-#{tint}-subtle text-#{tint}",
                                         style: "width: #{size}px; height: #{size}px;")
  end

  # A system account's icon, e.g. the Bank's building on light blue
  def fl_system_account_icon(kind)
    fl_icon_square(*SYSTEM_ACCOUNT_ICONS.fetch(kind.to_s, %w[ti-link secondary]))
  end

  # The "Create account" popup on the Ledger tab: what is added, what it becomes, what changes after
  def fl_create_account_summary(kind, label, type)
    type_label = FinancialStatementAccount::TYPE_LABELS[type].to_s
    section = { "asset" => "Assets", "liability" => "Liabilities", "capital" => "Partners' capital" }.fetch(type, "its heading")
    what = fl_fill(SYSTEM_ACCOUNT_WRITES.fetch(kind.to_s, []).first&.last).to_s.sub(/\s*\([+−]\)\z/, "")
    fs_action_summary([
                        ["blue", "ti-plus", "A#{'n' if type_label.match?(/\A[AEIOU]/i)} #{type_label.downcase} account \"#{label}\" is added",
                         "Placed under #{section}; you can rename it later"],
                        ["green", "ti-link", "It becomes the #{label} system account", what.presence || "CapHive fills it from its own records"],
                        ["amber", "ti-refresh", "Draft statements change after Regenerate", "Locked statements keep their figures"]
                      ], intro_action: "Create account")
  end

  # Mapping tab: an account's "other side" — the account its uploaded entries settle against — with a link to set or
  # change it on the account's form (and back). settles: { account id => target account id }; accounts: { id => account }
  #   income / expense, set      "HDFC Current A/c 0123 ✎"
  #   income / expense, not set  "⚠ Not set — Balance check fails  [Set]"
  #   any other type             "—" (entries into it need a manual journal for their other side)
  def fs_other_side(account, settles:, accounts:, return_to:, can_edit:)
    unless FundLedgerAccountSetting::SETTLING_TYPES.include?(account.account_type)
      return tag.span("—", class: "text-muted", data: { bs_toggle: "tooltip" },
                           title: fl_fill("Only income and expense accounts take an {offset_account_lc}. An entry into a #{account.type_label.downcase} account needs a {journal_lc} for its other side."))
    end

    edit = can_edit ? edit_financial_statement_account_path(account, return_to:, anchor: "fl_settles_against") : nil
    target = accounts[settles[account.id]]
    if target
      parts = [tag.span(target.name, data: { bs_toggle: "tooltip" }, title: "Each entry into #{account.name} is matched by the same amount on #{target.name}")]
      parts << link_to(tag.i(class: "ti ti-pencil"), edit, class: "btn btn-sm btn-link p-0 ms-1", title: "Change", data: { bs_toggle: "tooltip" }) if edit
      return safe_join(parts)
    end

    why = "Entries into #{account.name} have no other side, so the Balance check fails and Lock is blocked. " \
          "Set its #{fl_t(:offset_account).downcase} to the #{FundLedgerSystemAccount.label('bank')} (paid at once) or a payable (owed)."
    parts = [tag.span(safe_join([tag.i(class: "ti ti-alert-triangle"), " Not set"]), class: "badge bg-danger-subtle text-danger",
                                                                                     data: { bs_toggle: "tooltip" }, title: why)]
    parts << link_to("Set", edit, class: "btn btn-sm btn-outline-danger ms-2") if edit
    safe_join(parts)
  end

  # A journal's kind with its icon, e.g. "⚑ Opening balance"
  def fl_journal_kind(journal)
    safe_join([tag.i(class: "ti #{JOURNAL_KIND_ICONS.fetch(journal.kind, 'ti-notebook')} text-muted"), journal.kind_label], " ")
  end

  # ⑨ U9 — the day book's date presets, in the fund's financial year: [[key, label, from, to]]. "To" never runs past today;
  # "From" never before the day before the ledger start date (the filter clamps it there too).
  #   fiscal year from April, today 2026-11-13 → this quarter 2026-10-01..2026-11-13, last quarter 2026-07-01..2026-09-30,
  #   this financial year 2026-04-01..2026-11-13, since start <go-live eve>..2026-11-13
  def fl_date_presets(fund, setting)
    today = Time.zone.today
    fs_setting = FinancialStatementSetting.find_by(fund_id: fund.id) || FinancialStatementSetup.default_setting(fund)
    year_start = fs_setting.fiscal_year_start(today)
    # Whole quarters since the year's start, so quarters follow the fund's year (Apr–Jun, … for an April year)
    months = ((today.year * 12) + today.month) - ((year_start.year * 12) + year_start.month)
    quarter_start = year_start >> ((months / 3) * 3)
    floor = setting.go_live_eve
    clamp = ->(date) { [date, floor].max }
    [["quarter", "This quarter", clamp.call(quarter_start), today],
     ["last_quarter", "Last quarter", clamp.call(quarter_start << 3), quarter_start - 1],
     ["year", "This financial year", clamp.call(year_start), today],
     ["all", "Since #{fl_t(:ledger_start).downcase}", floor, today]].reject { |_key, _label, from, to| to < from }
  end

  # A link to a section of the fund ledger user guide, opened in a new tab (the Setup wizard's help boxes and header).
  # anchor: the section's heading id, e.g. "setting-up-a-fund-once"
  def fl_guide_link(anchor, label = "Read more in the user guide", **)
    link_to(user_guide_path("fund_ledger_user_guide", anchor:), target: "_blank", rel: "noopener", **) do
      safe_join([tag.i(class: "ti ti-book-2"), " ", label, " ", tag.i(class: "ti ti-external-link small")])
    end
  end

  # A setup step's number: a green tick when done, else the grey number
  def fl_step_badge(number, done:)
    tint = done ? "success" : "secondary"
    tag.span(done ? tag.i(class: "ti ti-check") : number.to_s,
             class: "d-inline-flex align-items-center justify-content-center rounded-circle flex-shrink-0 small bg-#{tint}-subtle text-#{tint}",
             style: "width: 26px; height: 26px;")
  end

  # The "what happens next" line of a journal page: [alert class, icon, message]
  def fl_journal_next_step(journal, refusal)
    preparers = journal.preparers.map(&:full_name).to_sentence.presence || "someone"
    if journal.draft? && journal.rejection_reason.present?
      ["alert-danger", "ti-alert-triangle", safe_join([tag.strong("Rejected:"), " #{journal.rejection_reason} Fix it and submit again; it doesn't count in statements until approved."])]
    elsif journal.draft?
      ["alert-info", "ti-pencil", safe_join([tag.strong("Draft — not counted yet."),
                                             " Check the lines, then Submit for approval; approvers tagged Fund accounting are told."])]
    elsif journal.submitted?
      who = refusal || "You can approve it"
      ["alert-info", "ti-user-check", safe_join([tag.strong("Waiting for approval."), " Prepared by #{preparers}. #{who}. Once approved it counts in statements from #{l(journal.journal_date)}."])]
    else
      ["alert-success", "ti-circle-check", safe_join([tag.strong("Approved"), " — counts in statements from #{l(journal.journal_date)}. ",
                                                      "Approved journals are never edited; use Reverse to undo one."])]
    end
  end

  # A drill-down leg's [icon, theme colour], from its source; opening_id is the fund's opening-balance journal
  def fl_leg_icon(leg, opening_id)
    kind, id = leg.source
    case kind
    when :journal then id == opening_id ? %w[ti-flag secondary] : %w[ti-notebook secondary]
    when :capital_call then leg.label.start_with?("Collections") ? %w[ti-cash success] : %w[ti-file-invoice success]
    when :capital_distribution then %w[ti-arrow-back-up danger]
    when :portfolio_investment then %w[ti-briefcase info]
    when :entries then %w[ti-file-upload info]
    else %w[ti-chart-line secondary]
    end
  end

  # ⑨ Transactions page: a transaction's [icon, theme colour] — the drill-down's icons (fl_leg_icon), keyed by its kind
  def fl_txn_icon(txn, opening_id)
    case txn.kind
    when "journal" then txn.source.last == opening_id ? %w[ti-flag secondary] : %w[ti-notebook secondary]
    when "capital_call" then %w[ti-file-invoice success]
    when "collection" then %w[ti-cash success]
    when "distribution" then %w[ti-arrow-back-up danger]
    when "trade" then %w[ti-briefcase info]
    when "entries" then %w[ti-file-upload info]
    else %w[ti-chart-line secondary]
    end
  end

  # What a transaction (or a drill-down leg) came from, linked to its record in the whole window. An uploaded entry opens
  # the Account Entries search for the entries it sums (new window); a valuation has no record: plain text
  def fl_source_link(label, source, fund_id: nil, date: nil)
    kind, id, name = source
    # An upload is a sum of entries (no one record): its label opens the Account Entries search for exactly those
    # entries, in a new window as the explanation's "View N entries" does. No query: the search is built from the key
    return link_to(label, fl_explain_entry_search_path(fund_id, id, name, date), target: "_blank", rel: "noopener") if kind == :entries && fund_id && date

    path = case kind
           when :capital_call then capital_call_path(id)
           when :capital_distribution then capital_distribution_path(id)
           when :portfolio_investment then portfolio_investment_path(id)
           when :journal then fund_ledger_journal_path(id)
           end
    path ? link_to(label, path, target: "_top") : label
  end

  # ⑨ A transaction's one-line explanation under its label (the Transactions page)
  def fl_txn_hint(row, opening_id)
    txn = row.txn
    case txn.kind
    when "capital_call" then "Called from investors, owed from the due date"
    when "collection" then "Remittance payments received on this date"
    when "distribution" then "Completed payments on this date"
    when "trade" then "Portfolio investment ##{txn.source.last}"
    when "journal" then txn.source.last == opening_id ? "Opening balance · #{row.lines.size} lines" : "#{fl_t(:journal)} · approved"
    when "valuation" then "Holdings' fair value minus cost, on the last date shown"
    else
      mirror = row.lines.find { |e| e.note == "offset account" }
      mapped = row.lines.find { |e| e.note != "offset account" }
      if mirror && mapped then "Mapped to #{mapped.account.name}, offset by #{mirror.account.name}"
      elsif mapped then "Mapped to #{mapped.account.name}"
      end
    end
  end

  # The "How CapHive fills your accounts" slideshow (Ledger tab, H28): one fund's quarter as a story, for people who aren't
  # accountants. Each slide: what happens, the accounts it changes ([name, signed amount in rupees as the statements show
  # it, type, why]), and who records it in CapHive. Types place an amount in the running Balance Sheet strip (income and
  # gains add to what belongs to investors, expenses take from it). names: system account kind => the fund's account name.
  # The example amounts are made up; every slide balances by construction.
  def fl_ledger_story(names)
    n = ->(kind) { names.fetch(kind) }
    [
      { key: "boxes", icon: "ti-box", tint: "secondary", title: "Every amount lives in an account",
        story: ["Think of each account as a box with a running total. The Balance Sheet and the Profit & Loss are just the boxes' totals.",
                "Every event changes two or more boxes at once, for the same total: when an investor pays, the bank box goes up and the box of " \
                "money investors owe goes down. That is double entry, and it is why the Balance Sheet always balances:",
                "Follow one quarter of a fund through the next slides. The strip at the bottom of each one is its Balance Sheet after that event."],
        callout: "What the fund owns = what it owes + what belongs to its investors",
        effects: [], who: nil },
      { key: "opening", icon: "ti-flag", tint: "secondary", title: "The fund opens its books",
        story: ["On the day before the ledger goes live, the fund's audited Balance Sheet becomes its starting point: cash in the bank, " \
                "investments at what they cost and their extra value, bills still owed, the capital investors put in and last year's profit."],
        effects: [[n.("bank"), 50_00_000, :asset, "cash in the bank"], [n.("investments_cost"), 4_00_00_000, :asset, "investments, at what they cost"],
                  [n.("fv_adjustment"), 30_00_000, :asset, "what they are worth above cost"], ["Accrued expenses", 5_00_000, :liability, "bills still owed"],
                  [n.("contributions"), 4_50_00_000, :capital, "capital investors have put in"], ["Accumulated P&L", 25_00_000, :capital, "profit made in earlier years"]],
        who: ["ti-notebook", "You enter this once, as the opening balance journal, from the audited Balance Sheet. Someone else approves it."] },
      { key: "call", icon: "ti-file-invoice", tint: "success", title: "The fund calls capital",
        story: ["The fund needs money for a new investment and calls #{fs_amount_rupees(1_00_00_000)} from its investors, due on 1 April. " \
                "Nobody has paid yet — but from the due date the investors owe it, and it counts as capital they have put in."],
        effects: [[n.("drawdown_receivable"), 1_00_00_000, :asset, "investors now owe it"], [n.("contributions"), 1_00_00_000, :capital, "their capital in the fund grows"]],
        who: ["ti-robot", "CapHive does this itself from the capital call — nothing for you to enter."] },
      { key: "collection", icon: "ti-cash", tint: "success", title: "Investors pay",
        story: ["By 15 April investors have paid #{fs_amount_rupees(95_00_000)}. The money moves from \"owed to us\" to \"in the bank\": " \
                "what the fund owns doesn't change, only its form. #{fs_amount_rupees(5_00_000)} is still owed."],
        effects: [[n.("bank"), 95_00_000, :asset, "the cash arrived"], [n.("drawdown_receivable"), -95_00_000, :asset, "investors owe that much less"]],
        who: ["ti-robot", "CapHive does this itself from the remittance payments."] },
      { key: "buy", icon: "ti-briefcase", tint: "info", title: "The fund buys an investment",
        story: ["On 2 May the fund buys shares in PortCo A for #{fs_amount_rupees(1_20_00_000)}. Cash turns into an investment, recorded at what it cost."],
        effects: [[n.("investments_cost"), 1_20_00_000, :asset, "the fund now owns it, at cost"], [n.("bank"), -1_20_00_000, :asset, "the cash paid"]],
        who: ["ti-robot", "CapHive does this itself from the portfolio investment."] },
      { key: "sell", icon: "ti-briefcase", tint: "info", title: "It sells another at a profit",
        story: ["On 20 May it sells PortCo B for #{fs_amount_rupees(60_00_000)}; those shares had cost #{fs_amount_rupees(40_00_000)}. " \
                "The #{fs_amount_rupees(20_00_000)} difference is profit — and profit belongs to the investors, so their side of the Balance Sheet grows."],
        effects: [[n.("bank"), 60_00_000, :asset, "the cash received"], [n.("investments_cost"), -40_00_000, :asset, "the fund no longer owns them"],
                  [n.("realised_gain"), 20_00_000, :income, "the profit, in the Profit & Loss"]],
        who: ["ti-robot", "CapHive does this itself from the sale; it works out the profit too."] },
      { key: "distribution", icon: "ti-arrow-back-up", tint: "danger", title: "It pays a distribution — and keeps the tax back",
        story: ["On 25 May the fund returns #{fs_amount_rupees(50_00_000)} to investors. The law makes it keep #{fs_amount_rupees(2_00_000)} of tax back, " \
                "so only #{fs_amount_rupees(48_00_000)} leaves the bank. The tax isn't the fund's: it is owed to the government until it is deposited."],
        effects: [[n.("distributions"), -50_00_000, :capital, "the total given back — investors' capital goes down"],
                  [n.("bank"), -48_00_000, :asset, "the cash actually paid out"], [n.("tds_payable"), 2_00_000, :liability, "#{fl_t(:tax_withheld_long)} kept back, owed to the tax authority"]],
        who: ["ti-robot", "CapHive does this itself from the completed distribution payments."] },
      { key: "audit", icon: "ti-file-upload", tint: "info", title: "A bill CapHive can't know about",
        story: ["The auditor charges #{fs_amount_rupees(2_00_000)}, paid straight from the bank. CapHive has no record of this bill, so you upload it " \
                "as an account entry. Its mapping rule sends it to Professional fees — one of your own accounts — and because Professional fees' " \
                "offset account is the bank, CapHive adds the other side for you."],
        effects: [["Professional fees", 2_00_000, :expense, "the expense, in the Profit & Loss"], [n.("bank"), -2_00_000, :asset, "the other side, added by CapHive"]],
        who: ["ti-file-upload", "You upload the entry; CapHive adds the bank side because of the account's offset account."] },
      { key: "fee_owed", icon: "ti-receipt", tint: "secondary", title: "A bill that is owed, not yet paid",
        story: ["The manager bills the quarter's fee of #{fs_amount_rupees(4_72_000)} on 5 June, and you upload it. It isn't paid yet, so Management fee " \
                "has #{n.('fee_payable')} as its offset account instead of the bank: the expense is recorded, and so is the debt."],
        effects: [["Management fee", 4_72_000, :expense, "the expense"], [n.("fee_payable"), 4_72_000, :liability, "owed to the manager"]],
        who: ["ti-file-upload", "You upload the entry; CapHive adds the payable side."] },
      { key: "fee_paid", icon: "ti-notebook", tint: "secondary", title: "Paying it — with a #{fl_t(:journal).downcase}",
        story: ["On 10 June the fee is paid. No CapHive record shows this payment, so you enter a #{fl_t(:journal).downcase} with both sides: the debt goes, " \
                "and so does the cash. Someone else approves it before it counts."],
        effects: [[n.("fee_payable"), -4_72_000, :liability, "nothing owed to the manager any more"], [n.("bank"), -4_72_000, :asset, "the cash paid"]],
        who: ["ti-notebook", "You type the journal (or import many from Excel); an approver approves it."] },
      { key: "valuation", icon: "ti-chart-line", tint: "secondary", title: "The holdings are revalued",
        story: ["At quarter end the holdings are valued #{fs_amount_rupees(5_00_000)} higher than before. Nothing was sold, so it is a paper profit — " \
                "but it still belongs to the investors, and the Balance Sheet shows the holdings at what they are worth."],
        effects: [[n.("fv_adjustment"), 5_00_000, :asset, "the holdings are worth more"], [n.("unrealised_gain"), 5_00_000, :income, "the paper profit, in the Profit & Loss"]],
        who: ["ti-robot", "CapHive does this itself from the valuations."] },
      { key: "fixed_yours", icon: "ti-lock", tint: "secondary", title: "What CapHive fills, and what is yours", story: [], effects: [], who: nil },
      { key: "quarter", icon: "ti-list-check", tint: "success", title: "Your quarter, step by step", story: [], effects: [], who: nil }
    ]
  end

  # A whole-rupee example amount in the fund's currency (the slideshow's made-up figures)
  def fs_amount_rupees(rupees)
    fs_amount(rupees.to_d * 100, @fund)
  end
end
