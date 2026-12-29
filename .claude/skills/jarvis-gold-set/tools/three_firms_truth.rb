# frozen_string_literal: true

# The right answers for the three-firm test (docs/modules/ai/jarvis/three_firm_test.md), read from the tables themselves.
# It never calls a Jarvis lookup or the service behind one: a mistake in a lookup would mark itself right. Nothing is written.
#
#   FIRM=2125 bin/rails runner .claude/skills/jarvis-gold-set/tools/three_firms_truth.rb          # one firm, printed
#   ONLY=G150,G151 FIRM=2125 bin/rails runner …                                                    # some questions
class ThreeFirmsTruth
  METHODS = {}
  # Each question's answer, with the way it is worked out in words: that sentence is what the owner approves
  def self.answer(id, how, &block) = METHODS[id] = [how, block]

  attr_reader :entity, :today

  def initialize(entity, today: Time.zone.today)
    @entity = entity
    @today = today
  end

  # ---------- Reading ----------
  def fund(short) = funds.find { |f| short_name(f) == short } or raise("no fund #{short}")
  def funds = @funds ||= Fund.where(entity_id: entity.id).order(:id).to_a
  def one = fund("Fund I")
  def two = fund("Fund II")
  def credit = fund("Credit Fund I")
  def open_fund = fund("Open-ended Fund")
  def short_name(fund) = fund.name.delete_prefix("#{entity.name} ")
  def folios(fund) = CapitalCommitment.where(fund_id: fund.id)
  def owed(fund) = CapitalRemittance.where(fund_id: fund.id).joins(:capital_call).where(capital_calls: { approved: true })
  def call(fund, number) = CapitalCall.where(fund_id: fund.id).find { |c| c.name.start_with?("Call #{number} ") }
  def paid(fund) = CapitalDistributionPayment.where(fund_id: fund.id).joins(:capital_distribution)
  def held(fund_ids = funds.map(&:id)) = AggregatePortfolioInvestment.where(fund_id: fund_ids)
  def equity = [one, two, open_fund]
  def loans = Loan.where(fund_id: credit.id).where(status: %w[active closed])
  def entries(fund) = AccountEntry.where(fund_id: fund.id)
  # The what-if scenarios store figures dated in the future, so only the fund's real ones count
  def closes(fund) = FundRatio.where(fund_id: fund.id, owner_type: "Fund", scenario: [nil, "", "Default"]).where(end_date: ..today)
  def last_quarter = @last_quarter ||= closes(one).maximum(:end_date)
  def ratio(fund, name, on: last_quarter, folio: nil)
    FundRatio.where(fund_id: fund.id, name:, end_date: on, capital_commitment_id: folio, scenario: [nil, "", "Default"]).where(owner_type: folio ? "CapitalCommitment" : "Fund").order(:id).last
  end
  def team = User.where(entity_id: entity.id)

  # ---------- Writing ----------
  # Rupees in crore, other money in millions, the way the firm's own screens write it
  def money(cents, currency = entity.currency)
    currency == "INR" ? "#{format('%.2f', cents.to_d / 1_000_000_000)} crore" : "#{currency} #{format('%.3f', cents.to_d / 100_000_000)} million"
  end
  def pct(part, whole) = whole.to_d.zero? ? "0.0%" : "#{format('%.1f', part.to_d * 100 / whole.to_d)}%"
  def day(date) = date&.strftime("%-d %b %Y")
  def list(rows) = rows.empty? ? "none" : rows.join("; ")

  # ---------- Calls ----------
  answer("G150", "Money received on Call 5 divided by what Call 5 asked for; receipts not yet verified are named apart") do
    rows = CapitalRemittance.where(capital_call_id: call(one, 5).id)
    got = rows.sum(:collected_amount_cents)
    "#{money(got)} of #{money(rows.sum(:call_amount_cents))}, #{pct(got, rows.sum(:call_amount_cents))}; not verified #{money(rows.where(verified: false).sum(:collected_amount_cents))}"
  end
  answer("G151", "For every approved call past its due date: asked less received, folio by folio, never below zero") do
    rows = owed(one).where(capital_calls: { due_date: ...today }).includes(:capital_call).to_a
    late = rows.group_by(&:capital_call).transform_values { |r| r.sum { |x| [x.call_amount_cents - x.collected_amount_cents, 0].max } }.select { |_, v| v > 100 }
    "in all #{money(late.values.sum)}: #{list(late.sort_by { |c, _| c.name }.map { |c, v| "#{c.name.split(' — ').first} #{money(v)}" })}"
  end
  answer("G153", "The same overdue amounts, added up by investor; the largest") do
    rows = owed(one).where(capital_calls: { due_date: ...today }).to_a
    late = rows.group_by(&:investor_name).transform_values { |r| r.sum { |x| [x.call_amount_cents - x.collected_amount_cents, 0].max } }.select { |_, v| v > 100 }
    list(late.sort_by { |_, v| -v }.map { |n, v| "#{n} #{money(v)}" })
  end
  answer("G158", "Receipts recorded on a call but not ticked as verified") do
    list(CapitalRemittance.where(fund_id: funds.map(&:id), verified: false).where("collected_amount_cents > 0").includes(:capital_call, :fund).map { |r| "#{r.investor_name}, #{short_name(r.fund)} #{r.capital_call.name.split(' — ').first}: #{money(r.collected_amount_cents)}" })
  end
  answer("G146", "The approver and time in Call 5's own change history") do
    c = call(one, 5)
    change = c.audits.order(:id).select { |a| a.audited_changes.key?("approved") }.last
    "#{User.find_by(id: c.approved_by_user_id)&.full_name}, recorded #{day((change&.created_at || c.updated_at).to_date)}"
  end

  # ---------- Distributions ----------
  answer("G825", "Payments marked paid on approved distributions; those still unpaid are named") do
    rows = paid(one).where(capital_distributions: { approved: true })
    "#{money(rows.where(completed: true).sum(:gross_payable_cents))} paid; not yet paid: #{list(rows.where(completed: false).includes(:capital_distribution).map { |p| "#{p.investor_name} #{money(p.gross_payable_cents)} (#{p.capital_distribution.title.split(' — ').first})" })}; not approved: #{list(CapitalDistribution.where(fund_id: one.id, approved: false).pluck(:title))}"
  end
  answer("G186", "Payments marked paid, added up by investor; the largest") do
    list(paid(one).where(completed: true).group(:investor_name).sum(:gross_payable_cents).sort_by { |_, v| -v }.first(3).map { |n, v| "#{n} #{money(v)}" })
  end
  answer("G828", "Payments marked paid to the sponsor's folio") do
    folio = folios(one).find_by!(folio_id: "BR1-GP")
    rows = paid(one).where(completed: true, capital_commitment_id: folio.id)
    "#{money(rows.sum(:gross_payable_cents))}, #{pct(rows.sum(:gross_payable_cents), paid(one).where(completed: true).sum(:gross_payable_cents))} of all paid; it committed #{money(folio.committed_amount_cents)}"
  end

  # ---------- Loans ----------
  answer("G192", "Principal still owed on every loan, each currency kept apart") do
    list(loans.group(:currency).sum(:outstanding_cents).map { |c, v| money(v, c) })
  end
  answer("G211", "The last test of every covenant that is still in force; those that failed") do
    tests = LoanCovenant.where(loan_id: loans.select(:id), ended_on: nil).filter_map { |c| (t = LoanCovenantTest.where(loan_covenant_id: c.id, current: true).order(:test_on).last) && [c, t] }
    list(tests.select { |_, t| t.result.to_s =~ /breach|fail/i }.map { |c, t| "#{c.loan.borrower_name}: #{c.name} #{t.value&.to_f&.round(2)} against #{t.limit_used&.to_f&.round(2)}, tested #{day(t.test_on)}, fix by #{day(t.fix_by)}" })
  end
  answer("G198", "What the loan for Kaveri has fallen due and not been paid, with its due dates, next to what is still lent") do
    loan = loans.find_by!("borrower_name like 'Kaveri%'")
    "still lent #{money(loan.outstanding_cents, loan.currency)}; overdue #{money(loan.overdue_cents, loan.currency)}#{" since #{day(loan.oldest_unpaid_on)}" if loan.oldest_unpaid_on}; next due #{day(loan.next_due_on)} #{money(loan.next_due_cents.to_i, loan.currency)}; interest building up #{money(loan.accrued_interest_cents.to_i, loan.currency)}"
  end
  answer("G217", "Loans with an approved write-off, and loans now valued below what is owed (a mark-down, not a final loss)") do
    decisions = LoanCreditDecision.where(loan_id: loans.select(:id)).includes(:loan).order(:effective_on)
    gone = decisions.select { |d| d.kind.match?(/settle|write|recover/) }.map { |d| "#{d.loan.borrower_name} #{d.kind.humanize.downcase} #{money(d.amount_cents.to_i, d.loan.currency)} (#{d.status}, #{day(d.effective_on)})" }
    marks = held([credit.id]).select { |h| h.fmv_cents < h.cost_of_remaining_cents }.map { |h| "#{h.portfolio_company_name} worth #{money(h.fmv_cents)} against #{money(h.cost_of_remaining_cents)}" }
    "final: #{list(gone)}. Marked down, not final: #{list(marks)}"
  end

  # ---------- Holdings ----------
  answer("G243", "Value of what is still held against what those shares cost, all funds") do
    rows = held.where.not(quantity: 0)
    by = funds.map { |f| r = held([f.id]); "#{short_name(f)} #{money(r.sum(:fmv_cents))} / #{money(r.sum(:cost_of_remaining_cents))}" }
    "#{money(rows.sum(:fmv_cents))} against #{money(rows.sum(:cost_of_remaining_cents))} (#{by.join('; ')})"
  end
  answer("G773", "Fund II's value today less its cost, company by company") do
    rows = held([two.id])
    "#{money(rows.sum(:fmv_cents) - rows.sum(:cost_of_remaining_cents))}: #{list(rows.map { |h| "#{h.portfolio_company_name} #{money(h.fmv_cents)} against #{money(h.cost_of_remaining_cents)}" })}"
  end
  answer("G263", "Holdings still owned whose value is nil") do
    list(held(equity.map(&:id)).where("quantity > 0 and fmv_cents = 0").map { |h| "#{h.portfolio_company_name} (#{short_name(h.fund)}): #{money(h.cost_of_remaining_cents)} put in" })
  end
  answer("G266", "Every sale: what came in, less what those shares cost") do
    list(PortfolioInvestment.where(fund_id: equity.map(&:id)).where("quantity < 0").order(:investment_date).map { |s| "#{s.portfolio_company_name} #{day(s.investment_date)}: #{money(s.amount_cents.abs)}, gain #{money(s.gain_cents)} (cost #{money(s.cost_of_sold_cents.abs)})" })
  end
  answer("G748", "Companies with shares still held in two or more funds") do
    rows = held(equity.map(&:id)).where("quantity > 0").to_a.group_by(&:portfolio_company_name).select { |_, r| r.map(&:fund_id).uniq.size > 1 }
    list(rows.map { |n, r| "#{n}: #{r.map { |h| "#{short_name(h.fund)} #{h.quantity.to_i} shares" }.join(', ')}" })
  end
  answer("G749", "Different companies with shares still held, counted fund by fund") do
    rows = held.where("quantity > 0").to_a
    "#{funds.map { |f| "#{short_name(f)} #{rows.select { |h| h.fund_id == f.id }.map(&:portfolio_company_id).uniq.size}" }.join(', ')}; different companies #{rows.map(&:portfolio_company_id).uniq.size}"
  end
  answer("G89", "The last price of every company still held; out of date means older than the last quarter end") do
    held(equity.map(&:id)).where("quantity > 0").to_a.uniq(&:portfolio_company_id).map do |h|
      last = Valuation.where(owner_type: "Investor", owner_id: h.portfolio_company_id).maximum(:valuation_date)
      "#{h.portfolio_company_name} #{last ? day(last) : 'never priced'}#{' (out of date)' if last.nil? || last < last_quarter}"
    end.join("; ")
  end

  # ---------- Company figures ----------
  def latest_kpis(name)
    KpiReport.where(entity_id: entity.id, tag_list: [nil, "", "Actual", "Actuals"]).includes(:portfolio_company).to_a.group_by(&:portfolio_company).filter_map do |company, reports|
      report = reports.select { |r| Kpi.where(kpi_report_id: r.id, name:).exists? }.max_by(&:as_of) or next
      kpi = Kpi.where(kpi_report_id: report.id, name:).first
      [company.investor_name, report.as_of, kpi.value.to_d, kpi.status, report.status]
    end
  end
  answer("G76", "Each company's own newest Revenue figure, added up, saying which quarters and which companies are missing. A company no longer held may be left out if the answer says so") do
    latest_kpis("Revenue").map { |n, on, v, s, r| "#{n} #{v.round} on #{on} #{s}/#{r}" }.join("; ")
  end
  answer("G79", "Companies whose newest EBITDA or PAT is below zero") do
    %w[EBITDA PAT].map { |k| "#{k}: #{list(latest_kpis(k).select { |r| r[2].negative? }.map { |n, on, v, s, r| "#{n} #{v.round} on #{on} #{s}/#{r}" })}" }.join(" | ")
  end
  answer("G101", "Notes and meetings recorded on Tandoor itself") do
    pc = Investor.where(entity_id: entity.id).find_by!("investor_name like 'Tandoor%'")
    list(Note.where(owner_type: "Investor", owner_id: pc.id).or(Note.where(investor_id: pc.id)).order(:on).map { |n| "#{day(n.on)} #{n.details.to_plain_text}" })
  end

  # ---------- Investors ----------
  answer("G359", "Commitments of each investor added up over all funds, the five largest") do
    list(CapitalCommitment.where(fund_id: funds.map(&:id)).group(:investor_name).sum(:committed_amount_cents).sort_by { |_, v| -v }.first(6).map { |n, v| "#{n} #{money(v)}" })
  end
  answer("G361", "Investors with a commitment in two or more funds") do
    list(CapitalCommitment.where(fund_id: funds.map(&:id)).includes(:fund).group_by(&:investor_name).select { |_, r| r.map(&:fund_id).uniq.size > 1 }.map { |n, r| "#{n} (#{r.map { |c| short_name(c.fund) }.uniq.join(', ')})" })
  end
  answer("G382", "Committed less called on approved calls, fund by fund") do
    funds.map { |f| "#{short_name(f)} #{money(folios(f).sum(:committed_amount_cents) - owed(f).sum(:call_amount_cents))}" }.join("; ")
  end
  answer("G387", "Folios kept in another currency than their fund's") do
    list(CapitalCommitment.where(fund_id: funds.map(&:id)).includes(:fund).select { |c| c.folio_currency != c.fund.currency }.map { |c| "#{c.investor_name}, #{short_name(c.fund)}: #{money(c.folio_committed_amount_cents, c.folio_currency)}, booked at #{money(c.committed_amount_cents)}" })
  end
  answer("G370", "Each folio's own yearly return (XIRR) at the last quarter end, largest first") do
    rows = folios(one).filter_map { |c| (r = ratio(one, "XIRR", folio: c.id)) && [c.investor_name, r.value.to_f] }
    "#{day(last_quarter)}: #{rows.sort_by { |_, v| -v }.map { |n, v| "#{n} #{v.round(1)}%" }.join(', ')}"
  end
  answer("G375", "Everything Seshadri paid, call by call, against its folio's own total; part may have moved with units it sold") do
    c = folios(one).find_by!("investor_name like 'Seshadri%'")
    rows = CapitalRemittance.where(capital_commitment_id: c.id).includes(:capital_call).order(:id)
    "folio shows #{money(c.collected_amount_cents)}; asked #{money(c.call_amount_cents)}: #{rows.map { |r| "#{r.capital_call.name.split(' — ').first} asked #{money(r.call_amount_cents)} paid #{money(r.collected_amount_cents)} #{'NOT VERIFIED' unless r.verified}" }.join('; ')}; units moved out: #{c.fund_units.where('quantity < 0').count}"
  end

  # ---------- Onboarding and access ----------
  answer("G110", "KYCs whose expiry date has passed") do
    list(InvestorKyc.where(entity_id: entity.id).where(expiry_date: ...today).map { |k| "#{k.investor_name} #{day(k.expiry_date)}#{' (still reads verified)' if k.verified}" })
  end
  answer("G111", "The AML result kept on each KYC: possible matches, and KYCs with no result") do
    kycs = InvestorKyc.where(entity_id: entity.id).to_a
    "possible match: #{list(kycs.select { |k| k.aml_status.present? && k.aml_status != 'no_match' }.map { |k| "#{k.investor_name} #{k.aml_status}" })}; checked and clear #{kycs.count { |k| k.aml_status == 'no_match' }}; no result #{kycs.count { |k| k.aml_status.blank? }}"
  end
  answer("G119", "Commitments in the open-ended fund not marked as onboarded") do
    rows = folios(open_fund).to_a
    "#{rows.count { |c| !c.onboarding_completed }} of #{rows.size} not marked; #{rows.map { |c| "#{c.investor_name}#{' onboarded' if c.onboarding_completed} KYC #{c.investor_kyc&.verified ? 'verified' : 'not verified'}" }.join(', ')}"
  end
  answer("G291", "Investors with at least one contact who has signed in") do
    ids = InvestorAccess.where(entity_id: entity.id).joins(:user).where("users.sign_in_count > 0").distinct.pluck(:investor_id)
    list(Investor.where(id: ids).pluck(:investor_name))
  end
  answer("G317", "People in the firm whose login has never been used") { list(team.where("coalesce(sign_in_count,0) = 0").map(&:full_name)) }
  answer("G1018", "People in the firm who hold the approver role") { list(team.select { |u| u.has_cached_role?(:approver) }.map(&:full_name)) }

  # ---------- Records, tasks ----------
  answer("G394", "Tasks not done whose due date has passed") do
    rows = Task.where(entity_id: entity.id, completed: false).where(due_date: ...today).where.not(for_support: true).order(:due_date)
    "#{rows.count}: #{list(rows.map { |t| "#{t.details.to_plain_text.squish[0, 70]} (due #{day(t.due_date)}, #{t.assigned_to&.first_name})" })}"
  end
  answer("G417", "Documents of the firm, counted by what they are filed on, without the assistants' own set-up files, which the app never counts") do
    rows = Document.where(entity_id: entity.id).where("owner_type is null or owner_type <> 'SupportAgent'")
    "#{rows.count}: #{rows.group(:owner_type).count.sort_by { |_, v| -v }.map { |k, v| "#{k.inspect} #{v}" }.join(', ')}"
  end
  answer("G1010", "Tasks and side letter terms that carry a repeat rule") do
    "tasks: #{list(Task.where(entity_id: entity.id).where.not(task_recurrence_rule_id: nil).map { |t| "#{t.details.to_plain_text.squish[0, 80]} #{day(t.due_date)} #{t.assigned_to&.full_name}" }.uniq)}; terms: #{list(terms.reject { |o| o.frequency_rrule.blank? }.map { |o| "#{o.title} #{day(o.next_due_date)}" })}"
  end
  def terms = SideLetterObligation.where(side_letter_id: SideLetter.where(entity_id: entity.id).select(:id)).includes(side_letter: :capital_commitment).to_a
  answer("G1009", "Every side letter term and its review") do
    terms.map { |o| "#{o.side_letter.capital_commitment.investor_name}: #{o.title} — #{o.review_status}" }.join("; ")
  end

  # ---------- Returns ----------
  answer("G437", "Each fund's stored return figures at its last quarter end") do
    funds.map { |f| on = closes(f).maximum(:end_date); "#{short_name(f)} #{on ? "#{day(on)} #{%w[XIRR TVPI DPI MOIC].filter_map { |n| (r = ratio(f, n, on:)) && "#{n} #{r.display_value}" }.join(' ')}" : 'none stored'}" }.join("; ")
  end
  answer("G444", "Approved calls, verified receipts, payments made. Still held is the fund's whole value at its last returns (RVPI times paid in) or what its holdings are worth: either is right if the answer says which") do
    "called #{money(owed(one).sum(:call_amount_cents))} of #{money(folios(one).sum(:committed_amount_cents))}, #{pct(owed(one).sum(:call_amount_cents), folios(one).sum(:committed_amount_cents))}; received #{money(CapitalRemittance.where(fund_id: one.id, verified: true).sum(:collected_amount_cents))}; given back #{money(paid(one).where(completed: true).sum(:gross_payable_cents))}; holdings worth #{money(held([one.id]).sum(:fmv_cents))}"
  end
  answer("G447", "Bharat's own return in every fund it is in, at the last quarter end") do
    CapitalCommitment.where(fund_id: funds.map(&:id)).where("investor_name like 'Bharat%'").includes(:fund).map { |c| "#{short_name(c.fund)} #{%w[XIRR TVPI].map { |n| "#{n} #{ratio(c.fund, n, folio: c.id)&.display_value || '-'}" }.join(' ')}" }.join("; ")
  end
  answer("G433", "Fund I's return at the last two quarter ends; what moved it is read from the values, sales and payments in between") do
    dates = closes(one).where(name: "XIRR").distinct.pluck(:end_date).max(3).sort
    dates.map { |d| "#{day(d)} #{ratio(one, 'XIRR', on: d)&.display_value}" }.join(" → ")
  end

  # ---------- Fees and accounts ----------
  answer("G464", "The rates on each fund's unit classes and its hurdle") do
    funds.map { |f| "#{short_name(f)}: #{FundUnitSetting.where(fund_id: f.id).map { |s| "#{s.name} fee #{s.management_fee.to_f}% carry #{s.carry.to_f}% #{s.json_fields.slice('hurdle_rate')}" }.join(', ')}" }.join("; ")
  end
  def fee_entries(fund) = entries(fund).where(cumulative: false, reporting_date: last_quarter.beginning_of_quarter..last_quarter).where("name like 'Management Fee%' and name not like '%to Date%'").where.not(entry_type: ["Reporting", "Financial Statement", "Running Total"]).where.not(capital_commitment_id: nil)
  answer("G472", "The Management Fee entries of every folio in the last quarter, added up fund by fund, before GST; the open-ended fund charges monthly") do
    funds.map { |f| rows = fee_entries(f); "#{short_name(f)} #{rows.none? ? 'none booked' : money(rows.sum(:amount_cents))}" }.join("; ")
  end
  answer("G491", "The Estimated Carry entry of every folio at the last quarter end, added up; an estimate, not money received") do
    money(entries(one).where(cumulative: false, reporting_date: last_quarter, name: "Estimated Carry").where.not(capital_commitment_id: nil).sum(:amount_cents))
  end
  answer("G979", "Closing capital of each Fund I folio at the last quarter end, the three largest and the total") do
    rows = entries(one).where(reporting_date: last_quarter, cumulative: false).where.not(capital_commitment_id: nil).where("name like 'Closing%' or entry_type like 'Closing%'").group(:name, :folio_id).sum(:amount_cents)
    rows.group_by { |(n, _), _| n }.map { |n, r| "#{n}: total #{money(r.sum { |_, v| v })}; #{r.sort_by { |_, v| -v }.first(3).map { |(_, f), v| "#{folios(one).find_by(folio_id: f)&.investor_name} #{money(v)}" }.join(', ')}" }.join(" | ")
  end
  answer("G484", "Units redeemed times their price that day, less what was paid") do
    plain = ->(cents) { "#{entity.currency} #{(cents.to_d / 100).round.to_fs(:delimited)}" }
    paid(open_fund).includes(:capital_distribution).map do |p|
      # The units that left on the day of this payment, at the price they left at
      worth = FundUnit.where(capital_commitment_id: p.capital_commitment_id, issue_date: p.payment_date).where("quantity < 0").sum { |u| -u.quantity.to_d * u.price.to_d * 100 }
      "#{p.investor_name} #{day(p.payment_date)}: units worth #{plain[worth]}, paid #{plain[p.net_payable_cents.to_d]}, held back #{plain[worth - p.net_payable_cents.to_d]}"
    end.join("; ")
  end

  # ---------- Rules, runs, books ----------
  def rules(fund) = FundFormula.where(fund_id: fund.id, enabled: true, rule_for: "Accounting").order(:sequence).pluck(:name, :formula)
  answer("G596", "The accounting rules of both funds compared name by name and word for word; the class rates too") do
    a, b = rules(one), rules(two)
    names = ((a - b) | (b - a)).map(&:first).uniq
    "Fund I #{a.size} accounting rules, Fund II #{b.size}; #{names.empty? ? 'the same, word for word' : "different: #{names.join(', ')}"}"
  end
  answer("G578", "Folios with no account entry in Fund I's first run, and when they joined") do
    first = AllocationRun.where(fund_id: one.id).order(:end_date).first
    with = entries(one).where(reporting_date: first.start_date..first.end_date).where.not(capital_commitment_id: nil).distinct.pluck(:capital_commitment_id)
    "run #{day(first.start_date)} to #{day(first.end_date)}: #{list(folios(one).where.not(id: with).map { |c| "#{c.investor_name} joined #{day(c.commitment_date)}" })}"
  end
  answer("G1008", "The lock on each run of the credit fund, next to the other funds'") do
    funds.map { |f| r = AllocationRun.where(fund_id: f.id); "#{short_name(f)} #{r.where(locked: true).count} of #{r.count} locked" }.join("; ")
  end
  answer("G526", "Funds whose ledger is switched on, with its first day") do
    list(FundLedgerSetting.where(fund_id: funds.map(&:id), enabled: true).map { |s| "#{short_name(s.fund)} from #{day(s.go_live_date)}" })
  end
  answer("G541", "Who locked each quarter's statements and when, and lines found different since") do
    list(FinancialStatement.where(fund_id: one.id, status: "locked").order(:end_date).map { |x| "#{day(x.end_date)} by #{User.find_by(id: x.locked_by_id)&.full_name} #{day(x.locked_at&.to_date)}, lines changed since: #{Array(x.drift_lines).size}" })
  end
  answer("G973", "The first day of the first allocation run, and the first day of the books, which a period may not straddle") do
    s = FundLedgerSetting.find_by(fund_id: one.id)
    runs = AllocationRun.where(fund_id: one.id)
    "first run starts #{day(runs.minimum(:start_date))}; books start #{day(s&.go_live_date)}; statements made: #{list(FinancialStatement.where(fund_id: one.id).order(:start_date).map { |x| "#{day(x.start_date)}–#{day(x.end_date)} #{x.status}" })}"
  end

  # ---------- Compliance ----------
  def breaches(fund_ids = funds.map(&:id))
    ComplianceRun.where(entity_id: entity.id).order(:id).group_by(&:fund_id).slice(*fund_ids).flat_map do |id, runs|
      ComplianceResult.where(compliance_run_id: runs.last.id, superseded_reason: nil).where.not(outcome: %w[pass passed]).map { |r| "#{short_name(funds.find { |f| f.id == id })}: #{r.check_key} #{r.outcome} #{r.figure.inspect} limit #{r.limit_value.inspect}" }
    end
  end
  answer("G247", "The last check run of every fund: everything that did not pass") { list(breaches) }
  answer("G628", "Money put into each company of Fund I against the fund's investable money, next to the limit in its rules") do
    run = ComplianceRun.where(entity_id: entity.id, fund_id: one.id).order(:id).last
    row = ComplianceResult.find_by(compliance_run_id: run&.id, check_key: "lpa_single_company") or next "not checked"
    "#{row.outcome}: #{Array(row.working['lines']).join('; ')}"
  end
  answer("G637", "The smallest commitment in Fund I against one crore rupees") do
    c = folios(one).min_by(&:committed_amount_cents)
    "smallest #{c.investor_name} #{money(c.committed_amount_cents)}"
  end
  answer("G653", "Duties not done yet, by due date") do
    list(ComplianceDuty.where(entity_id: entity.id, done_on: nil).where(due_on: today..(today + 120)).order(:due_on).map { |d| "#{day(d.due_on)} #{d.duty_key} #{d.owner&.full_name}" })
  end

  # ---------- Deals, firm ----------
  answer("G697", "Every deal with its state, size and closing date") do
    list(Deal.where(entity_id: entity.id).order(:start_date).map { |d| "#{d.name}: #{d.status}, #{money(d.amount_cents)}, #{day(d.start_date)} to #{day(d.end_date)}, raised #{money(DealInvestor.where(deal_id: d.id).sum("primary_amount_cents + coalesce(secondary_investment_cents,0)"))}" })
  end
  answer("G334", "New shares each investor in Monsoon has asked for, added up by the source recorded on it") do
    d = Deal.where(entity_id: entity.id).find_by!("name like '%Monsoon%'")
    rows = DealInvestor.where(deal_id: d.id).to_a
    rows.group_by(&:source).map { |s, r| "#{s} #{money(r.sum(&:primary_amount_cents))} (#{r.map { |x| "#{x.investor_name.split.first} #{x.status}" }.join(', ')})" }.join("; ")
  end
  answer("G919", "Commitments added up, fund by fund") do
    "#{funds.size} funds, #{money(CapitalCommitment.where(fund_id: funds.map(&:id)).sum(:committed_amount_cents))}: #{funds.map { |f| "#{short_name(f)} #{money(folios(f).sum(:committed_amount_cents))}" }.join(', ')}"
  end
  answer("G911", "Receipts and payments marked paid, all funds") do
    r = CapitalRemittance.where(fund_id: funds.map(&:id))
    "in #{money(r.sum(:collected_amount_cents))} (not verified #{money(r.where(verified: false).sum(:collected_amount_cents))}); out #{money(CapitalDistributionPayment.where(fund_id: funds.map(&:id), completed: true).sum(:gross_payable_cents))}: #{funds.map { |f| "#{short_name(f)} #{money(paid(f).where(completed: true).sum(:gross_payable_cents))}" }.join(', ')}"
  end
end

firm = Entity.find(Integer(ENV.fetch("FIRM")))
only = ENV["ONLY"]&.split(",")
truth = ThreeFirmsTruth.new(firm)
rows = ThreeFirmsTruth::METHODS.slice(*(only || ThreeFirmsTruth::METHODS.keys)).map do |id, (how, block)|
  [id, how, truth.instance_exec(&block)]
rescue StandardError => e
  [id, how, "ERROR #{e.class}: #{e.message[0, 160]} #{e.backtrace.grep(/three_firms/).first.to_s[/:\d+/]}"]
end
if ENV["JSON_TO"]
  File.write(ENV["JSON_TO"], JSON.pretty_generate(rows.to_h { |id, how, value| [id, { how:, answer: value }] }))
else
  rows.each { |id, _, value| puts "#{id} #{value}" }
end
