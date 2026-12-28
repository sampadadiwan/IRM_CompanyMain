class DemoEntity
  class Setup
    # Late and part payments, expired KYCs, missing KPIs, calls nobody has approved, broken limits and a big loan in default.
    # 10% hurdle and no catch-up. This is the SEALED firm: Jarvis is scored on it, and nobody reads which of its answers failed.
    MESSY = {
      names: :indian, kpi_seed: "messy", about: "Turnaround and growth equity in Indian companies",
      fund_one: { classes: [["Class A", 2.25, 18, false], ["Class B", 0, 0, true]], hurdle: 0.10, catch_up: false },
      fund_two: {
        classes: [["Class A", 2, 18, false], ["Class B", 0, 0, true]], hurdle: 0.10, catch_up: false, opens: [9, 34], call: 11, costs: 0.07,
        folios: { "BR2-001" => ["Malhotra Holdings Pvt Ltd", 30], "BR2-002" => ["Bharat Pension Trust", 55], "BR2-003" => ["Seshadri Family Trust", 15], "BR2-GP" => ["Banyan Ridge Sponsor LLP", 5] },
        outcomes: { "BR2-003" => { pay: 0 } },
        buys: [{ company: "CareFirst", shares: 90_000, after: 25, premium: 1.05, notes: "Fund II took what Fund I could not; advisory committee consent obtained" }],
        meridian: { shares: 30_000, crores: 3, after: 38 }
      },
      lps: {
        "BR1-001" => { name: "Bharat Pension Trust", crores: 48, kyc: :verified, city: "New Delhi" },
        "BR1-002" => { name: "Vridhi Insurance Co Ltd", crores: 32, kyc: :expired, city: "Mumbai" },
        "BR1-003" => { name: "Ganga Endowment Fund", crores: 22, kyc: :draft, city: "Varanasi" },
        "BR1-004" => { name: "Iyer Family Office", crores: 25, kyc: :verified, city: "Chennai" },
        "BR1-005" => { name: "Malhotra Holdings Pvt Ltd", crores: 34, kyc: :verified, city: "Gurugram" },
        "BR1-006" => { name: "Priya Raman", crores: 6, kyc: :expired, city: "Bengaluru", individual: true },
        "BR1-007" => { name: "Coromandel Capital LLP", crores: 14, kyc: :verified, city: "Hyderabad" },
        "BR1-008" => { name: "Vikram Bose", foreign: true, kyc: :aml, city: "Singapore", individual: true, residency: "foreign" },
        "BR1-009" => { name: "Seshadri Family Trust", crores: 18, kyc: :aml, city: "Coimbatore" },
        "BR1-GP" => { name: "Banyan Ridge Sponsor LLP", crores: 6, kyc: :verified, city: "Mumbai", unit: "Class B", category: "GP" },
        "BR1-010" => { name: "Silverline Fund of Funds", crores: 20, kyc: :expired, city: "Mumbai", close: "Second Close" }
      },
      late_close: { folio: "BR1-010", at: [1, 3], paid_after: 40 },
      secondary: { buyer: { name: "Nilgiri Holdings Pvt Ltd", kyc: :draft, city: "Ooty" }, folio: "BR1-011", from: "BR1-004", ratio: 60, at: [9, 15] },
      top_ups: [{ folio: "BR1-001", crores: 10, at: [5, 20], reason: "Took up part of what others could not" }],
      calls: [
        { number: 1, purpose: "First companies", pct: 30, at: [0, 18], outcomes: { "BR1-009" => { days: 12 } } },
        { number: 2, purpose: "SkillSprout and Tandoor", pct: 16, at: [1, 6], outcomes: { "BR1-006" => { pay: 0.7 } } },
        { number: 3, purpose: "CareFirst and Aster Labs", pct: 17, at: [3, 10], outcomes: { "BR1-009" => { pay: 0 }, "BR1-003" => { pay: 0.8 } } },
        { number: 4, purpose: "Rescue money for SwiftRoute", pct: 9, at: [6, 4], outcomes: { "BR1-009" => { pay: 0 }, "BR1-006" => { pay: 0 }, "BR1-008" => { days: 9 } }, excluded: ["BR1-001"] },
        { number: 5, purpose: "Fees and reserves", pct: 5, at: [:today, -50], days_to_pay: 15, secondary: true,
          outcomes: { "BR1-009" => { pay: 0 }, "BR1-006" => { pay: 0, notice: false, verify: false }, "BR1-007" => { pay: 0.4 }, "BR1-003" => { verify: false }, "BR1-010" => { pay: 0 } } },
        { number: 6, purpose: "Kirana follow-on", pct: 7, at: [:today, 3], secondary: true, approve: false }
      ],
      purchases: [
        { profile: 7, at: [0, 48], stake: 0.07, rerate: 0.5, kpis: { markdown: nil, growth: 0.08, multiple: 4.5 } },
        { profile: 5, at: [0, 74], stake: 0.08, written_off: true, kpis: { growth: -0.04 } }, { profile: 2, at: [1, 40], stake: 0.05, last_priced: 8 },
        { profile: 1, at: [1, 64], stake: 0.06 }, { profile: 6, at: [3, 42], stake: 0.06, last_priced: 9 }, { profile: 0, at: [3, 60], stake: 0.09, foreign: true, rerate: -0.15 },
        { profile: 4, at: [4, 35], stake: 0.05 }, { profile: 3, at: [4, 52], stake: 0.05, rerate: 0.12, kpis: { growth: 0.035, valuation: nil } }
      ],
      follow_ons: [{ company: "SwiftRoute", shares: 500_000, at: [6, 28], premium: 1.0, notes: "Rescue round" },
                   { company: "SkillSprout", shares: 120_000, at: [8, 30], premium: 1.06, notes: "Follow-on round at a 6% step-up" }],
      bridge: { company: "Urban", crores: 1.5, notes: 150_000, at: [10, 12], converted: [10, 70], discount: 0.25 },
      exits: [
        { company: "SkillSprout", share: 0.3, at: [7, 38], premium: 1.0, title: "Distribution 1 — SkillSprout partial exit", unpaid: ["BR1-009", "BR1-003"] },
        { company: "Tandoor", share: 1, at: [9, 44], premium: 0.92, title: "Distribution 2 — Tandoor sale", unpaid: ["BR1-002"] }
      ],
      last_payout: { title: "Distribution 3 — Tandoor escrow", crores: 0.6, in_days: 21, approve: false },
      split: { company: "SkillSprout", into: 10 },
      costs: { legal: 0.06, trustee: 0.015, custody: 0.025, audit: 0.12, set_up: 0.7, broken_deal: 0.4, interest: 0.06, equalisation: 0.1 },
      kpis: { budgets: { "Kirana" => 1.3, "SkillSprout" => 0.9, "Aster" => 1.4 }, missing: [["Kirana", 6], ["Urban", 9], ["Sahaay", 10]], silent: ["SwiftRoute", "CareFirst"],
              waiting: ["SkillSprout", "Aster"], restated: ["Urban", 8, 1.3] },
      compliance: { company_limit: 9, late: "Kirana", unsigned: "Aster", unread: "Sahaay", over_approval: "SwiftRoute",
                    expects: %w[lpa_ic_amount lpa_ic_note lpa_single_company], note_problems: %w[missing missing not_signed signed_late], costs_entered: true },
      scenarios: { sell: ["SkillSprout", 3, 6], write_off: "Aster", mark_down: ["CareFirst", -40], follow_on: ["Kirana", 1.5, 15] },
      side_letters: {
        "BR1-005" => [["fees", "Management fee reduced to 2% for the life of the fund", "ongoing", {}, true], ["notice", "Send the audited accounts by 30 June", "one_time", { due_in: -40 }, true]],
        "BR1-002" => [["mfn", "Most favoured nation: offer any better fee term given to a smaller investor", "ongoing", { mfn_relevant: true }, false]],
        "BR1-001" => [["reporting", "Quarterly portfolio report within 30 days of quarter end", "calendar_event", { quarterly: true }, true]]
      },
      tasks: [["Issue the default notice to Seshadri Family Trust", -21, "IR", false], ["Renew the KYC of Vridhi, Priya and Silverline", -14, "Compliance", false],
              ["Chase KPI reports from SwiftRoute and CareFirst", -7, "Portfolio Company", false], ["Get CareFirst valued before the audit", -45, "Portfolio Company", false],
              ["Ask Arjun to approve Call 6", 1, "Finance", false], ["Verify Ganga's receipt for Call 5", -18, "Finance", false]],
      notes: [["BR1-009", 12, "The trustees dispute Calls 3 and 4 and have sent a lawyer's letter."], ["BR1-007", 5, "Paid part of Call 5. The rest is promised for the middle of next month."],
              ["BR1-001", 19, "Unhappy with the SwiftRoute write-off. Wants a written explanation."]],
      meetings: [["Lawyers: Seshadri default", 4], ["Advisory committee: limits and write-offs", 15]],
      deals: {
        monsoon_crores: 25, monsoon_pre_money: 95, meridian_crores: 2,
        monsoon: {
          "Bharat Pension Trust" => { status: "Declined", crores: [10, 0], done: 2, tags: "revisit", tier: "Co-investor", documents: [DealDesk::NDA],
                                      decline: ["Unhappy with Fund I", "No new deals with us until SwiftRoute is explained."],
                                      remarks: "Holding back because of Fund I.", notes: { 43 => "Sent the teaser and the NDA.", 19 => "They passed. The SwiftRoute write-off is the reason." } },
          "Silverline Fund of Funds" => { crores: [4, 0], done: 0, late: 30, next_due: -25, quiet_days: 27, status: "Active", tags: "at-risk", documents: [["Teaser", "Offer_1_SPA.pdf", "Teaser"]],
                                          remarks: "Never answered the first email.", notes: { 27 => "Sent an introduction. No answer." } },
          "Ganga Endowment Fund" => { crores: [3, 0], done: 2, late: 15, next_due: -6, quiet_days: nil, status: "Pending", tags: "co-invest", documents: [DealDesk::NDA],
                                      remarks: "Willing, but slow with papers.", notes: { 32 => "Sent the NDA.", 11 => "NDA signed. Founders' meeting to be fixed." } },
          "Iyer Family Office" => { crores: [2, 0], done: 4, late: 8, next_due: 1, tags: "co-invest", documents: [DealDesk::NDA, DealDesk::TERM_SHEET],
                                    remarks: "Small ticket, wants the same terms as the lead.", notes: { 40 => "Interested if somebody else leads.", 14 => "Term sheet agreed in principle." } },
          "Vridhi Insurance Co Ltd" => { status: "Active", crores: [6, 1], done: 4, late: 0, next_due: -2, tier: "Lead", tags: "anchor", decline: nil, documents: [DealDesk::NDA, DealDesk::TERM_SHEET],
                                         remarks: "Leading, but its own KYC with us has run out.", notes: { 46 => "Will lead if the price holds.", 6 => "Data room opened late. They are annoyed." } }
        },
        meridian: { "Bharat Pension Trust" => { crores: [1.5, 0] }, "Iyer Family Office" => { crores: [0.5, 0] } }
      },
      credit: {
        folios: { "BC1-001" => ["Bharat Pension Trust", 25], "BC1-002" => ["Malhotra Holdings Pvt Ltd", 25], "BC1-003" => ["Vridhi Insurance Co Ltd", 20], "BC1-004" => ["Coromandel Capital LLP", 6],
                  "BC1-GP" => ["Banyan Ridge Sponsor LLP", 4] },
        classes: [["Class A", 1.75, 15, false], ["Class B", 0, 0, true]], hurdle: 0.10, catch_up: false, calls: [55, 30], benchmarks: [6.5, 6.25, 6.0, 5.75, 5.5],
        loans: {
          orion: { borrower: "Orion Textiles Ltd", name: "15% Mezzanine Loan", crores: 5, start: 40, rate: 15, sector: "Textiles", stops: 2.., value: [50, 100, 100, 100] },
          nila: { borrower: "Nila Foods Pvt Ltd", name: "15% Secured NCD", crores: 14, start: 59, rate: 15, fee: 0.14, sector: "Food processing", penal: 2.5, stops: 4.., value: [100, 80, 55, 40] },
          mira: { borrower: "Mira Hospitals Ltd", name: "13% Term Loan", crores: 6, start: 72, rate: 13, sector: "Healthcare", repaid: "equal" },
          kaveri: { borrower: "Kaveri Logistics Pvt Ltd", name: "Floating Rate Term Loan", crores: 8, start: 192, spread: 9.75, sector: "Logistics", drawn: 6 },
          tapti: { borrower: "Tapti Packaging Pvt Ltd", name: "16% Capex Loan", crores: 7, start: 230, rate: 16, sector: "Packaging", stops: 2..3, value: [100, 85, 88, 90] },
          vela: { borrower: "Vela Solar Pvt Ltd", name: "12% NCD with 5% PIK", crores: 6, start: 246, rate: 12, pik: 5, sector: "Renewable energy" }
        },
        troubles: [[7, 46, :default, :orion, "No payment for more than 90 days. The mill is shut"], [8, 30, :settle, :orion, 0.45],
                   [8, 41, :write_off, :orion, "Settled at 45%. The machines were sold and nothing else is left"], [9, 48, :recover, :orion, 0.15],
                   [8, 22, :draw, :kaveri, 2], [9, 41, :penal, :nila], [9, 70, :default, :nila, "Payments stopped after a food safety recall. Lenders are taking over the plant"],
                   [9, 68, :restructure, :tapti, "Machines arrived late. The unpaid interest is added to the loan"], [10, 15, :watch, :mira, "Two doctors' groups have left. Cash is tight"]],
        half_paid: [:mira, :kaveri], ask_write_off: :nila, bank: { limit: 8, rate: 10.5, bridge: 3, open: 4 },
        states: { orion: %w[closed default], nila: %w[active default], mira: %w[active watch], kaveri: %w[active performing], tapti: %w[active restructured], vela: %w[active performing] },
        covenants: [{ loan: :nila, name: "Interest cover", plain_words: "Earnings must be at least twice the interest", compare: "at_least", limit_value: "2", warning_value: "2.25", cure_days: "30",
                      figures: [2.4, 2.3, 2.1, 1.7, 0.9], note: "The recall stopped half of the lines" },
                    { loan: :mira, name: "Debt to EBITDA", plain_words: "Debt must stay within 4.5 times yearly earnings", compare: "at_most", limit_value: "4.5", warning_value: "4",
                      cure_days: "60", figures: [3.6, 3.7, 3.9, 4.1, 4.3, 4.7], note: "Earnings fell after the doctors left" }]
      },
      open_fund: {
        initial_price: 500, amount_redemption: 8_000_000, management_fees: { "A" => 2.25, "I" => 1.5 }, perf_fee_pct: 15, hurdle_pct: 9,
        investors: [["Rao Family Office", "I", false, 32_000_000], ["Vardhan Capital", "I", false, 50_000_000], ["Anita Desai", "A", true, 14_000_000],
                    ["Sundaram Investments LLP", "I", false, 38_000_000], ["Mehta Holdings Pvt Ltd", "A", false, 11_000_000], ["Kapoor Family Trust", "A", false, 16_000_000]],
        holdings: [["Saffron Agritech Pvt Ltd", "Agri", 40_000, 34_000_000, -0.015], ["Indus Logistics Ltd", "Logistics", 18_000, 40_000_000, -0.003],
                   ["Lotus Fintech Pvt Ltd", "Fintech", 35_000, 28_000_000, 0.02]],
        late_holding: ["Kaveri Clean Energy Pvt Ltd", "Climate", 20_000, 16_000_000, -0.01]
      },
      advisors: {
        links: [[:dev, "Vardhan Capital", :open, :self, -1, 12], [:dev, "Anita Desai", :open, :self, 0, 25], [:leela, "Rao Family Office", :open, :staff, 0, 10],
                [:rohan, "Seshadri Family Trust", :one, :self, -2, 20], [:rohan, "Nilgiri Holdings Pvt Ltd", :one, :self, -1, 55], [:dev, "Priya Raman", :one, :staff, -1, 30]],
        onboard: { dev: :open, rohan: :one, farah: :one }
      },
      issues: [["BR1-009 Seshadri", "has paid nothing since Call 2 and disputes it; AML match"], ["BR1-006 Priya Raman", "part of Call 2 and all of Call 4 unpaid; KYC expired"],
               ["KYC", "three expired, two drafts, two AML matches"], ["Call 6 (Fund I)", "waiting for approval"], ["SwiftRoute", "rescued, then written off"],
               ["Tandoor", "sold at a loss"], ["KPIs", "three quarters missing, two companies silent, two reports not reviewed"],
               ["Compliance, Fund I", "company limit of 9% broken, IC notes late, unsigned and missing"], ["Nila Foods (loan)", "largest loan, in default, worth 40%"],
               ["Orion Textiles (loan)", "settled at 45%, rest written off"], ["Tapti Packaging (loan)", "restructured"], ["Mira Hospitals (loan)", "on Watch, covenant broken"]]
    }.freeze
  end
end
