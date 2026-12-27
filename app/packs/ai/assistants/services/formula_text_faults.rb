# frozen_string_literal: true

# What the text of a rule gives away: a division nothing guards, a name, a date or a rate typed in, a running total kept on a balance, a kind of
# rule no longer in use, or text that cannot be read or would be refused. Read as text; never evaluated.
class FormulaTextFaults < FormulaFinding::Check
  # Shorter words of a name match by accident
  MIN_PART = 6
  MAX_SHOWN = 5

  private

  def find = [unreadable, refused, divisions, typed_names, typed_days, rates, running_totals]

  def rules = book.running

  def unreadable
    old = rules.reject { |rule| FundFormula::TYPES.include?(rule.rule_type) }
    broken = rules.select { |rule| rule.text.error }
    clean!("every rule is of a kind in use, and its text can be read") if old.empty? && broken.empty?
    [(finding("rules that do nothing", "problem", "#{count(old.size, 'rule')} #{old.one? ? 'is' : 'are'} of a kind no longer in use.", rules: old, affects: "#{old.one? ? 'it makes' : 'they make'} no entries, with no warning", todo: "Ask CapHive support for a current kind of rule") if old.any?),
     (finding("rules that cannot be read", "problem", "The text of #{count(broken.size, 'rule')} cannot be read.", rules: broken, affects: "the run stops there", todo: "Ask CapHive support to correct it") if broken.any?)]
  end

  # The sandbox's own check of the text. It decides only where it is switched on
  def refused
    odd = rules.select { |rule| odd?(rule) }
    return clean!("no rule uses anything rules may not use") if odd.empty?

    strict = FormulaSandbox.mode == "enforce"
    finding("rules that may be refused", strict ? "problem" : "note", "#{count(odd.size, 'rule')} #{odd.one? ? 'uses' : 'use'} something new rules may not use.", rules: odd,
                                                                                                                                                                  affects: strict ? "the run stops there" : "nothing today: older rules still run", todo: "Ask CapHive support to rewrite #{odd.one? ? 'it' : 'them'}")
  end

  def odd?(rule)
    FormulaSandbox.fund_formula_evaluated?(rule.rule_type) && FormulaSandbox.safe_violations(rule.formula, profile: rule.record.sandbox_profile, locals: FormulaSandbox.fund_formula_locals(rule.rule_type)).any?
  rescue SystemStackError
    # Too long a sum to look through; counted among what was not followed
    false
  end

  # One finding for each thing divided by
  def divisions
    open = rules.flat_map { |rule| rule.text.divisions.reject(&:guarded).map { |division| [division.by, rule] } }
    guarded = rules.count { |rule| rule.text.divisions.any?(&:guarded) }
    return clean!("no division that can be read from the text can be by zero: the rules divide only by fixed numbers#{", or test for zero somewhere (#{count(guarded, 'rule')})" if guarded.positive?}") if open.empty?

    open.group_by(&:first).map do |by, found|
      finding("dividing by zero", "check", "#{count(found.map(&:last).uniq.size, 'rule')} #{found.map(&:last).uniq.one? ? 'divides' : 'divide'} by #{by} and #{found.map(&:last).uniq.one? ? 'does' : 'do'} not test for zero.", rules: found.map(&:last), sure: :likely,
                                                                                                                                                                                                                                 affects: "the run stops at the first investor for whom it is zero", todo: "Ask CapHive support to have the rule give nil when it is zero")
    end.sort_by { |found| -found.rules.size }
  end

  # ---- Typed in ----------------------------------------------------------------------------------------------------------------------------

  def typed_names
    found = rules.filter_map { |rule| (names = names_in(rule)).any? && [rule, names] }
    return clean!("no rule names an investor, a folio or a company") if found.empty?

    exact = found.any? { |_, names| names.any?(&:last) }
    said = found.flat_map { |_, names| names.map(&:first) }
    finding("names typed into a rule", "check", "#{count(found.size, 'rule')} #{found.one? ? 'names' : 'name'} an investor, a folio or a company: #{listed(said, MAX_SHOWN)}.", rules: found.map(&:first), sure: exact ? :certain : :likely,
                                                                                                                                                                                affects: "only those named are treated differently; a new investor or company, or a changed name, is not", todo: "Check that it is meant, and still right", names: said)
  end

  # [[what is named, is it exact]]
  def names_in(rule)
    own = book.makers.keys.to_set | book.makers_by_type.keys | data.classes.keys.map(&:downcase)
    texts = rule.text.strings.map(&:downcase).uniq.reject { |text| own.include?(text) }
    texts.filter_map { |text| named(text) } | rule.text.numbers.uniq.filter_map { |number| ids[number] && [ids[number], false] }
  end

  def named(text)
    return [people[text], true] if people.key?(text)
    return if text.size < MIN_PART

    near = people.keys.find { |name| name.start_with?(text) }
    near && [people[near], false]
  end

  def people
    @people ||= data.folios.flat_map { |folio| [[folio.investor.to_s.downcase, folio.investor], [folio.folio_id.to_s.downcase, "folio #{folio.folio_id}"]] }
                    .concat(companies.map { |_, name| [name.to_s.downcase, name] }).reject { |key, _| key.blank? }.to_h
  end

  def ids
    @ids ||= companies.to_h.merge(data.folios.to_h { |folio| [folio.investor_id, folio.investor] }, data.folios.to_h { |folio| [folio.id, folio.investor] })
  end

  def companies = @companies ||= data.visible(PortfolioInvestment).where(fund_id: data.fund.id).unscope(:order).distinct.pluck(:portfolio_company_id, :portfolio_company_name)

  def typed_days
    dated = rules.select { |rule| rule.text.typed_days.any? }
    return clean!("no rule has a date typed in") if dated.empty?

    finding("dates typed into a rule", "note", "#{count(dated.size, 'rule')} #{dated.one? ? 'has' : 'have'} a date typed in.", rules: dated, sure: :likely, affects: "a rule made for one period does nothing, or the wrong thing, in the next",
                                                                                                                               todo: "Check that the dates still fit the next period")
  end

  def rates
    typed = rules.flat_map { |rule| rule.text.rates.uniq.map { |rate| [rate, rule] } }
    return clean!("no rate is typed into a rule") if typed.empty?

    said = typed.group_by(&:first).map { |rate, found| "#{rate} in #{listed(found.map { |_, rule| rule.name }, 3)}" }
    finding("rates typed into a rule", "note", "Typed in, not read from the class: #{listed(said, MAX_SHOWN)}.", rules: typed.map(&:last), sure: :likely, affects: "when the rate changes, the rule has to be changed too",
                                                                                                                 todo: "Check that each is the rate in force")
  end

  # ---- Running totals ----------------------------------------------------------------------------------------------------------------------

  def running_totals
    odd = rules.select { |rule| (rule.roll_up || rule.generate_ytd_qtly) && rule.balance? && !rule.running? }
    return clean!("no running total is kept on a balance") if odd.empty?

    used = rules.any? { |rule| rule.text.calls?("cumulative_account_entry") || rule.text.mentions?(/cumulative:\s*true/) }
    finding("running totals on a balance", "note", "#{count(odd.size, 'rule')} #{odd.one? ? 'keeps' : 'keep'} a running total of a balance: it adds one period end to the next and means nothing.#{beside(odd)}", rules: odd, sure: :likely,
                                                                                                                                                                                                                  affects: used ? "at least one rule reads running totals: check which" : "no other rule reads those totals; the balances themselves are right", todo: "Ignore the totals, or have Roll Up switched off")
  end

  # The largest beside the real balance, from the last period's last day
  def beside(odd)
    return unless data.last_period

    sums = data.entries(data.last_period.to).where(name: odd.map(&:name)).where.not(capital_commitment_id: nil).group(:name, :cumulative).sum(:amount_cents)
    name = odd.map(&:name).select { |one| sums[[one, true]] && sums[[one, false]].to_d.nonzero? }.max_by { |one| (sums[[one, true]] / sums[[one, false]]).abs }
    name && " #{name} shows #{data.money(sums[[name, true]])} beside the real #{data.money(sums[[name, false]])} at #{data.date(data.last_period.to)}."
  end
end
