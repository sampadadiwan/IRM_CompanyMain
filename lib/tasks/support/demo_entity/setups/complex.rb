class DemoEntity
  class Setup
    # Dollar funds with rupee investors, three unit classes, a fee on invested money, side letters, a unit transfer, and fixed and floating loans.
    # Outside India: no GST, no SEBI rules, a calendar year, and companies valued in June and December.
    COMPLEX = {
      currency: "USD", names: :indian, foreign: ["INR", 65_000_000], kpi_seed: "complex",
      about: "Growth equity in Indian companies, for overseas and Indian investors",
      fund_one: { classes: [["Class A", 2, 20, false], ["Class B", 1.5, 15, false], ["Class S", 0, 0, true]], hurdle: 0.07, fee_on: :invested },
      fund_two: {
        classes: [["Class A", 1.75, 20, false], ["Class B", 1.25, 15, false], ["Class S", 0, 0, true]], hurdle: 0.07, opens: [8, 30], call: 12, costs: 0.06,
        folios: { "BR2-001" => ["Bharat Pension Trust", 70, "Class B"], "BR2-002" => ["Silverline Fund of Funds", 45, "Class A"], "BR2-003" => ["Iyer Family Office", 20, "Class A"],
                  "BR2-004" => ["Ganga Endowment Fund", 30, "Class A"], "BR2-GP" => ["Banyan Ridge Sponsor LLP", 8, "Class S"] },
        buys: [{ company: "SwiftRoute", shares: 160_000, after: 28, premium: 1.03, notes: "Bought next to Fund I; advisory committee consent obtained" }],
        meridian: { shares: 36_000, crores: 7, after: 50 }
      },
      lps: {
        "BR1-001" => { name: "Bharat Pension Trust", crores: 75, kyc: :verified, city: "New Delhi", unit: "Class B" },
        "BR1-002" => { name: "Vridhi Insurance Co Ltd", crores: 40, kyc: :verified, city: "Mumbai", unit: "Class B" },
        "BR1-003" => { name: "Ganga Endowment Fund", crores: 28, kyc: :verified, city: "Varanasi" },
        "BR1-004" => { name: "Iyer Family Office", crores: 26, kyc: :verified, city: "Chennai" },
        "BR1-005" => { name: "Malhotra Holdings Pvt Ltd", crores: 12, kyc: :aml, city: "Gurugram" },
        "BR1-006" => { name: "Priya Raman", foreign: true, kyc: :verified, city: "Bengaluru", individual: true },
        "BR1-007" => { name: "Coromandel Capital LLP", crores: 16, kyc: :verified, city: "Hyderabad" },
        "BR1-008" => { name: "Vikram Bose", crores: 4, kyc: :draft, city: "Singapore", individual: true, residency: "foreign" },
        "BR1-009" => { name: "Seshadri Family Trust", foreign: true, kyc: :expired, city: "Coimbatore" },
        "BR1-GP" => { name: "Banyan Ridge Sponsor LLP", crores: 8, kyc: :verified, city: "Mumbai", unit: "Class S", category: "GP" },
        "BR1-010" => { name: "Silverline Fund of Funds", crores: 30, kyc: :verified, city: "Mumbai", close: "Second Close" }
      },
      late_close: { folio: "BR1-010", at: [1, 20], paid_after: 25 },
      secondary: { buyer: { name: "Nilgiri Holdings Pvt Ltd", kyc: :verified, city: "Ooty" }, folio: "BR1-011", from: "BR1-007", ratio: 25, at: [6, 33] },
      top_ups: [{ folio: "BR1-003", crores: 7, at: [3, 48], reason: "New trustees raised the allocation" }],
      calls: [
        { number: 1, purpose: "Kirana and SwiftRoute", pct: 26, at: [0, 14] },
        { number: 2, purpose: "Sahaay and Urban Loom", pct: 17, at: [1, 26] },
        { number: 3, purpose: "CareFirst and SkillSprout", pct: 15, at: [3, 8], outcomes: { "BR1-005" => { pay: 0.5 } } },
        { number: 4, purpose: "Follow-ons", pct: 8, at: [6, 6], excluded: ["BR1-002"] },
        { number: 5, purpose: "Aster Labs and fees", pct: 6, at: [9, 5], secondary: true, outcomes: { "BR1-005" => { pay: 0 }, "BR1-006" => { pay: 1.03 } } },
        { number: 6, purpose: "Sahaay follow-on", pct: 5, at: [:today, -12], days_to_pay: 26, secondary: true,
          outcomes: { "BR1-005" => { pay: 0, verify: false }, "BR1-002" => { pay: 0, verify: false }, "BR1-008" => { pay: 0, notice: false, verify: false },
                      "BR1-010" => { days: -20, verify: false } } }
      ],
      purchases: [
        { profile: 1, at: [0, 36], stake: 0.1, rerate: 0.4 }, { profile: 5, at: [0, 62], stake: 0.08, rerate: -0.12, kpis: { growth: 0.015 } },
        { profile: 3, at: [1, 50], stake: 0.07, written_off: true, kpis: { growth: -0.03 } }, { profile: 4, at: [1, 68], stake: 0.1 },
        { profile: 6, at: [3, 34], stake: 0.08, rerate: 0.3 }, { profile: 7, at: [3, 58], stake: 0.08, kpis: { markdown: [3, 0.8], growth: 0.045 } },
        { profile: 2, at: [6, 30], stake: 0.08 }, { profile: 0, at: [9, 32], stake: 0.06, foreign: true }
      ],
      follow_ons: [{ company: "Sahaay", shares: 700_000, at: [6, 45], premium: 1.02, notes: "Rights issue taken up in full" }],
      bridge: { company: "Tandoor", crores: 2, notes: 200_000, at: [10, 9], converted: [10, 58], discount: 0.15 },
      exits: [
        { company: "Kirana", share: 0.35, at: [7, 26], premium: 1.02, title: "Distribution 1 — Kirana partial exit", unpaid: ["BR1-008"] },
        { company: "CareFirst", share: 1, at: [9, 36], premium: 1.12, title: "Distribution 2 — CareFirst sale" }
      ],
      last_payout: { title: "Distribution 3 — Kirana escrow", crores: 0.8, in_days: 6, approve: false },
      split: { company: "SwiftRoute", into: 2 },
      costs: { legal: 0.05, trustee: 0.02, custody: 0.03, audit: 0.1, set_up: 0.8, broken_deal: 0.25, interest: 0.09, equalisation: 0.25 },
      kpis: { budgets: { "SwiftRoute" => 1.25, "Kirana" => 0.98, "Sahaay" => 1.02 }, missing: [["SkillSprout", 8], ["Sahaay", 4]], silent: ["Urban"], waiting: ["Kirana"],
              restated: ["SwiftRoute", 7, 0.9] },
      compliance: { company_limit: 16, late: "CareFirst", unsigned: "Tandoor Bridge Note", unread: "SkillSprout", over_approval: "Kirana",
                    expects: %w[lpa_ic_amount lpa_ic_note], note_problems: %w[missing not_signed signed_late] },
      scenarios: { sell: ["Kirana", 2, 12], write_off: "Tandoor", mark_down: ["SwiftRoute", -30], follow_on: ["Sahaay", 1, 25] },
      side_letters: {
        "BR1-001" => [["mfn", "Most favoured nation: offer any better term given to an investor of the same size or smaller", "ongoing", { mfn_relevant: true }, true],
                      ["fees", "No management fee on uninvested money, and 1.4% once 100 million dollars are managed", "ongoing", {}, true]],
        "BR1-004" => [["reporting", "Monthly cash position by the tenth", "calendar_event", { quarterly: true }, true],
                      ["notice", "Tell the investor before any sale above a tenth of the fund", "one_time", { due_in: 20 }, true]],
        "BR1-010" => [["fees", "Class A fee reduced to 1.6% if the next fund is joined", "ongoing", {}, false]]
      },
      tasks: [["Clear the AML name match for Malhotra Holdings", -9, "Compliance", false], ["Agree the exchange rate for the rupee receipts of Call 6", 3, "Finance", false],
              ["Send Vikram Bose the notice for Call 6", -4, "IR", false], ["Review Silverline's fee clause with counsel", 8, "Legal", false],
              ["Book the CareFirst sale costs", :last_quarter, "Finance", true]],
      notes: [["BR1-001", 9, "Asked for the fee calculation on invested money. Sent the working the same day."],
              ["BR1-005", 15, "Says half of Call 3 is stuck with their bank. No date given."], ["BR1-010", 2, "Paid Call 6 early and asked for a receipt."]],
      meetings: [["Advisory committee: SwiftRoute in both funds", 9]],
      deals: {
        monsoon_crores: 55, monsoon_pre_money: 210, meridian_crores: 5,
        monsoon: {
          "Bharat Pension Trust" => { status: "Pending", crores: [12, 0], done: 3, late: 6, next_due: -4, tags: "co-invest", tier: "Co-investor", documents: [DealDesk::NDA],
                                      remarks: "Wants somebody else to lead.", notes: { 41 => "First call with the private markets team.", 8 => "Founders' meeting went well. Term sheet to follow." } },
          "Silverline Fund of Funds" => { status: "Active", crores: [20, 4], done: 6, late: 0, next_due: 2, tier: "Lead", tags: "anchor",
                                          documents: [DealDesk::NDA, DealDesk::TERM_SHEET, DealDesk::QUESTIONS],
                                          remarks: "Leading. Has asked for a board seat and a veto on new debt.",
                                          notes: { 47 => "They want to lead this one.", 10 => "Diligence closed with two open tax points.", 1 => "Committee approved. Marking up the agreement." } },
          "Ganga Endowment Fund" => { status: "Declined", crores: [4, 0], done: 2, late: 0, quiet_days: nil, documents: [DealDesk::NDA], tags: "revisit",
                                      decline: ["Too early", "Will look again once the second warehouse is open."],
                                      remarks: "Likes the team, wants to see another year.", notes: { 39 => "Sent the teaser and the NDA.", 13 => "They passed for now: too early for the endowment." } },
          "Vridhi Insurance Co Ltd" => { status: "Active", crores: [9, 0], done: 1, late: 20, next_due: -15, quiet_days: 22, decline: nil, tags: "at-risk",
                                         documents: [["Teaser", "Offer_1_SPA.pdf", "Teaser"]], remarks: "Went quiet after the teaser.",
                                         notes: { 36 => "Sent the teaser.", 22 => "Chased the NDA. No reply yet." } }
        },
        meridian: { "Bharat Pension Trust" => { crores: [3, 0] }, "Iyer Family Office" => { crores: [2, 0] } }
      },
      credit: {
        folios: { "BC1-001" => ["Silverline Fund of Funds", 45, "Class A"], "BC1-002" => ["Bharat Pension Trust", 35, "Class A"], "BC1-003" => ["Coromandel Capital LLP", 12, "Class A"],
                  "BC1-GP" => ["Banyan Ridge Sponsor LLP", 8, "Class S"] },
        classes: [["Class A", 1.4, 12, false], ["Class S", 0, 0, true]], hurdle: 0.07, calls: [48, 30], benchmarks: [5.3, 5.1, 4.8, 4.6, 4.3],
        loans: {
          nila: { borrower: "Nila Foods Pvt Ltd", name: "Floating Rate Senior Loan", crores: 16, start: 34, spread: 6.5, fee: 0.2, sector: "Food processing" },
          orion: { borrower: "Orion Textiles Ltd", name: "13% Term Loan", crores: 6, start: 48, rate: 13, sector: "Textiles", repaid: "equal" },
          mandovi: { borrower: "Mandovi Hotels Pvt Ltd", name: "14% Term Loan", crores: 7, start: 58, rate: 14, sector: "Hospitality", penal: 3, stops: 4.., value: [100, 85, 70, 55] },
          kaveri: { borrower: "Kaveri Logistics Pvt Ltd", name: "11.5% Secured Loan", crores: 10, start: 70, rate: 11.5, sector: "Logistics" },
          tapti: { borrower: "Tapti Packaging Pvt Ltd", name: "Floating Rate Capex Loan", crores: 9, start: 195, spread: 7.25, sector: "Packaging", drawn: 5 },
          vela: { borrower: "Vela Solar Pvt Ltd", name: "12% Project Loan", crores: 6, start: 229, rate: 12, sector: "Renewable energy", stops: 2..3, value: [100, 92, 94, 95] },
          mira: { borrower: "Mira Hospitals Ltd", name: "10% NCD with 4% PIK", crores: 5, start: 240, rate: 10, pik: 4, sector: "Healthcare" },
          straits: { borrower: "Straits Marine Pte Ltd", name: "13.5% Rupee Loan", foreign: true, start: 280, rate: 13.5, sector: "Shipping" }
        },
        troubles: [[8, 16, :draw, :tapti, 4], [9, 38, :penal, :mandovi], [9, 66, :restructure, :vela, "Grid connection was seven months late. The unpaid interest is added to the loan"],
                   [9, 68, :default, :mandovi, "Occupancy collapsed and payments stopped. Notice served on the guarantors"], [10, 20, :watch, :kaveri, "Lost its largest customer. Monthly accounts asked for"]],
        half_paid: [:orion], ask_write_off: :mandovi, bank: { limit: 12, rate: 7.5, bridge: 4, open: 5 },
        states: { nila: %w[active performing], orion: %w[active performing], mandovi: %w[active default], kaveri: %w[active watch], tapti: %w[active performing],
                  vela: %w[active restructured], mira: %w[active performing], straits: %w[active performing] },
        covenants: [{ loan: :kaveri, name: "Interest cover", plain_words: "Earnings must be at least one and three quarter times the interest", compare: "at_least", limit_value: "1.75",
                      warning_value: "2", cure_days: "60", figures: [2.6, 2.4, 2.3, 2.1, 1.9, 1.6, 1.5], note: "The largest customer left in June" },
                    { loan: :nila, name: "Debt to EBITDA", plain_words: "Debt must stay within 3.5 times yearly earnings", compare: "at_most", limit_value: "3.5", warning_value: "3.2",
                      figures: [2.9, 2.8, 2.9, 2.7, 2.6, 2.6, 2.5, 2.4] },
                    { loan: :mira, name: "Audited accounts", kind: "document", plain_words: "Send the audited accounts every year", frequency: "yearly" }]
      },
      open_fund: {
        amount_redemption: 220_000, management_fees: { "A" => 1.75, "I" => 1.1 }, perf_fee_pct: 12.5, hurdle_pct: 5,
        investors: [["Mehta Holdings Pvt Ltd", "A", false, 900_000], ["Anita Desai", "A", true, 350_000], ["Rao Family Office", "I", false, 2_200_000],
                    ["Kapoor Family Trust", "I", false, 1_800_000], ["Sundaram Investments LLP", "A", false, 400_000], ["Vardhan Capital", "I", false, 1_250_000]],
        holdings: [["Saffron Agritech Pvt Ltd", "Agri", 120_000, 1_500_000, -0.006], ["Indus Logistics Ltd", "Logistics", 90_000, 1_700_000, 0.014],
                   ["Lotus Fintech Pvt Ltd", "Fintech", 160_000, 1_300_000, 0.01]],
        late_holding: ["Kaveri Clean Energy Pvt Ltd", "Climate", 45_000, 900_000, 0.005]
      },
      advisors: {
        links: [[:farah, "Mehta Holdings Pvt Ltd", :open, :self, -1, 25], [:farah, "Vardhan Capital", :open, :self, -1, 50], [:farah, "Anita Desai", :open, :self, 0, 18],
                [:rohan, "Kapoor Family Trust", :open, :staff, -1, 35], [:leela, "Priya Raman", :one, :self, -2, 45], [:leela, "Nilgiri Holdings Pvt Ltd", :one, :self, -1, 10],
                [:leela, "Seshadri Family Trust", :one, :self, 0, 22], [:rohan, "Coromandel Capital LLP", :one, :staff, 0, 30]],
        onboard: { farah: :open, leela: :one, rohan: :one }
      },
      issues: [["BR1-005 Malhotra Holdings", "paid half of Call 3 and nothing since; AML name match"], ["BR1-006 Priya Raman, BR1-009 Seshadri", "commit and pay in rupees"],
               ["BR1-008 Vikram Bose", "KYC a draft; Distribution 1 not paid; not told about Call 6"], ["Call 6 (Fund I)", "part collected, not yet due"],
               ["Urban Loom", "written off"], ["SwiftRoute", "below cost, held by both funds, 1:2 split"], ["CareFirst", "fully sold"],
               ["Mandovi Hotels (loan)", "in default, part write-off waiting"], ["Vela Solar (loan)", "restructured"], ["Kaveri Logistics (loan)", "on Watch, interest cover broken"]]
    }.freeze
  end
end
