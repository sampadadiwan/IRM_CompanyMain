# ⑨ Where the loan agents are offered, and what their popups and report pages say. "Proposed" until a person saves.
# Worked examples H-GA–H-GD, E-GA–E-GD, X-GC — openspec/changes/debt-fund-management/phase9-agents.md#6-screens
module LoanAgentsHelper
  STATEMENT_BADGES = { "matched" => %w[success ti-circle-check], "part" => %w[warning ti-circle-half-2], "more" => %w[info ti-wallet], "check" => %w[warning ti-help-circle], "none" => %w[secondary ti-minus],
                       "recorded" => %w[secondary ti-history] }.freeze
  STATEMENT_HELP = { "matched" => "Pays what is due in full", "part" => "Pays part of what is due. The rest stays unpaid", "more" => "More than is due. The extra is kept on account",
                     "check" => "A person must decide. Record it from the loan’s page", "none" => "No borrower fits this text", "recorded" => "This money is on the loan already" }.freeze
  # Kind of proposal => badge
  PROPOSAL_BADGES = { "covenant" => %w[primary ti-scale Covenant], "clause" => ["info", "ti-file-check", "Promise without a figure"], "result" => %w[success ti-chart-line Result],
                      "part" => ["secondary", "ti-calculator", "Work it out yourself"] }.freeze

  # A person who can record things, on the lending fund itself. The flags are asked before anything is looked up
  def loan_agent_offered?(agent_class, fund) = agent_class.record_for(fund).present?

  # Opens loan_agent_reports/_modal
  def loan_agent_link(label, path, icon:, **)
    link_to(path, class: "btn btn-outline-primary d-inline-flex align-items-center gap-1", data: { turbo_frame: "loan_agent_frame" }, **) { safe_join([tag.i(class: "ti #{icon}"), label]) }
  end

  def loan_agent_badge(colour, icon, text, tip: nil)
    tag.span(safe_join([tag.i(class: "ti #{icon} me-1"), text]), class: "badge bg-#{colour}-subtle text-#{colour}", title: tip, data: ({ bs_toggle: "tooltip" } if tip))
  end

  def loan_statement_badge(status) = loan_agent_badge(*STATEMENT_BADGES.fetch(status), LoanStatementMatcher::STATUSES.fetch(status), tip: STATEMENT_HELP.fetch(status))

  # "₹24,00,000.00 of the payment due 14/02/2027", and what stays unpaid or is left over
  def loan_statement_lines(row, currency)
    lines = Array(row["pays"]).map { |p| "#{loan_money(p['cents'], currency)} of the payment due #{l(Date.iso8601(p['due_on']))}" }
    lines << row["reason"] if row["reason"].present?
    lines << "#{loan_money(row['left'], currency)} stays unpaid" if row["left"].to_i.positive?
    lines << "#{loan_money(row['over'], currency)} is kept on account" if row["over"].to_i.positive?
    lines
  end

  def loan_statement_summary
    fs_action_summary([
                        ["green", "ti-file-search", "Money coming in is matched to what borrowers owe", "By the borrower’s name in the bank’s text, then the amount"],
                        ["blue", "ti-user-check", "You choose what to record", "You see every row first. Nothing is saved until you check the receipts and choose Save all"],
                        ["amber", "ti-robot", "AI looks only at texts without a borrower’s name", "It gets those texts and your borrowers’ names, never an amount"],
                        ["grey", "ti-trash", "The file isn’t kept", "It is deleted once it is read. The rows stay on the report"]
                      ], intro_action: "Read statement")
  end

  def loan_document_summary
    fs_action_summary([
                        ["green", "ti-file-search", "Covenants, or results, are proposed", "Each with its page and the words it comes from"],
                        ["blue", "ti-user-check", "You save each one yourself", "Use opens the ordinary form, filled in. Nothing is saved until then"],
                        ["amber", "ti-robot", "The document’s text is sent to your firm’s AI", "A proposal whose words aren’t in the document is left out"],
                        ["grey", "ti-scale", "It doesn’t decide if a covenant is kept", "CapHive compares the figure with the limit once you save it"]
                      ], intro_action: "Read document")
  end

  # "At most 3.5x, every 3 months, first tested 31/03/2027"
  def loan_proposal_terms(proposal, currency)
    on = proposal["test_on"] && l(Date.iso8601(proposal["test_on"]))
    case proposal["offer"]
    when "covenant"
      limit = LoanCovenantLimit.text(LoanTerms.number(proposal["limit"]), proposal["unit"], currency)
      ["#{LoanCovenantLimit::COMPARES[proposal['compare']]} #{limit}", LoanCovenantEditor::FREQUENCIES[proposal["frequency"]].downcase_first, ("first tested #{on}" if on)].compact.join(", ")
    when "clause" then [LoanCovenantEditor::KINDS[proposal["kind"]], LoanCovenantEditor::FREQUENCIES[proposal["frequency"]]&.downcase_first].compact.join(", ")
    when "result" then on ? "#{proposal['value']} for #{on}" : proposal["value"]
    else [proposal["label"], proposal["text"]].compact.join(": ")
    end
  end

  # Where Use goes: the ordinary form, filled in from the report. nil for figures a person has to work out (E-GD)
  def loan_proposal_path(report, proposal)
    from = { report_id: report.id, proposal: proposal["key"] }
    case proposal["offer"]
    when "covenant", "clause" then new_loan_loan_covenant_path(report.owner, from)
    when "result" then new_loan_covenant_loan_covenant_test_path(proposal["covenant_id"], from)
    end
  end

  # What was left out of the proposals, and why (X-GB)
  def loan_left_out(fields)
    gone, bare = fields.values_at("left_out", "no_figure").map(&:to_i)
    [("#{gone} left out, #{gone == 1 ? 'its source wasn’t' : 'their sources weren’t'} in the document" if gone.positive?),
     ("#{bare} left out, the figure wasn’t in the words quoted" if bare.positive?)].compact
  end
end
