# ⑨ What each loan agent did, what came out of it and what a person does next, for the card at the top of its page. Told from
# what the run saved, so it asks the database nothing and explains older reports too.
# Worked examples H-GA–H-GE, E-GD, E-GF, X-GB, X-GE — openspec/changes/debt-fund-management/phase9-agents.md#6-screens
module LoanAgentStoryHelper
  # Proposals of Loan Covenants, one and many
  STORY_OFFERS = { "covenant" => %w[covenant covenants], "clause" => ["promise without a figure", "promises without a figure"], "result" => ["covenant result", "covenant results"],
                   "part" => ["figure to work out yourself", "figures to work out yourself"] }.freeze
  # Lists of Loan Review, one and many
  STORY_REVIEW_LISTS = { "late" => ["loan with late payments", "loans with late payments"], "covenants" => ["covenant to look at", "covenants to look at"], "expected" => ["payment coming in", "payments coming in"],
                         "repayments" => ["repayment by the fund", "repayments by the fund"], "undrawn" => ["loan not fully lent", "loans not fully lent"], "maturities" => ["loan about to end", "loans about to end"] }.freeze

  # @param can_use [Boolean] whether this person can save what is proposed
  def loan_agent_story(result, can_use:)
    case result.type
    when "LoanReceiptsAgent" then loan_receipts_story(result, can_use)
    when "LoanCovenantsAgent" then loan_covenants_story(result, can_use)
    else loan_review_story(result)
    end
  end

  # H-GA, E-GB, E-GC
  def loan_receipts_story(result, can_use)
    rows = result.rows
    of = rows.group_by { |row| row["status"] }.transform_values(&:size)
    usable = result.usable
    outcome = [("#{usable.size} can be recorded (#{loan_money(usable.sum { |row| row['cents'] }, @fund.currency)})" if usable.any?), ("#{of['recorded']} on a loan already" if of["recorded"]),
               ("#{of['check']} for you to decide" if of["check"]), ("#{of['none']} not a loan payment" if of["none"])].compact
    story = SupportAgentStory.new(agent_name: "Loan Receipts", todo: loan_receipts_todo(usable.size, of["check"].to_i, can_use),
                                  result: "#{pluralize(rows.size, 'row')} of money coming in#{": #{outcome.to_sentence}" if outcome.any?}.")
    story.done("Read the statement", "It kept the #{pluralize(rows.size, 'row')} where money came in. Money going out is ignored.")
    story.done("Looked for money already recorded", "#{pluralize(of['recorded'].to_i, 'row')} on a loan already: a receipt has the same bank reference, or the same day, amount and borrower.")
    story.done("Matched the borrower’s name", "#{pluralize(usable.count { |row| !row['by_ai'] }, 'row')} matched by the name in the bank’s text. The money pays the borrower’s oldest unpaid payment first.")
    loan_receipts_ai_step(story, result, rows)
  end

  # X-GE
  def loan_receipts_ai_step(story, result, rows)
    title = "Asked AI about texts with no borrower’s name"
    # The note above the card says why
    return story.problem(title, "AI couldn’t help this time, so those rows are marked Check this.") if result.fields["note"].present?

    asked = rows.select { |row| row["by_ai"] }
    return story.skipped(title, "There was nothing to ask.") if asked.empty?

    none = asked.count { |row| row["status"] == "none" }
    answers = [("a borrower suggested for #{asked.size - none}" if none < asked.size), ("no borrower fits #{none}" if none.positive?)].compact
    story.done(title, "#{pluralize(asked.size, 'text')} asked about: #{answers.to_sentence}. AI saw the texts and your borrowers’ names, never an amount.")
  end

  def loan_receipts_todo(usable, waiting, can_use)
    return "Someone who can edit this fund can record these receipts." if (usable + waiting).positive? && !can_use

    [("Tick the rows that are right, then choose Check these receipts. The next page shows how each one is split, and saves only when you choose Save all." if usable.positive?),
     ("Record the rows marked Check this from the loan’s own page." if waiting.positive?)].compact.join(" ").presence
  end

  # Under each row: how the borrower was found, or why it can't be ticked
  def loan_statement_why(row)
    return "Same bank reference, or same day, amount and borrower" if row["status"] == "recorded"
    return unless row["status"].in?(LoanStatementMatcher::USABLE)

    row["by_ai"] ? "AI suggested this borrower from the bank’s text" : "The bank’s text names this borrower"
  end

  # H-GC, H-GD, E-GD, X-GB
  def loan_covenants_story(result, can_use)
    figures = result.input["kind"] == "figures"
    of = result.proposals.group_by { |proposal| proposal["offer"] }.transform_values(&:size)
    found = STORY_OFFERS.filter_map { |offer, (one, many)| pluralize(of[offer], one, plural: many) if of[offer] }
    dropped = result.fields.values_at("left_out", "no_figure").sum(&:to_i)
    story = SupportAgentStory.new(agent_name: "Loan Covenants", todo: loan_covenants_todo(result, can_use, figures), result: found.any? ? "#{found.to_sentence} proposed from this document." : "Nothing is proposed from this document.")
    story.done("Read the document", "Its text was sent to your firm’s AI.")
    figures ? story.done("Looked for covenant results", "Only for the covenants with a limit that this loan had then.") : story.done("Looked for covenants", "Limits the borrower must keep, and promises without a figure.")
    checked = "Checked them against the document"
    return story.problem(checked, "#{dropped} left out, because the words or the figure weren’t in the document.") if dropped.positive?
    return story.skipped(checked, "There was nothing to check.") if found.empty?

    story.done(checked, "The words quoted are in the document, and each figure is in those words.")
  end

  def loan_covenants_todo(result, can_use, figures)
    parts, usable = result.proposals.partition { |proposal| proposal["offer"] == "part" }
    waiting = usable.reject { |proposal| loan_proposal_saved?(result, proposal) }
    return "Someone who can edit this fund can save these." if waiting.any? && !can_use
    return "Compare each one with its words, then choose Use. It opens the form filled in, and nothing is saved until you save it.#{' CapHive then checks the figure against the limit.' if figures}" if waiting.any?
    return "The document gives the parts, not the result. Work it out, then record it on the Credit tab." if parts.any?

    "Nothing more. Everything proposed here is on the loan already." if usable.any?
  end

  # X-GF: on the loan by now, asked with the lookups the table below uses too
  def loan_proposal_saved?(result, proposal)
    return [proposal["covenant_id"], proposal["test_on"]].in?(result.results_since) if proposal["offer"] == "result"

    result.there_already?(proposal)
  end

  # H-GE, E-GF
  def loan_review_story(result)
    figures = result.fields["figures"]
    counts = STORY_REVIEW_LISTS.filter_map { |key, (one, many)| pluralize(figures[key].size, one, plural: many) if figures[key].any? }
    todo = [("send the late borrowers a reminder" if figures["late"].any?), ("open the covenants listed" if figures["covenants"].any?)].compact
    story = SupportAgentStory.new(agent_name: "Loan Review", result: counts.any? ? "#{counts.to_sentence}." : "Nothing is late, due or ending.",
                                  todo: ("#{todo.to_sentence.upcase_first}. The review itself changes nothing." if todo.any?))
    story.done("Gathered the figures", "From CapHive’s own loan screens on #{loan_review_day(figures['on'])}. No AI is used for the figures.")
    loan_review_summary_step(story, result, counts.any?)
    loan_review_email_step(story, result)
  end

  # E-GE, X-GE
  def loan_review_summary_step(story, result, news)
    return story.done("Wrote the summary", "AI wrote it from those figures. Every number and name in it was then checked against them.") if result.fields["summary"].present?
    return story.skipped("Wrote the summary", "There was nothing to sum up.") unless news

    # The run's own words: the limit was reached, no answer, or it didn't match the figures
    story.problem("Wrote the summary", "#{loan_agent_step_message(result, LoanReviewAgent::STEP_LABELS[:write_summary]).presence || 'There is no summary'}.")
  end

  def loan_review_email_step(story, result)
    message = loan_agent_step_message(result, LoanReviewAgent::STEP_LABELS[:send_review]).to_s
    return story.done("Emailed it", "#{message.sub(/\d+\z/) { |n| pluralize(n.to_i, 'person', plural: 'people') }}.") if message.start_with?("Email sent")

    story.skipped("Emailed it", result.asked_by ? "No email, because #{result.asked_by} ran it by hand. Only the weekly run sends one." : "No email: there was nothing to report, or nobody is set to get it.")
  end

  def loan_agent_step_message(result, label) = Array(result.fields["steps"]).find { |step| step["label"] == label }.to_h["message"]

  # H41, H43, E42. What is still open is said above the card already, so todo starts once nothing is
  def loan_setup_story(draft, blockers:, editable:)
    questions, points = draft.questions.partition { |q| q["kind"] == "question" }.map(&:size)
    open = [pluralize(draft.open_items("question").size, "question"), pluralize(draft.open_items("assumption").size + draft.open_items("check").size, "point")]
    left = ["#{open.first} to answer", "#{open.last} to confirm"].reject { |text| text.start_with?("0 ") }
    used = draft.sentences.count { |sentence| draft.used_for.key?(sentence["no"]) }
    story = SupportAgentStory.new(agent_name: "Loan Setup", todo: (loan_setup_todo(draft) if editable && blockers.empty?),
                                  result: "#{pluralize(loan_draft_terms(draft).size, 'term')} filled in#{", with #{left.to_sentence}" if left.any?}.")
    story.done(draft.file_only? ? "Read the term sheet" : "Read what you wrote", "#{used} of #{pluralize(draft.sentences.size, 'sentence')} set a term. Each sentence below shows what it was used for.")
    story.done("Filled in the terms", "Each term below shows where it came from: a sentence, an assumption, or you.")
    return story.skipped("Listed what the text doesn’t say", "Nothing was missing.") if draft.questions.empty?

    story.done("Listed what the text doesn’t say", "#{[("#{pluralize(questions, 'question')} to answer" if questions.positive?), ("#{pluralize(points, 'point')} to confirm" if points.positive?)].compact.to_sentence}, under Check these.")
  end

  def loan_setup_todo(draft)
    draft.status == "used" ? "Check the payments in the form, then send the terms for approval." : "Choose Use these terms to put them in the form. Nothing is sent for approval."
  end
end
