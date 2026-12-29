class DemoEntity
  class Setup
    # Rupees, one unit class, tidy records: nearly everybody pays on time, no company has failed, and the fund agreement is kept.
    # Many questions therefore have "none" as their right answer here.
    SIMPLE = {
      names: :indian, kpi_seed: "simple", ledger_issues: false, bridge: nil, split: nil, follow_ons: [],
      about: "Growth equity in Indian consumer and services companies",
      fund_one: { classes: [["Class A", 2, 20, false]] },
      fund_two: {
        classes: [["Class A", 2, 20, false]], opens: [8, 18], call: 14, costs: 0.04,
        folios: { "BR2-001" => ["Vridhi Insurance Co Ltd", 45], "BR2-002" => ["Bharat Pension Trust", 40], "BR2-003" => ["Ganga Endowment Fund", 25],
                  "BR2-GP" => ["Banyan Ridge Sponsor LLP", 6, "Class A"] },
        more_calls: [{ number: 2, purpose: "Second platform company", pct: 6, at: [10, 9] }],
        buys: [{ company: "Tandoor", shares: 200_000, after: 32, premium: 1.0, notes: "Both funds invest in this round; advisory committee consent obtained" }],
        meridian: { shares: 50_000, crores: 5, after: 40 }
      },
      lps: {
        "BR1-001" => { name: "Bharat Pension Trust", crores: 42, kyc: :verified, city: "New Delhi" },
        "BR1-002" => { name: "Vridhi Insurance Co Ltd", crores: 55, kyc: :verified, city: "Mumbai" },
        "BR1-003" => { name: "Ganga Endowment Fund", crores: 30, kyc: :expired, city: "Varanasi" },
        "BR1-004" => { name: "Iyer Family Office", crores: 12, kyc: :verified, city: "Chennai" },
        "BR1-005" => { name: "Malhotra Holdings Pvt Ltd", crores: 18, kyc: :verified, city: "Gurugram" },
        "BR1-006" => { name: "Priya Raman", crores: 3, kyc: :verified, city: "Bengaluru", individual: true },
        "BR1-007" => { name: "Coromandel Capital LLP", crores: 8, kyc: :verified, city: "Hyderabad" },
        "BR1-008" => { name: "Vikram Bose", crores: 6, kyc: :verified, city: "Singapore", individual: true, residency: "foreign" },
        "BR1-009" => { name: "Seshadri Family Trust", crores: 14, kyc: :verified, city: "Coimbatore" },
        "BR1-GP" => { name: "Banyan Ridge Sponsor LLP", crores: 6, kyc: :verified, city: "Mumbai", unit: "Class A", category: "GP" },
        "BR1-010" => { name: "Silverline Fund of Funds", crores: 26, kyc: :verified, city: "Mumbai", close: "Second Close" }
      },
      late_close: { folio: "BR1-010", at: [1, 9], paid_after: 15 },
      secondary: { buyer: { name: "Nilgiri Holdings Pvt Ltd", kyc: :verified, city: "Ooty" }, folio: "BR1-011", from: "BR1-005", ratio: 40, at: [8, 24] },
      top_ups: [{ folio: "BR1-004", crores: 3, at: [2, 41], reason: "The family asked for a larger share after the first deals" }],
      calls: [
        { number: 1, purpose: "First two companies", pct: 25, at: [0, 12] },
        { number: 2, purpose: "Clinics and logistics deals", pct: 20, at: [1, 14] },
        { number: 3, purpose: "Aster Labs and Urban Loom", pct: 13, at: [3, 6] },
        # Two weeks late, and paid in full
        { number: 4, purpose: "SkillSprout and reserves", pct: 9, at: [5, 5], outcomes: { "BR1-007" => { days: 14 } } },
        { number: 5, purpose: "Fees and expenses", pct: 3, at: [9, 11], secondary: true },
        { number: 6, purpose: "Follow-on reserve", pct: 4, at: [:today, -40], days_to_pay: 15, secondary: true, outcomes: { "BR1-006" => { pay: 0 } } }
      ],
      purchases: [
        { profile: 2, at: [0, 45], stake: 0.09, rerate: 0.35, kpis: { growth: 0.05, tail: nil, markdown: nil, cogs: [0.31, 0.29], var: [0.33, 0.31] } },
        { profile: 4, at: [0, 70], stake: 0.06 }, { profile: 6, at: [1, 38], stake: 0.09, rerate: 0.1 }, { profile: 5, at: [1, 60], stake: 0.06, rerate: 0.15 },
        { profile: 1, at: [2, 30], stake: 0.05, kpis: { growth: 0.02, multiple: 1.3 } }, { profile: 0, at: [3, 40], stake: 0.08 },
        { profile: 3, at: [3, 66], stake: 0.06, kpis: { growth: 0.03, valuation: nil, var: [0.38, 0.33] } },
        { profile: 7, at: [5, 40], stake: 0.05, kpis: { markdown: nil, growth: 0.04 } }
      ],
      exits: [
        { company: "Sahaay", share: 1, at: [7, 33], premium: 1.08, title: "Distribution 1 — Sahaay sale" },
        { company: "SwiftRoute", share: 0.5, at: [9, 28], premium: 1.03, title: "Distribution 2 — SwiftRoute partial exit" }
      ],
      last_payout: { title: "Distribution 3 — Interest and escrow", crores: 1.4, in_days: -12, approve: true },
      costs: { legal: 0.02, trustee: 0.01, custody: 0.015, audit: 0.06, set_up: 0.4, broken_deal: nil, interest: 0.1, equalisation: 0.15 },
      kpis: { budgets: { "Kirana" => 1.12, "Tandoor" => 0.93, "CareFirst" => 0.99 }, missing: [], silent: [], waiting: [], restated: nil },
      compliance: { company_limit: 15, late: nil, unsigned: nil, unread: nil, over_approval: nil, expects: [], note_problems: [] },
      scenarios: { sell: ["Tandoor", 2.5, 9], write_off: "SkillSprout", mark_down: ["Kirana", -15], follow_on: ["CareFirst", 3, 20] },
      side_letters: {
        "BR1-002" => [["fees", "Management fee of 1.8% while the commitment is above 50 crore", "ongoing", {}, true],
                      ["reporting", "Quarterly portfolio report within 60 days of quarter end", "calendar_event", { quarterly: true }, true]]
      },
      tasks: [["Remind Priya Raman about Call 6", -2, "IR", false], ["Collect the renewed KYC papers from Ganga Endowment", 5, "Compliance", false],
              ["Send the September reports to investors", :last_quarter, "IR", true]],
      notes: [["BR1-002", 11, "Quarterly call. Happy with the Sahaay sale and asked about the next fund's timing."],
              ["BR1-003", 4, "Told them their KYC has run out. They will send the new trust deed this week."]],
      meetings: [["Investor meeting: Fund I half-year review", 12], ["Tandoor board meeting", 26]],
      deals: {
        monsoon_crores: 30, monsoon_pre_money: 120, meridian_crores: 3,
        monsoon: {
          "Bharat Pension Trust" => { crores: [8, 0], done: 2, next_due: 3, tier: "Co-investor", tags: "co-invest", documents: [DealDesk::NDA], advisors: ["Peepal Advisory", "Deodar Legal"],
                                      remarks: "Interested, but will not lead. Waiting to meet the founders.",
                                      notes: { 30 => "Intro call. They want a co-investor role only.", 7 => "NDA signed. Asked for a founders' meeting." } },
          "Silverline Fund of Funds" => nil,
          "Ganga Endowment Fund" => { status: "Active", crores: [5, 0], done: 3, late: 0, next_due: 9, quiet_days: nil, tags: "co-invest", documents: [DealDesk::NDA],
                                      remarks: "Moving steadily. Small ticket, no special terms.",
                                      notes: { 33 => "First call after the food logistics summit.", 6 => "Met the founders. Asked for the draft term sheet." } },
          "Iyer Family Office" => { status: "Declined", crores: [3, 0], done: 1, tags: "revisit", documents: [["Teaser", "Offer_1_SPA.pdf", "Teaser"]],
                                    decline: ["Sector not a fit", "They have enough logistics already. Show them healthcare deals instead."],
                                    remarks: "Not a sector they want more of.", notes: { 44 => "Sent the teaser.", 28 => "They passed: enough logistics in the family's book." } },
          "Vridhi Insurance Co Ltd" => { status: "Active", crores: [14, 0], done: 5, next_due: 5, tier: "Lead", tags: "anchor", decline: nil,
                                         documents: [DealDesk::NDA, DealDesk::TERM_SHEET, DealDesk::QUESTIONS],
                                         remarks: "Leading the round. Wants quarterly reports and a board observer.",
                                         notes: { 50 => "Kick-off call. They want to lead.", 4 => "Diligence is closed. The note goes to their committee next week." } }
        },
        meridian: { "Bharat Pension Trust" => { crores: [1.8, 0] }, "Iyer Family Office" => { crores: [1.2, 0] } }
      },
      credit: {
        folios: { "BC1-001" => ["Vridhi Insurance Co Ltd", 30], "BC1-002" => ["Bharat Pension Trust", 20], "BC1-003" => ["Iyer Family Office", 6],
                  "BC1-GP" => ["Banyan Ridge Sponsor LLP", 4, "Class A"] },
        classes: [["Class A", 1.25, 12, false]], calls: [45, 30], hurdle: 0.09, payouts: [6, 8, 10],
        loans: {
          nila: { borrower: "Nila Foods Pvt Ltd", name: "13% Secured NCD", crores: 9, start: 38, rate: 13, fee: 0.09, sector: "Food processing" },
          kaveri: { borrower: "Kaveri Logistics Pvt Ltd", name: "12.5% Term Loan", crores: 7, start: 52, rate: 12.5, sector: "Logistics", repaid: "equal" },
          mira: { borrower: "Mira Hospitals Ltd", name: "11% NCD with 2% PIK", crores: 6, start: 78, rate: 11, pik: 2, sector: "Healthcare" },
          tapti: { borrower: "Tapti Packaging Pvt Ltd", name: "14% Capex Loan", crores: 8, start: 206, rate: 14, sector: "Packaging", drawn: 5 }
        },
        troubles: [[8, 26, :draw, :tapti, 3]], half_paid: [], ask_write_off: nil, bank: { limit: 6, rate: 9, bridge: 2, open: nil },
        states: { nila: %w[active performing], kaveri: %w[active performing], mira: %w[active performing], tapti: %w[active performing] },
        covenants: [{ loan: :nila, name: "Interest cover", plain_words: "Earnings must be at least twice the interest", compare: "at_least", limit_value: "2", warning_value: "2.25",
                      figures: [3.4, 3.5, 3.3, 3.6, 3.8, 3.7, 3.9, 4.0] },
                    { loan: :tapti, name: "Debt to EBITDA", plain_words: "Debt must stay within 4 times yearly earnings", compare: "at_most", limit_value: "4", warning_value: "3.6",
                      cure_days: "45", figures: [2.6, 2.5, 2.7, 2.4, 2.3, 2.2, 2.1, 2.0] }]
      },
      open_fund: {
        initial_price: 100, amount_redemption: 6_000_000, management_fees: { "A" => 1.5, "I" => 1.0 }, hurdle_pct: 8,
        investors: [["Sundaram Investments LLP", "I", false, 45_000_000], ["Kapoor Family Trust", "A", false, 18_000_000], ["Vardhan Capital", "I", false, 35_000_000],
                    ["Mehta Holdings Pvt Ltd", "A", false, 22_000_000], ["Anita Desai", "A", true, 12_000_000], ["Rao Family Office", "I", false, 28_000_000]],
        holdings: [["Saffron Agritech Pvt Ltd", "Agri", 30_000, 36_000_000, 0.009], ["Indus Logistics Ltd", "Logistics", 25_000, 30_000_000, 0.011],
                   ["Lotus Fintech Pvt Ltd", "Fintech", 20_000, 24_000_000, 0.004]],
        late_holding: ["Kaveri Clean Energy Pvt Ltd", "Climate", 15_000, 18_000_000, 0.007]
      },
      advisors: {
        links: [[:rohan, "Kapoor Family Trust", :open, :self, -1, 15], [:rohan, "Rao Family Office", :open, :self, 0, 20], [:leela, "Nilgiri Holdings Pvt Ltd", :one, :self, -1, 40],
                [:farah, "Seshadri Family Trust", :one, :staff, -2, 30], [:dev, "Vikram Bose", :one, :staff, 0, 15]],
        onboard: { rohan: :open, leela: :one }
      },
      issues: [["BR1-006 Priya Raman", "has not paid Call 6"], ["BR1-003 Ganga Endowment", "KYC expired"], ["BR1-007 Coromandel", "paid Call 4 two weeks late"],
               ["Everything else", "is in order on purpose: no write-off, no broken rule, no missing KPI, no loan in trouble"]]
    }.freeze
  end
end
