# ① Words for the "Describe in words" page: a term's value, where it came from, and what a change does to the payments.
# Worked examples H41–H46, E38–E40 — openspec/changes/debt-fund-management/business-rules.md#4-describing-a-loan-in-words--phase-3
module LoanTermsDraftsHelper
  # Payments listed before "and the last one"
  SHOWN_PAYMENTS = 4

  # Whether to offer the page at all: an AI switch, and the loan's first terms
  def loan_describe_offered?(loan) = policy(LoanTermsDraft.new(loan:, entity_id: loan.entity_id)).draft?

  def loan_term_value(path, value, currency)
    return "Not set" if value.blank?

    _, kind, spec = LoanTermPaths::FIELDS.fetch(path)
    case kind
    when :rows then safe_join(value.map { |row| tag.div(loan_term_row(row, currency)) })
    when :keys then value.map { |key| spec[key] }.to_sentence
    when :choice then spec.fetch(value, value)
    else loan_term_plain(kind, value, currency)
    end
  end

  def loan_term_plain(kind, value, currency)
    case kind
    when :date then l(LoanTerms.date(value))
    when :amount then loan_money(LoanTerms.cents(value), currency)
    when :pct then loan_pct(value)
    when :days then pluralize(value.to_i, "day")
    else value
    end
  end

  # "13%, PIK 5% from 01/04/2028" or "₹2,00,00,000.00 on 01/04/2028"
  def loan_term_row(row, currency)
    return "#{loan_money(LoanTerms.cents(row['amount']), currency)} on #{l(LoanTerms.date(row['on']))}" if row["on"]

    "#{[(loan_pct(row['rate_pct']) if row['rate_pct']), ("PIK #{loan_pct(row['pik_rate_pct'])}" if row['pik_rate_pct'])].compact.join(', ')} from #{l(LoanTerms.date(row['from']))}"
  end

  SOURCE_WORDS = { "you" => "you typed it", "answer" => "your answer", "change" => "your correction" }.freeze

  # "Sentence 3, your answer"; for a term sheet the page and the words themselves (H42)
  def loan_term_source(draft, path)
    from = draft.term_sources[path].to_h
    found = draft.sentences.select { |s| Array(from["sentences"]).include?(s["no"]) }
    assumed = "assumed" if draft.questions.any? { |q| q["kind"] == "assumption" && q["path"] == path }
    words = [("#{'Sentence'.pluralize(found.size)} #{found.pluck('no').to_sentence}" if found.any?), assumed, SOURCE_WORDS[from["by"]]].compact.join(", ").upcase_first
    quotes = found.select { |s| s["page"] }.map { |s| tag.div("Page #{s['page']}: “#{s['text']}”", class: "text-muted") }
    safe_join([words, *quotes])
  end

  # The terms so far, in the page's order: [path, value]
  def loan_draft_terms(draft) = LoanTermPaths::FIELDS.keys.filter_map { |path| (value = LoanTermPaths.get(draft.terms, path)).presence && [path, value] }

  # Before and after of one option's payments: the first few and the last, marked where they differ (E40)
  def loan_payment_changes(before, after)
    return [] if after.payments.empty?

    was = before.payments.index_by(&:period_to)
    now = after.payments.index_by(&:period_to)
    dates = (was.keys | now.keys).sort
    (dates.first(SHOWN_PAYMENTS) | dates.last(1)).map { |date| [now[date] || was[date], was[date]&.total, now[date]&.total] }
  end

  # The box or list for one term, whichever suits it
  def loan_term_field(path, value, id:)
    name = "loan_terms_draft[value]"
    aria = LoanTermPaths.label(path)
    case LoanTermPaths.kind(path)
    when :choice then select_tag(name, options_for_select(LoanTermPaths.choices(path).invert.to_a, value), id:, class: "form-select", include_blank: "Choose", 'aria-label': aria)
    when :date then date_field_tag(name, value, id:, class: "form-control", 'aria-label': aria)
    when :rows, :keys then text_field_tag(name, nil, id:, class: "form-control", maxlength: LoanTermsRound::MAX_INPUT, placeholder: "Answer in words", 'aria-label': aria)
    else number_field_tag(name, value, id:, step: "any", min: 0, class: "form-control", 'aria-label': aria)
    end
  end

  def loan_use_terms_summary(draft, version)
    replaces = version.terms.present?
    fs_action_summary([
      ["blue", "ti-file-text", "#{pluralize(loan_draft_terms(draft).size, 'term')} go into the form",
       replaces ? "They replace everything filled in there now" : "You can still change any of them there"],
      (["amber", "ti-alert-triangle", "The loan is marked Partly modelled", "Some of what was agreed changes the payments but isn't calculated"] if draft.cash_not_modelled? || LoanTerms.partly_modelled?(draft.terms)),
      ["grey", "ti-user-check", "Nothing is sent for approval", "You check the payments first, then send the terms yourself"]
    ].compact, intro_action: "Use these terms")
  end
end
