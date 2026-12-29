# CapHive for US SPVs: market analysis, offering and gaps

**As of:** 2026-12-29 · **Source:** "SPV notes" (internal), US market research, code review of `main`
**Status:** Draft for discussion. Regulatory points need US securities and tax counsel before they become product rules or sales claims.

## How to read this document

| You are | Read | Time on it |
|---|---|---|
| New to SPVs | Section 0, then 2, then 5 | Start here |
| Deciding strategy | 1, 3, 10, 14 | The decisions |
| Product or engineering | 6, 6.10, 7, 8, 10.1, 11, 16 | What to build |
| Sales | 1, 3, 13 | What we can and cannot claim |

## 0. SPVs from zero

*General background, to make the rest readable. It is not legal or tax advice and the figures were not separately researched.*

### 0.1 The problem an SPV solves

Priya runs a small venture fund. She gets the chance to invest $2M in a private company, Northstar Robotics. Her fund can only take part of it, and 18 people want to join on this one deal.

| Without an SPV | With an SPV |
|---|---|
| Northstar gets 18 new shareholders to manage | Northstar gets **one**: the SPV |
| Each investor needs a minimum cheque big enough for the company | Small cheques are pooled |
| Priya cannot easily charge for finding the deal | Her fee and profit share are written into the SPV |
| 18 signatures for every company decision | The SPV's manager signs once |

**SPV = Special Purpose Vehicle:** a company created to hold one investment and nothing else. When that investment is sold, the money is paid out and the SPV is closed.

### 0.2 SPV compared with a fund

| | Fund | SPV |
|---|---|---|
| Invests in | Many companies, not known in advance | One company, known before you commit |
| Investor chooses | The manager | The deal |
| Money collected | In instalments over years | Usually all at once |
| Life | About 10 years | Until that one exit |
| Cost sensitivity | Spread over a large pool | A fixed cost hurts a small raise |
| How many | A manager has a few | A manager can have dozens |

The last two rows drive the product: **setting up an SPV has to be quick and cheap, and repeatable.**

### 0.3 Who is involved

```mermaid
flowchart TD
  I[Investors<br/>members] -->|money| S[Northstar SPV I<br/>a Delaware LLC]
  S -->|buys shares| C[Northstar Robotics]
  M[Manager / GP<br/>Priya's firm] -->|runs it| S
  L[Lawyer] -.documents.-> S
  B[Bank] -.holds cash.-> S
  A[Administrator<br/>or software] -.books and reports.-> S
  T[Tax preparer] -.K-1s.-> I
  R[SEC and states] -.filings.-> S
```

| Person | Does | Cares about |
|---|---|---|
| Manager (GP) | Finds the deal, raises money, runs the SPV | Speed, cost, not breaking rules |
| Investor (member) | Puts in money | Clear terms, updates, K-1 on time |
| Portfolio company | Takes the money | One clean shareholder |
| Lawyer | Drafts documents, advises on exemptions | Correct disclosures |
| Administrator | Keeps books, sends notices | Accuracy at volume |
| Tax preparer | Files the SPV's return | Complete data |

### 0.4 Where the money goes

Northstar SPV I, from raise to exit (illustrative):

| Moment | Flow | Amount |
|---|---|---|
| Closing | 18 investors → SPV bank account | $2,000,000 |
| | SPV → fees and expenses | $60,000 |
| | SPV → Northstar (buys shares) | $1,940,000 |
| Years later | Buyer → SPV (shares sold) | $5,000,000 |
| Payout step 1 | SPV → investors: their money back | $2,000,000 |
| Payout step 2 | Profit of $3,000,000, 80% to investors | $2,400,000 |
| | 20% to the manager (**carry**) | $600,000 |

The order in which exit money is paid out is called the **waterfall**. *Deal-by-deal* means it is worked out on this one investment alone.

### 0.5 Why there are rules at all

An SPV sells investments to people, so US securities law applies. A public offering needs heavy registration; SPVs avoid it by using **exemptions**. Each exemption has conditions, and the software exists partly to prove the conditions were met.

| Law | Question it asks | Usual SPV answer | What it forces |
|---|---|---|---|
| Securities Act | May you sell this without registering? | Yes, under **Regulation D** | File **Form D**; state notices; limit who you sell to |
| Investment Company Act | Is this SPV a mutual-fund-like company? | No, under **3(c)(1)** or **3(c)(7)** | Cap the number of investors, or accept only very wealthy ones |
| Investment Advisers Act | Is the manager a regulated adviser? | Registered or exempt | Adviser filings and conduct rules |
| Tax code | Who pays tax? | The SPV is **pass-through**: members pay | A **K-1** for every member, every year |
| Sanctions law | Are you dealing with banned people? | Must not | Screen every investor against OFAC lists |

The two Regulation D routes:

| | Rule 506(b) | Rule 506(c) |
|---|---|---|
| Advertise the deal publicly? | No | Yes |
| Who can invest | Accredited investors (plus a few sophisticated others) | Accredited only |
| Proof of accreditation | Investor's own statement is normally enough | Issuer must take steps to check |

**Accredited investor**, for a person: broadly income over $200,000 a year ($300,000 with a spouse), or net worth over $1M excluding the home, or certain professional licences.

### 0.6 The life of an SPV in eight sentences

1. The manager finds a deal and asks investors who is interested.
2. Interested investors say how much; the manager decides who gets what.
3. A new LLC is formed, gets a tax number and a bank account.
4. Investors prove who they are and that they are allowed to invest.
5. They sign and send money, and the SPV buys the shares.
6. Within 15 days the manager tells the SEC and the states.
7. For years the manager sends updates and, each spring, K-1s.
8. The company is sold, the money is split, and the SPV is closed.

### 0.7 What goes wrong in real life

| Mistake | Consequence |
|---|---|
| Too many investors for the exemption | The SPV may have to register as an investment company |
| Form D or state notice late | Regulator penalties; harder future raises |
| Sold to someone not eligible | Investor may be able to demand money back |
| Wire sent to a fraudster's account | Money usually lost |
| K-1s late | Investors must extend their own tax returns |
| Unclear split between fund and SPV | Regulator findings and angry investors |

### 0.8 Where CapHive fits

CapHive is the **record and workflow**: who invested, what they signed, what they paid, what is due, what each gets back. It is not the law firm, the bank or the tax preparer.

## 1. The answer

**In plain words:** CapHive already runs investment funds. A US SPV is a smaller, simpler-looking cousin, but it needs things we never built: US eligibility rules, US filings, US tax delivery and a quick way to create one vehicle per deal.

| Question | Answer | What that means |
|---|---|---|
| Can we sell a US SPV product today? | **No.** The back office is largely there; the US and SPV-specific front is not. | A US client could not take one SPV from IO to K-1 without spreadsheets and outside tools |
| What already works | IO page and EOIs, commitment documents, e-signature (incl. DocuSign), capital calls, bank matching, NACHA payout files, ledger, valuations, investor portal | We are not starting from zero: the record-keeping and money-tracking parts exist |
| Biggest gaps | IO → SPV conversion · carry waterfall · US investor checks · Form D and Blue Sky tracking · K-1 delivery · one-step SPV setup | Mostly the parts that are specific to the US, or to creating one vehicle per deal |
| Who to sell to | GPs who **already run funds** and add co-invest SPVs, and fund admins. **Not** the first-time syndicate lead shopping on price | Sell where our existing strength (running funds) is what the buyer already needs |
| Why they would pick us | One system for flagship fund **and** SPVs, with evidence of who was offered what, who paid which expense, and why | Done-for-you services run SPVs one at a time and do not see the GP's fund |
| Fix before any US demo | EOI lock not enforced · companies screened as individuals in AML · investor tax IDs not encrypted · re-allocation wipes manual changes (gaps G1–G4) | Each is something a careful buyer could find in a demo or security review |

## 2. Key concepts

**In plain words:** the words used in the rest of the document, grouped by topic. "India / CapHive wording" is what the same idea is called in the product today.

### 2.1 The vehicle and the people

| Term | Meaning | Northstar example | India / CapHive wording |
|---|---|---|---|
| **SPV** | Legal entity formed to make one investment | Northstar SPV I | Scheme / fund |
| **LLC** | Limited liability company: members are not personally liable for its debts | The legal form used | None |
| **Series LLC** | One master LLC with legally separated compartments, one per deal | "Master LLC, Series 4" | None |
| **Delaware** | The US state most SPVs are formed in | Where it is registered | None |
| **Manager / GP** | Runs the vehicle | Priya's firm | GP / investment manager |
| **Member / LP** | Investor | The 18 | LP / investor |
| **Registered agent** | Official address in the state that receives legal papers | A paid service | Registered office (nearest) |
| **EIN** | The entity's federal tax number | Needed to open the bank account | PAN |

### 2.2 Raising the money

| Term | Meaning | India / CapHive wording |
|---|---|---|
| **Syndication** | Inviting investors to share a deal | IO |
| **EOI** | Non-binding "I would like to invest X" | Expression of interest |
| **Allocation** | How much each interested investor is finally given | Allocation |
| **Oversubscribed** | More demand than room | Oversubscribed |
| **Commitment / subscription** | Binding promise to invest | Commitment |
| **Capital call** | Request to pay | Capital call / drawdown |
| **Capital contribution** | Money actually paid | Remittance |
| **Closing** | The moment investors are admitted | Close |
| **First sale** | When the first investor is irrevocably committed; starts filing clocks | None |

### 2.3 Documents

| Term | Meaning |
|---|---|
| **Operating agreement** | The LLC's rulebook: economics, rights, decisions |
| **PPM** (private placement memorandum) | Disclosure: what you are buying and what can go wrong |
| **Subscription agreement** | The investor's contract to buy in |
| **Side letter** | Extra terms agreed with one investor |
| **Member register** | The official list of who owns what |

### 2.4 Regulation

| Term | Meaning |
|---|---|
| **SEC** | US securities regulator |
| **EDGAR** | The SEC's electronic filing system. "EDGAR Next" is its current login model |
| **CIK** | An issuer's ID number in EDGAR |
| **Regulation D** | The main private-offering exemption; 506(b) and 506(c) are its two routes |
| **Form D** | Short notice filed with the SEC after selling under Regulation D. It is not an approval |
| **Blue Sky notice** | The state copy of that notice, plus a fee. "Blue Sky" is the nickname for state securities laws |
| **NASAA EFD** | The shared website most states use to receive these notices |
| **Accredited investor** | Meets SEC income, wealth or professional tests |
| **Qualified purchaser (QP)** | Higher bar, mainly $5M+ in investments for a person |
| **3(c)(1) / 3(c)(7)** | Investment-company exemptions: limited headcount, or QPs only |
| **ERISA** | Law protecting retirement-plan money. If such money reaches 25% of the SPV, heavy extra duties can apply |
| **KYC / AML** | Knowing your customer; preventing money laundering |
| **OFAC** | US Treasury office that publishes the sanctions lists |

### 2.5 Money and tax

| Term | Meaning | India wording |
|---|---|---|
| **Carried interest (carry)** | Manager's share of profit after investors get their money back | Carry |
| **Management fee** | Charge for running the vehicle | Management fee |
| **Waterfall** | Order in which exit money is paid | Waterfall |
| **Hurdle** | Minimum return before carry starts | Hurdle |
| **Pass-through** | The vehicle pays no tax itself; members do | Pass-through (nearest) |
| **Schedule K-1** | Each member's yearly share of income, for their tax return | Form 64C (nearest) |
| **W-9** | US investor gives their tax number | None |
| **W-8BEN / W-8BEN-E** | Foreign person / entity declares they are not US | None |
| **TIN** | SSN (person) or EIN (entity) | PAN |
| **ACH / wire** | US bank transfer types | NEFT / RTGS |
| **NACHA file** | Bulk payment file for ACH | Bank payout file |
| **QSBS** | Tax break on certain small-company shares | None |

### 2.6 Words about our product

| Term | Meaning |
|---|---|
| **IO** (InvestmentOpportunity) | CapHive's record of one raise: the page investors see and send EOIs on. **The SPV is created from this** |
| **Deals** (module) | A separate fundraise pipeline for tracking prospects. It is **not** the source of an SPV and is out of the first version |
| **Folio** | An investor's account number in a fund |
| **Merge template** | A Word file with blanks CapHive fills in |
| **Compliance pack** | A set of rules and duties loaded for a fund |
| **Table stakes** | Without it, a buyer will not consider us |
| **Differentiator** | A reason to choose us over others |

## 3. US market analysis

**In plain words:** more SPVs are being created each year. Several companies already sell them as a done-for-you service. We sell software, so we must choose which buyers that suits and who does the parts we do not.

### 3.1 Demand
- New SPV deals per year were up **31% over three years and 116% over five**, on Carta data, with a recent dip ([PitchBook](https://pitchbook.com/news/articles/emerging-managers-spvs-fundraising-tough-market)).
- Emerging managers use SPVs to show deal flow to future fund LPs, and this is expected to grow (same source).
- Secondaries and pre-IPO SPVs carry a reputation problem: inflated fees, fraud, and companies voiding unapproved vehicles ([PitchBook Q2 2026 secondary watch](https://pitchbook.com/news/reports/q2-2026-us-vc-secondary-market-watch)). **Transparency is a selling point.**

### 3.2 Who buys

| Segment | What they need | Price sensitivity | Fit for us | Why |
|---|---|---|---|---|
| Syndicate lead / angel, 1–5 SPVs a year | Everything done for them, cheaply | High | **Poor.** They want a service, not software | They have no operations team, so software alone leaves the work with them |
| Emerging manager with a small fund + SPVs | Fund and SPVs in one place | Medium | **Good** | They feel the pain of two systems and are still choosing tools |
| Established GP with co-invest vehicles | Allocation evidence, side letters, LP reporting | Low | **Best** | Examiners and institutional LPs ask them exactly the questions in stage 6.7 |
| Fund administrator running SPVs for GPs | Bulk setup, many tenants, API, exports | Medium | **Good** (channel) | One sale brings many SPVs, but needs bulk setup and an API |
| Secondary / pre-IPO SPV sponsor | Transfers, look-through, fee disclosure | Medium | Later | Needs transfer controls and look-through that we would build later |

### 3.3 Competitors

| Provider | Published price | What is bundled | Note |
|---|---|---|---|
| AngelList | About $10,000 per SPV ($8,000 setup + $2,000 state filings), capped at 10% of raise | Formation and administration | 5% platform carry on LPs it sources |
| Sydecar | About 2% of raise, roughly $4,500–14,500 | Formation, banking, KYC/AML, Form D, Blue Sky, K-1 | Delaware and USD only |
| Carta | Not published | Formation, registered agent | Tax and audit support cost extra |
| Allocations | About $9,950 | Full service | No platform carry |
| Sally | From $3,589 + $240 a year | Lower-cost option | |

Sources: [venture360](https://www.venture360.co/spv-platform-comparison), [thegpledger](https://thegpledger.com/compare/spv-platforms), [valueaddvc](https://valueaddvc.com/blog/spv-platform-pricing-2026-sydecar-vs-carta-vs-angellist-fees), [Sydecar](https://sydecar.io/learn/what-spvs-cost). Several are vendors or secondary sites and figures conflict. Confirm on each pricing page before quoting.

**Reading this table:** a $10,000 fixed cost is 0.5% of a $2M raise but 5% of a $200,000 raise. That is why price pushes small syndicates to percentage-based providers, and why we should not compete on price for them.

### 3.4 The key strategic point

These providers sell a **bundled service**: entity, bank account, filings and tax returns. CapHive sells **software**. A US buyer will compare us with them, so choose one:

| Option | What it means | Trade-off | Example for Northstar |
|---|---|---|---|
| A. Software only | GP brings counsel, bank, tax preparer | Loses every buyer who wants one bill | Priya hires her own lawyer, bank and tax preparer and uses us to keep track |
| **B. Software + named partners (recommended)** | We orchestrate; partners form, bank, file and prepare tax | Needs partner agreements; we never hold money or give advice | Priya clicks 'form entity' in CapHive; a partner files it and the result comes back to the SPV page |
| C. Full service | We become the administrator | Licensing, liability, US operations team | Our staff form the LLC, open the account and prepare the K-1s |

### 3.5 What an SPV platform should offer

| Capability | Level | Who does it under option B | CapHive today | Why a buyer needs it |
|---|---|---|---|---|
| Entity formation, EIN, registered agent | Table stakes | Partner | ❌ | No entity, no SPV |
| Bank account per SPV | Table stakes | Partner bank | ⚠️ reads a feed, cannot open one | Each SPV's money must be kept separate |
| Standard document set | Table stakes | Us, counsel-approved templates | ⚠️ engine only | Nobody wants to pay counsel to redraft for every deal |
| Digital subscription and e-sign | Table stakes | Us | ✅ | 18 investors must sign quickly from anywhere |
| KYC, AML, accreditation | Table stakes | Us + vendors | ⚠️ | Required to rely on the exemption and to screen for sanctions |
| Wire tracking and matching | Table stakes | Us | ✅ | Know who has paid before buying the shares |
| Form D and Blue Sky | Table stakes | Us to track and verify; Form D submission later (section 8) | ❌ | Legal deadlines that start at first sale |
| Carry and distributions | Table stakes | Us | ⚠️ no waterfall | The manager's pay and the investors' returns |
| K-1 delivery | Table stakes | Partner prepares; we deliver | ❌ | Investors cannot file their taxes without it |
| Investor portal and updates | Table stakes | Us | ✅ | Investors expect to see their position |
| Fund + SPV allocation evidence | **Differentiator** | Us | ❌ | Answers regulator and LP questions on fairness |
| Side letter obligations across vehicles | **Differentiator** | Us | ⚠️ per commitment | Stops promised rights being forgotten |
| Full ledger per SPV | **Differentiator** | Us | ✅ | Auditors and buyers can trace every dollar |
| AI assistant and document checks | **Differentiator** | Us | ✅ | Less manual review |
| Fee and carry transparency for LPs | **Differentiator** | Us | ⚠️ | Counters the reputation problem in section 3.1 |
| SPV creation API (for admins) | **Differentiator** | Us | ⚠️ | Admins create vehicles in bulk |

## 4. Corrections and additions to the original notes

**In plain words:** the original notes are a good outline. This table lists where they need to be sharper, corrected or extended, so nobody builds from the shorter version.

| Original note | Change | Why it matters |
|---|---|---|
| "Conversion of IO to a fund" listed under *What we don't do* | Make it the **first thing we build**. It is the join between syndication and everything after it | Without it every later stage starts with retyping |
| Form D due 15 days after first sale | Correct. A weekend or holiday moves it to the next business day. Also needs a yearly amendment while the offering stays open | A tracker that ignores weekends and amendments shows wrong dates |
| Blue Sky by investor state | Correct in general. Fees, deadlines and even the need to file differ by state, so hold them as data, not code | Rules change; data can be corrected without a release |
| "Investor count limits" | Be specific: 3(c)(1) is **100** beneficial owners, or **250** for a qualifying venture fund of up to **$12M**. 3(c)(7) is QPs only | A generic 'limit' cannot warn at the right number |
| "Accredited investor declaration and verification" | Split by exemption. 506(b): investor self-certifies. 506(c) (general solicitation): issuer takes reasonable steps to verify | Asking every investor for proof under 506(b) loses investors for no reason |
| "Don't automate expense allocation yet" | Agreed. But **record** it from day one: amount, basis, approver, per vehicle | Records made later from memory do not persuade an examiner |
| "Entity creation" | CapHive creates a *record*, not a legal entity. Legal formation needs a partner | Sales must not promise that we form companies |
| Not in the notes | Tax forms (W-9/W-8), bank account and wire fraud controls, privacy (Reg S-P), look-through, wind-down | Each can block a launch or cause a loss |

## 5. The journey, end to end

**In plain words:** the twelve things that happen to an SPV, in order. Steps 9 and 10 repeat every year until the company is sold. Section 0.6 is the short version.

```mermaid
flowchart LR
  A[1 Set up deal] --> B[2 Syndicate<br/>invite, EOI]
  B --> C[3 Allocate]
  C --> D[4 Form SPV]
  D --> E[5 Onboard<br/>KYC, accreditation, tax form]
  E --> F[6 Sign and fund]
  F --> G[7 Close and invest]
  G --> H[8 File<br/>Form D, Blue Sky]
  H --> I[9 Administer<br/>ledger, value, report]
  I --> J[10 Annual<br/>K-1, renewals]
  J --> I
  I --> K[11 Exit, distribute]
  K --> L[12 Wind down]
```

| Step | GP does | Investor does | System must do | Gap |
|---|---|---|---|---|
| 1 | Creates the IO, picks SPV type and terms | | Template sets fees, carry, exemption | No SPV type or template |
| 2 | Invites investors | Reads the IO, sends EOI | Track who was offered and why | Lock and deadline not enforced; no waitlist |
| 3 | Sets allocations | Sees allocation | Enforce cap and headcount | Pro-rata only |
| 4 | Clicks "Create SPV" | | Fund + commitments + investor accounts from EOIs | **Missing** |
| 5 | Reviews exceptions | Fills one form | Reuse KYC; add accreditation, W-9/W-8, state | Mostly missing |
| 6 | Countersigns | Signs, wires | Match wire, flag shortfall | Exists |
| 7 | Confirms close | Gets confirmation | Set first sale date; start filing clocks | **Missing** |
| 8 | Files or approves partner filing | | Deadline per state, store proof | **Missing** |
| 9 | Posts marks and expenses | Views portal | Statements, portfolio updates | Exists |
| 10 | Approves tax package | Downloads K-1 | Deliver, track, correct | **Missing** |
| 11 | Enters proceeds | Confirms bank details | Waterfall, pay, final statement | No waterfall |
| 12 | Runs checklist | | Block closure until all done | **Missing** |

### Worked example

"Northstar Robotics SPV I", a Delaware LLC under Rule 506(b) and 3(c)(1). All names and numbers are illustrative.

| Event | What happens | Platform action |
|---|---|---|
| Deal | $2,000,000 raise; 20% carry; $60,000 fees and expenses taken from commitments | Terms saved on the SPV |
| Allocation | EOIs total $2.6M, 18 investors in CA, NY, TX and one in Singapore | Scale to $2.0M; headcount 18 of 100 |
| First sale | Mon, Mar 1, 2027: first subscription accepted | Form D due **Tue, Mar 16, 2027**; one task per US state |
| Foreign investor | Singapore member | Collect W-8BEN; no state notice; review withholding |
| Investment | $1,940,000 wired to the company | Ledger entry; holding created |
| K-1 | Tax year 2027 | Due Wed, Mar 15, 2028, or extended |
| Exit | $5,000,000 proceeds | Waterfall below |

| Waterfall step | Members | Manager (carry) | Left |
|---|---|---|---|
| 1. Return contributions | $2,000,000 | 0 | $3,000,000 |
| 2. Split profit 80 / 20 | $2,400,000 | $600,000 | 0 |
| **Total** | **$4,400,000** | **$600,000** | |

A member who contributed $100,000 (5%) receives $220,000. No screen in CapHive can produce this table from the SPV's terms today.

## 6. Stage by stage: offer, existing, gap

**In plain words:** for each stage we ask three things. What should a good platform do? What does CapHive do today? What is missing? Section 6.10 then lists every gap in one place with its consequence.

✅ works · ⚠️ partial · ❌ missing. The running example is Northstar SPV I from section 5.

| # | Stage | Verdict | The one thing to fix |
|---|---|---|---|
| 6.1 | Formation | ❌ | CapHive has no idea what an SPV is |
| 6.2 | Syndication | ⚠️ | IO closing rules are not enforced |
| 6.3 | IO → SPV | ❌ | Nothing carries allocations into an SPV |
| 6.4 | Investor onboarding | ⚠️ | No US eligibility or tax forms |
| 6.5 | Closing | ✅ mostly | No first sale date, no member register |
| 6.6 | Securities filings | ❌ | No filing tracker |
| 6.7 | Cross-vehicle | ⚠️ | No record of why a split was made |
| 6.8 | Administration and monitoring | ⚠️ | No carry waterfall |
| 6.9 | Annual, exit, wind-down | ⚠️ | No K-1 delivery, no closure |

### 6.1 Formation

**What happens.** The GP decides Northstar gets its own Delaware LLC, under Rule 506(b) and 3(c)(1), with 20% carry. A partner files it and gets an EIN and a bank account. CapHive must then hold a record that *knows* those facts, because every later rule depends on them.

**What we should offer**
- "New SPV" from a saved template: fees, carry, exemption, document set, checklist.
- SPV facts as real fields: structure (LLC, series), state, EIN, exemption, max headcount, target company, parent manager.
- A formation checklist showing what is done, waiting on the partner, or blocked.
- A list of all SPVs with raise, headcount, next deadline.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Create a vehicle | ✅ | A fund is created by form or import |
| Vehicle type | ❌ | The only type field is India's AIF Category I / II / III |
| Parent link | ⚠️ | Master / feeder funds only. A feeder is not an SPV |
| Setup after creating | ⚠️ | Unit classes, formulas, ledger and templates are configured one by one |
| Reusing setup | ⚠️ | "Copy formulas" between funds (support staff only); ledger chart can be copied |
| Checklist engine | ⚠️ | Compliance packs work, but only SEBI and IFSCA rules are loaded |

**Why it matters.** Without a type, the system cannot know that Northstar needs Form D, has a 100-member cap or uses deal-by-deal carry. And if setup takes a day of configuration, a $2M SPV does not pay for itself.

**Build**
- SPV fields on the fund, plus a "vehicle type".
- SPV template: one record that creates the unit class, fee terms, document templates and checklist together.
- A US rule pack and an SPV formation journey (same pattern as the capital call journey).

**Done when:** a GP creates a second SPV from the first one's template in under 10 minutes, with no formula editing.

### 6.2 Syndication

**What happens.** The GP publishes the Northstar deal to chosen investors with a deck and video. Investors send an **expression of interest (EOI)**: "I want $130,000". Demand reaches $2.6M against a $2M raise, so it is scaled down.

**What we should offer**
- Private invitation, with a record of who was invited, viewed and declined.
- IO page: summary, media, data room, terms including fees and carry.
- EOI with minimum ticket, deadline and lock.
- Allocation rules: priority (side-letter rights first), pro-rata for the rest, waitlist, headcount cap.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| IO page and invites | ✅ | Access granted per investor, notification emails, data room, share link |
| Media | ⚠️ | Logo, rich text, image or video widgets |
| EOI | ✅ | Amount must be between the minimum ticket and the raise size. Changing the amount removes approval |
| Approval | ✅ | Approved EOIs are totalled on the deal |
| Allocation | ⚠️ | Each approved EOI is scaled by the same percentage; each can then be overridden |
| Lock EOIs, last date | ❌ | Shown on screen, **not enforced** |
| Waitlist, priority, headcount cap | ❌ | None |

**Northstar through today's allocation**

| Step | Figure |
|---|---|
| Approved EOIs | $2,600,000 |
| Raise | $2,000,000 |
| Demand | 130% |
| A $130,000 EOI is allocated | 130,000 ÷ 1.30 = **$100,000** |

Two problems to design around:
- An investor with a side-letter right to $130,000 is cut like everyone else.
- Re-running allocation resets every figure first, so **manual overrides are lost**.

**Build:** enforce lock and date on the server; priority tiers; keep manual overrides on re-run; waitlist; offer log (invited, viewed, responded, and who was **not** invited and why).

**Done when:** a late EOI is refused, and the allocation reruns without losing overrides.

### 6.3 IO → SPV (the missing join)

**What happens.** Allocations are final. The 18 confirmed investors must now become the members of Northstar SPV I, each with a commitment and an investor account number.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Approve an EOI | ⚠️ | Creates an investor record only when a relationship manager entered the EOI. No fund, no commitment |
| Investor account numbers | ✅ | A fund can auto-number them (`F-0001`, `F-0002` …) |
| Unit class | ⚠️ | Checked against the fund's list; no default |
| Onboard one investor | ✅ | A wizard creates investor, login, KYC and commitment together, all or nothing |

So today someone retypes 18 investors into a new fund. The good news: the wizard and numbering are the parts a conversion needs.

**Build: a "Create SPV from this IO" action**

```mermaid
flowchart LR
  A[Final allocations] --> B[Preview<br/>18 rows, problems flagged]
  B -->|GP confirms| C[Create SPV<br/>from template]
  C --> D[Per investor:<br/>commitment + account no. + default unit class]
  D --> E[Onboarding tasks<br/>for what is missing]
  B -->|fix| A
```

| Rule | Behaviour |
|---|---|
| Preview first | Nothing is created until the GP confirms |
| Commitment date | Defaults to today, editable later (from your notes) |
| Existing investor and KYC | Reused, never duplicated |
| Headcount over the limit | Blocked, with the names that put it over |
| Running it twice | Creates nothing new |
| A mistake | Can be undone while no money has been received |

**Done when:** 18 EOIs become 18 commitments with no retyping.

### 6.4 Investor onboarding

**What happens.** Each investor proves who they are, that they are allowed to invest, and gives tax details. One of them already invested in an earlier SPV and should not start again. One is in Singapore.

**What we should offer**
- One form, pre-filled from what we already know.
- Accreditation (and QP where needed), with evidence and an expiry date.
- W-9 (US) or W-8BEN / W-8BEN-E (non-US).
- Country and US state as fields, because Blue Sky depends on them.
- Screening suited to people **and** companies, repeated periodically.
- ERISA flag (retirement-plan money).

**Today**

| Piece | Status | How it works now |
|---|---|---|
| KYC reuse | ⚠️ | One KYC serves many commitments within one GP firm |
| Custom fields and forms | ✅ | Any US field can be added, but no rule acts on it |
| AML screening | ⚠️ | IDFy: sanctions, politically exposed persons, adverse media. **Companies are screened as individuals** |
| Accreditation, QP | ❌ | None |
| W-9 / W-8 | ❌ | Only as an uploaded file |
| Tax ID | ⚠️ | The India `PAN` field relabelled; not encrypted, no format check |
| State of residence | ❌ | Free-text address only |

**Why custom fields are not enough.** A checkbox "I am accredited" can be stored, but nothing stops an unticked investor from committing, nothing expires, and no examiner report can rely on it.

**Build**

| Item | Rule |
|---|---|
| US investor questionnaire | Answers set an eligibility status on the investor |
| Eligibility gate | No countersignature until eligible |
| Tax form record | Type, signed date, expiry, encrypted TIN |
| Structured address | Country and state; drives section 6.6 |
| Screening | Entity type passed through; beneficial owners of companies screened |

**Done when:** an ineligible investor cannot be countersigned, and a repeat investor only confirms what changed.

### 6.5 Closing

**What happens.** Investors sign the subscription agreement and LLC agreement, then wire money. The GP countersigns. The day the first investor is irrevocably committed is the **first sale**.

**What we should offer:** generated document pack, ordered e-signing, funding instructions, wire matching, countersignature, member register, closing binder, first sale date.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Documents | ✅ | Your Word template is merged per commitment, with per-investor overrides |
| US SPV templates | ❌ | None supplied |
| E-signature | ✅ | Chosen per firm: Digio, Zoho Sign or DocuSign |
| Capital calls | ✅ | Calls, notices, approval steps, tracking |
| Wire matching | ✅ | Upload a statement or use a Plaid feed; deposits are scored against what is due. Auto-apply is off unless switched on |
| Member register | ⚠️ | Units and transfers per commitment; no register as a document |
| Verify investor bank account | ❌ | Plaid reads transactions of the fund's account only |
| First sale date | ❌ | Not recorded |

**Build:** US document set (counsel-approved); first sale date set automatically from the first countersignature, editable with a reason; member register; verified wire instructions; one-click closing binder.

**Done when:** closing Northstar gives one binder and starts the filing clocks by itself.

### 6.6 Securities filings (Form D, Blue Sky)

**What happens.** First sale is Mon, Mar 1, 2027. Form D is due Tue, Mar 16. Investors are in CA, NY and TX, so each state may need a notice and a fee.

**What we should offer**

| Filing task | Created when | Closed when |
|---|---|---|
| Form D | First sale date is set | Accession number and filed copy attached |
| State notice, one per state | First sale **in that state** | Receipt and fee attached |
| New state | A later investor from a new state | Same |
| Yearly amendment | 12 months on, if still open | Filed, or offering marked closed |
| Singapore investor | No US state task | |

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Calendar, tasks, reminders | ✅ | Owners, due dates, recurrence |
| Rule engine | ⚠️ | Creates duties on a schedule, per new investor, or per new document |
| First sale trigger, per state | ❌ | Neither trigger exists |
| Filing record and proof | ❌ | None |

**Build:** two new triggers ("first sale" and "first sale in a state"); state rules as editable data (deadline, fee, whether needed); a filing record with status and evidence; one screen across all SPVs.

**Done when:** no filing date is ever typed by hand. CapHive can later verify and submit Form D (sections 8.3 and 8.4).

### 6.7 Cross-vehicle: the GP's fund and SPV together

**What happens.** Northstar Robotics raises $25M. The GP's main fund takes $23M and the SPV $2M. Legal fees are $80,000. One fund LP has a side letter giving a right to co-invest.

**Questions the record must answer**

| Question | Answer we should be able to show |
|---|---|
| Why that split? | Policy, figures, approver, date |
| Who got the $80,000? | Example: pro-rata, 23/25 = $73,600 and 2/25 = $6,400 |
| Was the side-letter LP offered? | Right → invitation → response |
| Same price in both vehicles? | Side by side, with any difference explained |
| Was consent needed? | LPAC or IC approval linked to the deal |

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Side letter obligations | ✅ | Clauses extracted, reviewed, assigned, with tasks. "Co-investment" and MFN are existing types |
| Link right → offer | ❌ | The obligation is recorded but nothing checks it when an IO opens |
| Approvals | ⚠️ | Generic approval with responses; no LPAC membership or quorum |
| Allocation across vehicles | ❌ | Each purchase belongs to one fund |
| Expense split across vehicles | ❌ | Formulas split among investors inside one fund only |
| Valuation consistency | ⚠️ | Prices are shared within a firm; no variance report |

**Build (record, don't automate):** a deal record grouping the vehicles; a split with basis and approver for investment and each expense; open co-investment rights flagged when an IO is published; a price variance report.

**Done when:** each question above is one report.

### 6.8 Administration and portfolio monitoring

**What happens.** For years the SPV holds one asset. The GP posts marks and expenses; investors expect statements and updates.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Ledger | ✅ | Built from transactions, with journals, trial balance, period lock, US GAAP starter chart |
| Valuations and returns | ✅ | Valuation history, IRR, MOIC and other ratios |
| Statements | ✅ | Capital account statement from a template |
| KPIs and investor updates | ✅ | Company KPI collection, investor portal, mobile |
| Management fee | ⚠️ | Written as a formula per fund; no "2% upfront for 5 years" preset |
| Carry | ❌ | A rate is stored on the unit class; no hurdle, tiers or waterfall |

**Build**

| Item | Detail |
|---|---|
| Fee presets | One-time, multi-year upfront, annual, waived per investor |
| Expense reserve | What was set aside, spent, left |
| Waterfall | Deal-by-deal: contributions → fees → optional hurdle → carry split |
| Explain | Per investor, show each step and number |

**Done when:** the section 5 waterfall comes out to the cent from the SPV's terms.

### 6.9 Annual compliance, exit and wind-down

**What happens.** Each spring investors want their K-1. Years later Northstar is acquired; the SPV pays out and closes.

**Today**

| Piece | Status | How it works now |
|---|---|---|
| Distributions | ✅ | Return of capital and income, deductions, approval |
| Payout files | ✅ | US ACH (NACHA) file, uploaded to the bank by the GP |
| Unit transfers, secondaries | ✅ | Transfer of all or part of a commitment |
| Audit support | ⚠️ | Period lock, trial balance export |
| K-1 delivery | ❌ | Files could sit in documents; no matching or tracking |
| Renewals (state tax, registered agent) | ❌ | Manual tasks only |
| Wind-down and closed state | ❌ | A fund cannot be marked closed |

**Build**

| Item | Behaviour |
|---|---|
| K-1 delivery | Bulk upload → match to investor → preview → publish → download log → corrected version |
| Tax export | Contributions, distributions, TIN, form type, QSBS dates, for the preparer |
| Renewals | Yearly tasks created with the SPV |
| Wind-down checklist | Final distribution paid · reserve settled · final statements · final K-1 · certificate of cancellation · bank account closed |
| Closed state | Read-only; investors keep their documents |

**Done when:** an SPV cannot be closed with open items, and every member can still download their documents afterwards.

### 6.10 Every gap in plain words

Each gap has an ID for planning. **Severity:** 🔴 cannot sell without it · 🟠 sale possible, real risk or manual work · 🟡 competitive edge. **Phase** matches section 10.

#### Defects in what already exists

| ID | What is wrong | What can happen | Fix | Severity | Phase |
|---|---|---|---|---|---|
| G1 | "Lock EOIs" and the last date are only labels | Priya locks the deal; a late EOI still arrives and changes the allocation | Refuse it on the server | 🔴 | 0 |
| G2 | AML screening treats companies as people | An investing company is checked wrongly; a sanctioned owner can be missed | Pass the real type; screen owners | 🔴 | 0 |
| G3 | Tax IDs are stored unencrypted | A database leak exposes SSNs | Encrypt and mask | 🔴 | 0 |
| G4 | Re-running allocation wipes manual changes | Priya's hand adjustments silently disappear | Keep overrides | 🟠 | 0 |
| G5 | Generated documents print day-first dates | A US investor reads "29 December 2026" | Format by market | 🟠 | 0 |

#### Missing: creating the SPV

| ID | What is missing | What can happen | Build | Severity | Phase |
|---|---|---|---|---|---|
| G6 | No SPV type or SPV facts | System cannot know the cap, exemption or filings for this vehicle | SPV fields | 🔴 | 1 |
| G7 | No SPV template | Every SPV is configured by hand; small raises are uneconomic | Template | 🔴 | 1 |
| G8 | An IO cannot become an SPV | 18 investors retyped; typing errors in ownership | Conversion with preview | 🔴 | 1 |
| G9 | No US document templates | Client starts from a blank page | Counsel-approved pack | 🔴 | 1 |
| G10 | No entity formation or EIN | Client arranges it elsewhere and may buy their whole SPV there | Vendor integration | 🟠 | 3 |

#### Missing: checking investors

| ID | What is missing | What can happen | Build | Severity | Phase |
|---|---|---|---|---|---|
| G11 | No accreditation or QP check | An ineligible person is admitted and may demand money back | Questionnaire and gate | 🔴 | 1 |
| G12 | No W-9 / W-8 capture | Wrong tax withholding; K-1s delayed | Tax form record | 🔴 | 1 |
| G13 | No country and state field | Nobody knows which states need notices | Structured address | 🔴 | 1 |
| G14 | No headcount or ERISA limit | The 101st investor breaks the exemption unnoticed | Limits with warnings | 🔴 | 1 |

#### Missing: closing and filing

| ID | What is missing | What can happen | Build | Severity | Phase |
|---|---|---|---|---|---|
| G15 | No first sale date | No filing clock starts | Set from first countersignature | 🔴 | 1 |
| G16 | No Form D or Blue Sky tracking | Deadlines missed | Filing tracker | 🔴 | 1 |
| G17 | No filing verification | "Filed" is taken on trust; wrong amounts stay public | Compare with EDGAR | 🟡 | 1 |
| G18 | No Form D submission | Client retypes data into EDGAR | Submission API | 🟡 | 3 |
| G19 | No verified bank details | Wire fraud | Approval and warnings | 🔴 | 1 |
| G20 | No member register | No official ownership list for auditors or buyers | Dated register report | 🟠 | 1 |

#### Missing: running and ending the SPV

| ID | What is missing | What can happen | Build | Severity | Phase |
|---|---|---|---|---|---|
| G21 | No carry waterfall | Exit split done in a spreadsheet; errors move real money | Waterfall with working | 🔴 | 2 |
| G22 | No upfront or multi-year fee presets | Formulas written per SPV | Presets and reserve | 🟠 | 2 |
| G23 | No K-1 delivery | K-1s emailed by hand; no proof; wrong recipient risk | Bulk match and publish | 🔴 | 2 |
| G24 | No yearly renewals | State tax missed; penalties | Auto tasks | 🟠 | 2 |
| G25 | No wind-down or closed state | Dead SPVs stay open and keep costing money | Checklist and closure | 🟠 | 2 |

#### Missing: fund and SPV together, and scale

| ID | What is missing | What can happen | Build | Severity | Phase |
|---|---|---|---|---|---|
| G26 | No allocation or expense record across vehicles | "Why this split?" cannot be answered | Record with basis and approver | 🟡 | 3 |
| G27 | No offer log or link to side-letter rights | A promised co-invest right is forgotten | Flag when an IO opens | 🟡 | 3 |
| G28 | No LPAC consent or price variance report | Conflicts go undocumented | Consent record, report | 🟡 | 3 |
| G29 | US wording is not available | Screens say "Folio" and "PAN" to US users | Market terms (section 9) | 🟠 | 1 |
| G30 | No one-call SPV creation API | Administrators cannot set up in bulk | API | 🟡 | 3 |

### Governance questions the product should answer

From the original notes (the SEC findings they cite were not re-verified). Stage 6.7 covers the records; these two come from other stages.

| Examiner question | Record needed | Stage |
|---|---|---|
| Who was offered co-invest, on what basis? | Offer log, including who was **not** offered | 6.2 |
| Is anyone on preferential terms? | Terms per investor, side letters | 6.7 |

## 7. Documents

**In plain words:** an SPV produces a stack of paper. Some of it we generate, some a government or lawyer makes and we only keep. This section says which is which, and why the generated ones are not yet right for the US.

### 7.1 How to read the status

| Mark | Meaning |
|---|---|
| ✅ Generated | CapHive can produce it today from its own data |
| ⚠️ Partial | Something works, but the **reason** column says what stops a US SPV using it |
| ❌ Missing | CapHive cannot produce or deliver it |
| 📄 Store only | Made outside CapHive (partner, IRS, counsel). We only hold the file, which is fine |

### 7.2 Why most warnings happen

Five causes explain nearly every warning below.

| Code | Cause | Effect |
|---|---|---|
| **A** | **No US SPV template is supplied.** The merge engine fills a Word template that the client must write and upload | The engine works, but a new client starts with a blank page |
| **B** | **The data is not held.** No field for accreditation, state, exemption, carry terms, first sale | A template has nothing to merge |
| **C** | **No calculation.** There is no carry waterfall | Amounts that depend on carry cannot be produced |
| **D** | **No control around it.** The document can be made but not verified, approved or tracked as required | Risk, not a missing file |
| **E** | **Dates print day-first.** Generators hardcode `%d %B %Y`, for example `capital_commitment_doc_generator.rb:29` | A US investor reads "29 December 2026" on **every** generated document |

**E applies to all generated documents**, including those marked ✅. It should be fixed with the US wording work (section 9).

### 7.3 Document by document

| Document | Stage | Today | Why | What is needed |
|---|---|---|---|---|
| Certificate of formation | Formation | 📄 | The state issues it | Store it on the SPV; tick the checklist |
| LLC operating agreement | Formation | ⚠️ A, B | A fund-level merge exists, but there is no US template and no fields for structure, state or exemption | Counsel template; SPV fields |
| EIN letter (CP 575) | Formation | 📄 | The IRS issues it | Store it; capture the EIN as a field |
| Management agreement | Formation | ⚠️ A | Same merge engine, no template | Counsel template |
| Deal memo / teaser | Syndication | ⚠️ D | The IO page shows logo, text and widgets, but there is no one-page document with fees and carry, and no record of who read which version | Generated summary with version and view log |
| Private placement memorandum | Syndication | ⚠️ A, D | Can be uploaded and shared. No template; no record that each investor received this version before signing | Template; delivery evidence per investor |
| Subscription agreement | Onboarding | ⚠️ A, B | Merged per commitment, but no US template, and accreditation answers are not held | Template; questionnaire fields |
| Investor questionnaire | Onboarding | ❌ B | No accredited, QP, ERISA or bad-actor questions | US form type that sets eligibility |
| W-9 / W-8BEN / W-8BEN-E | Onboarding | ❌ B | Only as an upload. Nothing captures type, signature date or expiry | Form capture, e-sign, expiry reminder |
| Side letter | Onboarding | 📄 | Counsel drafts it. Its **obligations** are extracted and tracked (✅) | Nothing for the document itself |
| Wire instructions | Closing | ⚠️ D | Bank details can be printed on a notice, but there is no verified, approved source and no warning if they change | Verified fund bank record; second approval; fraud notice on the document |
| Capital call notice | Closing | ✅ E | Generated per investor | US template and date format |
| Countersigned subscription | Closing | ✅ D | E-signature works. Nothing records this as the **first sale**, which starts the filing clock | Set first sale date from it |
| Closing confirmation | Closing | ⚠️ A | No such template or trigger; a GP would build and send it by hand | Template sent automatically at close |
| Member register | Closing | ⚠️ B | Units and transfers are held per commitment, but there is no register listing member, address, class and percentage as of a date | Register report, dated and exportable |
| Purchase agreement, transfer consent | Investment | 📄 | Counsel and the company produce them | Store and link to the holding |
| Capital account statement | Ongoing | ✅ E | Generated per commitment from a template | US template and date format |
| Portfolio update | Ongoing | ✅ E | Generated from company data | Same |
| Schedule K-1, K-3, state K-1 | Annual | ❌ | The tax preparer makes it (📄 in that sense), but there is **no way to deliver it**: no bulk match, publish, download log or correction | K-1 delivery (stage 6.9) |
| Distribution notice | Exit | ⚠️ C | A notice can be generated per payment, but the carry and net amounts must be worked out outside and typed in | Waterfall |
| Waterfall statement | Exit | ❌ C | Nothing calculates the steps | Waterfall with per-investor working |
| Final statement | Wind-down | ⚠️ B | A statement can be run to any date, but nothing marks it final because a fund cannot be closed | Closed state; final-statement run |
| Final K-1 | Wind-down | ❌ | Same delivery gap as annual K-1 | K-1 delivery |
| Certificate of cancellation | Wind-down | 📄 | The state issues it. No checklist asks for it | Wind-down checklist |

### 7.4 What to fix first

```mermaid
flowchart LR
  E[E: US date format<br/>small] --> A[A: US template pack<br/>needs counsel]
  A --> B[B: SPV and investor fields]
  B --> D[D: verification and evidence]
  D --> C[C: waterfall]
```

| Order | Fix | Unblocks |
|---|---|---|
| 1 | US date format in generators | Every generated document |
| 2 | Counsel-approved US template pack | Operating agreement, subscription, PPM, management agreement, closing confirmation |
| 3 | SPV and investor fields | The merge values in those templates, tax forms, member register |
| 4 | Verification and evidence | Wire instructions, PPM delivery, first sale |
| 5 | Waterfall | Distribution notice, waterfall statement |

## 8. Filings and deadlines

**In plain words:** a *filing* is a form sent to a government body by a deadline. Missing one costs money or, at worst, the exemption the SPV relies on. Three kinds matter: **securities** (SEC and states, at the start), **tax** (IRS and states, every year) and **entity** (Delaware, every year).

We **track and evidence** all of these. What CapHive can submit and verify itself is in 8.1–8.6; a partner or counsel files the rest. The last column shows how far to trust each row.

| Filing | With | When | Applies | Checked | What it is |
|---|---|---|---|---|---|
| Certificate of formation | Delaware (or other state) | Before first sale | Every SPV | General knowledge | The form that brings the LLC into existence |
| Form SS-4 (EIN) | IRS | Before bank account | Every SPV | General knowledge | Application for the SPV's tax number |
| **Form D** (via EDGAR Next) | SEC | 15 days after first sale | Reg D offerings | [Source](https://mayo.law/articles/form-d-filing/) | Tells the SEC who sold what under which exemption |
| Form D amendment | SEC | Yearly while offering open; on material change | Same | [Source](https://issuance.com/resources/issuer-guide/form-d-state-notices) | Updates the notice |
| **Blue Sky notices** (mostly via NASAA EFD) | Each investor state | Often 15 days after first sale there | Varies by state | [Source](https://www.securitieslawyer101.com/2026/08/16/rule-506-blue-sky-filings-form-d-florida-rules/) | Tells each investor's state about the sale, with a fee |
| Delaware LLC annual tax | Delaware | June 1 | Delaware LLCs | Amount conflicts across sources; confirm | Flat yearly charge to stay registered |
| Foreign qualification | Operating state | On doing business there | Sometimes | Counsel | Registration to do business outside the home state |
| Form 1065 + K-1, K-2/K-3 | IRS | Mar 15; Sep 15 with Form 7004 | Multi-member SPV | [Source](https://cloudacc.com/guides/us/business-tax/spv-and-co-invest-vehicle-tax-returns/) | The SPV's tax return and each member's share; K-2/K-3 cover foreign items |
| Forms 8804 / 8805 | IRS | Mar 15 | Foreign members with US business income | [Source](https://www.allocations.com/insights/spv-annual-compliance-calendar) | Tax withheld for foreign members on US business income |
| Forms 1042 / 1042-S | IRS | Sources conflict | Foreign members with US passive income | Confirm with preparer | Tax withheld for foreign members on dividends, interest and similar |
| State partnership, composite, withholding returns | States | Varies | By state | Tax preparer | State versions of the tax return |
| Form ADV (annual amendment) | SEC / state | Within 90 days of year end | Adviser, not the SPV | [Source](https://govclab.com/2025/12/30/compliance-essentials/) | The manager's public registration record |
| Form PF | SEC | Varies | Larger registered advisers | General knowledge | Confidential fund statistics for regulators |
| Schedule 13D / 13G | SEC | On crossing 5% of a public company | Rare; after IPO | General knowledge | Discloses a large holding in a listed company |
| HSR premerger notice | FTC | Before closing | Large acquisitions | Counsel | Antitrust notice before large deals |
| CFIUS declaration / notice | Treasury | Before closing | Foreign investors, sensitive companies | Counsel | National security review of foreign investment |
| Outbound investment notification | Treasury | Around closing | Certain China-linked technology | Counsel | Notice of certain US money going abroad |
| BE-13 | BEA | After the transaction | Foreign buyer of 10%+ of a US business | Counsel | Economic survey of foreign investment into the US |
| Certificate of cancellation; final returns | State / IRS | At wind-down | Every SPV | General knowledge | Formally ends the SPV |

```mermaid
gantt
  title Northstar SPV I, first 15 months (illustrative)
  dateFormat YYYY-MM-DD
  axisFormat %b %Y
  section Securities
  Form D and state notices   :crit, 2027-03-01, 15d
  Form D amendment if open   :milestone, 2028-03-01, 0d
  section State
  Delaware annual tax        :milestone, 2027-06-01, 0d
  section Tax
  1065 and K-1 preparation   :2028-01-01, 74d
  1065 and K-1 due           :milestone, 2028-03-15, 0d
```

### What is **not** required, or not yet

| Item | Status | Meaning for product |
|---|---|---|
| Beneficial ownership (BOI) report under the Corporate Transparency Act | US-formed entities **exempt** since Aug 2026 ([MoFo](https://www.mofo.com/resources/insights/260820-fincen-ends-beneficial-ownership-reporting)). Foreign entities registered in the US still report; litigation is pending | Do not build it. Banks still ask for beneficial owners |
| Investment adviser AML rule | Delayed to **Jan 1, 2028**, may be revised ([Proskauer](https://www.proskauer.com/blog/fincen-finalizes-twoyear-delay-of-the-investment-adviser-aml-rule-reaffirms-intent-to-further-review-and-tailor-the-rule-and-to-coordinate-with-other-rulemakings)) | Design screening so it can satisfy it. OFAC applies now |
| 500-investor venture SPV (INVEST Act) | Passed the House Dec 2025, not law when checked | Keep limits configurable |

**Already in force:** amended Regulation S-P (incident response, 30-day customer breach notice, vendor oversight) applies to smaller covered firms since June 3, 2026 ([DWT](https://www.dwt.com/blogs/privacy--security-law-blog/2026/05/reg-sp-smaller-entities-june-2026-deadline)). Registered advisers will ask us for evidence as their service provider.

**506(c) shortcut:** staff guidance from March 2025 accepts a minimum investment of $200,000 (individuals) or $1,000,000 (entities), with written representations, no financing of the minimum, and no contrary knowledge ([Ropes & Gray](https://www.ropesgray.com/en/insights/alerts/2025/03/sec-issues-no-action-letter-clarifying-rule-506c-accredited-investor-verification)).

**Tax data worth capturing now:** Qualified Small Business Stock. For stock issued after July 4, 2025 the exclusion phases in at 3, 4 and 5 years (50/75/100%) ([Baker Tilly](https://www.bakertilly.com/insights/changes-to-section-1202-qualified-small-business)). Store the issue date and QSBS flag on the holding.

### 8.1 Can CapHive file and verify?

**Verify: yes, start here. File: Form D yes, some others through partners, tax returns no.**

| Level | Meaning | Who carries the risk |
|---|---|---|
| 1 Track | Deadline, task, uploaded proof | GP |
| 2 Verify | CapHive checks with the government source that it was filed and is correct | GP |
| 3 Prepare | CapHive builds the filing from its own data | GP reviews |
| 4 Submit | CapHive sends it after the GP approves | Shared; needs contract terms |

### 8.2 What each government system allows

| Filing / check | Mechanism | Submit? | Verify? | Recommendation |
|---|---|---|---|---|
| **Form D** | EDGAR Submission API | ✅ with the issuer's tokens | ✅ | **Build all four levels** |
| State Blue Sky notice | NASAA EFD website. **No public API found** | ❌ today | ⚠️ upload receipt | Prepare the package; person submits. Ask NASAA about integration |
| LLC formation, registered agent | No Delaware API found; vendors have APIs | ✅ via vendor | ✅ vendor status | Integrate one vendor |
| EIN | No IRS API found; vendors obtain it | ✅ via vendor | ⚠️ store letter | Same vendor |
| Delaware annual tax | State website | ❌ or vendor | ⚠️ receipt | Task plus vendor |
| Form 1065 / K-1 | IRS MeF (needs ETIN, EFIN, assurance testing) | Possible, **not advised** | ⚠️ preparer's acknowledgement | Preparer files. We supply data, deliver K-1s |
| 1042-S | IRS IRIS A2A (software developer approval) | Possible, later | ⚠️ | Preparer files |
| TIN matching | IRS e-Services (eligibility to confirm) or vendors | n/a | ✅ via vendor | Integrate at onboarding |
| Sanctions | [OFAC Sanctions List Service API](https://sanctionslist.ofac.treas.gov/) | n/a | ✅ | Add to screening |
| 13D/G, HSR, CFIUS, outbound, BE-13 | Legal judgement | ❌ | ⚠️ | Flag for counsel |

Vendor options, from their own pages and not yet evaluated: [doola](https://docs.doola.com/api/formation) (formation, registered agent, EIN; has a sandbox), [CorpNet](https://www.corpnet.com/corpnet-api/business-formation/) (formation; sources disagree on EIN by API), [FileForms](https://fileforms.com/business-formation-api/) (formation, annual reports, foreign qualification). No Blue Sky filing API was found.

### 8.3 Form D through EDGAR: how it would work

**What the SEC requires** ([API toolkit](https://api.edgarfiling.sec.gov/), [API overview](https://www.sec.gov/files/edgar/filer-information/api-overview.pdf), [Filer Manual](https://www.sec.gov/files/edgar/filermanual/edgarfm-vol2-v77.pdf))

| Item | Detail | Consequence for the product |
|---|---|---|
| CIK for the SPV | Each issuer needs its own EDGAR account (Form ID application, reviewed by the SEC) | Start it at formation, not after first sale |
| Filer API token | Belongs to the SPV; lasts 1 year | Store encrypted; remind before expiry |
| User API token | Belongs to a **named person** with Login.gov; lasts 30 days | A person must renew. No fully unattended filing |
| Delegation | A filing agent can be delegated, still pairing tokens with a filer-side user | CapHive can register as filing agent later |
| Status check | Submission Status API: accepted, published or **suspended** | Accepted is not final; keep checking |

```mermaid
sequenceDiagram
  participant GP as GP signer
  participant C as CapHive
  participant E as EDGAR
  C->>C: First sale date set, Form D task created
  C->>C: Draft Form D from SPV data, run checks
  C->>GP: Review and approve
  GP->>C: Approve, provide current user token
  C->>E: Test submission
  E-->>C: Errors or clean
  C->>E: Live submission
  E-->>C: Accession number
  C->>E: Poll status
  E-->>C: Accepted and published, or suspended
  C->>E: Read public filing and compare
  C->>GP: Verified, or mismatches listed
```

**To confirm before building:** the current Form D XML specification, that the Submission API accepts it, and how test submissions work. None of these came up in research.

### 8.4 Verification: the cheapest and most useful part

It works **even when counsel or a partner files**, and published filings need no credentials.

| Check | How | Northstar example |
|---|---|---|
| It exists | Read the SPV's filing list at `data.sec.gov/submissions/CIK##########.json` | Form D found |
| On time | Filing date against first sale + 15 days | Filed by Mar 16, 2027 |
| Accepted | Status API (needs the filer token) | Accepted, not suspended |
| Matches our books | Compare the filed fields with CapHive | Amount sold $2,000,000; 18 investors; exemption 506(b), 3(c)(1) |
| Still true | Re-compare monthly | A 19th investor from a new state shows the count has moved and raises a state task. A higher count alone does not by itself require an amendment |
| States covered | Investor states from **our own records** (the public Form D does not list them) against uploaded receipts | CA ✅, NY ✅, TX missing |

The SEC requires an identifying User-Agent and caps requests at about 10 per second.

For states, verification is weaker: we read the uploaded receipt, match entity, state, date and fee, and mark it **"evidenced"**, not "verified". The screen must never blur the two.

### 8.5 Rules and risks

| Rule | Why |
|---|---|
| Nothing is submitted without a named GP signer approving that exact version | Form D is signed for the issuer and is public at once |
| CapHive never signs and never decides the exemption | Legal advice and liability |
| Test submission and checks before live | A mistake can only be fixed by a public amendment |
| No silent retry after a timeout: check status first | Avoids duplicate filings |
| Tokens encrypted, never logged or shown to the AI assistant | They allow filing in the SPV's name |
| Every submission, response and receipt kept | Audit evidence |
| Deadline alerts stay on even when a partner files | The GP still owns the deadline |

### 8.6 Order of work

| Step | Deliverable | Needs | Size |
|---|---|---|---|
| 1 | Filing tracker (level 1) | Nothing external | M |
| 2 | Form D verification against EDGAR (level 2) | CIK only | S |
| 3 | Form D and state package preparation (level 3) | SPV and investor fields | M |
| 4 | Formation and EIN through one vendor | Contract | M |
| 5 | Form D submission (level 4) | SEC specification, tokens, legal terms | L |

## 9. US wording, delivered through i18n

**In plain words:** *i18n* (internationalisation) means screen text comes from translation files instead of being typed into the screen. A US investor should see "Investor account", an Indian investor "Folio", for the same thing.

**Rule:** the SPV's **market** chooses the terms; the user's **locale** chooses language and date format. A GP in Bengaluru running a Delaware SPV sees US terms.

| Key | US market | India market |
|---|---|---|
| `terms.vehicle` | SPV | Scheme |
| `terms.investor` | Member (LLC) / Limited Partner (LP) | Investor / LP |
| `terms.investor_account` | Investor account | Folio |
| `terms.contribution` | Capital contribution | Remittance |
| `terms.commitment` | Subscription / commitment | Commitment |
| `terms.tax_id` | SSN / EIN | PAN |
| `terms.bank_code` | ABA routing number | IFSC |
| `terms.investor_statement` | Capital account statement | Statement of account |
| `terms.tax_certificate` | Schedule K-1 | Form 64C |
| `terms.offering_document` | PPM | PPM |

| Today | Needed |
|---|---|
| Locales `en`, `en-US`, `ja` | Keep; add a `terms.<market>.*` namespace |
| Locale comes from the browser header (`with_locale.rb`) | Add market on the fund; one helper, `term(:key, fund)` |
| 152 of 2,766 `.erb` files call `t()`; about 100 view lines mention "Folio" | Convert SPV-journey screens first, not the whole app |
| `en-US.yml` relabels Tax ID and routing number | Move these into the `terms` set |
| Ransack, grid headers, exports, document templates, Jarvis | Same keys, so one screen never says two things |
| Emails | **Decision needed:** existing mailers stay unchanged unless you approve |

Data names (formulas, account entry names, import column headers) do not change.

## 10. What to build, in order

**In plain words:** four phases, each ending in a test a non-engineer can watch. Phase 0 fixes what is wrong today. Phase 1 lets one US SPV raise and close. Phase 2 lets it live and exit. Phase 3 gives fund managers a reason to move to us.

The G numbers in section 6.10 show which gaps each phase closes.

```mermaid
flowchart TD
  P0[Phase 0<br/>Fix five defects] --> P1[Phase 1<br/>Close one US SPV]
  P1 --> P2[Phase 2<br/>Run and exit it]
  P2 --> P3[Phase 3<br/>Win on multi-vehicle]
```

| Phase | Items | Size | Gate: done when |
|---|---|---|---|
| **0** | EOI lock and deadline; entity AML screening; encrypt tax IDs; keep allocation overrides; US date format | S | Each has a failing-then-passing end-to-end test |
| **1** | SPV type and template | M | New SPV in under 10 minutes |
| 1 | IO → SPV conversion | M | 18 EOIs become 18 commitments, no retyping |
| 1 | US onboarding: accreditation, W-9/W-8, state, market terms | L | US investor completes one form |
| 1 | Form D and Blue Sky tracker, headcount limits | M | Every deadline appears without manual entry |
| 1 | Form D verification against EDGAR | S | A filed amount that differs from our books is flagged |
| 3 | Form D preparation and submission | L | A test filing is accepted end to end |
| **2** | Deal-by-deal waterfall and carry | L | Reproduces the section 5 table to the cent |
| 2 | K-1 delivery, tax data export | M | All members receive, download is logged |
| 2 | Wind-down checklist, final statements | S | SPV cannot close with open items |
| **3** | Allocation and offer log, expense record, variance report | M | Stage 6.7 questions each answered by one report |
| 3 | Cross-vehicle side letter rights, LPAC consent | M | Missed co-invest right is flagged |
| 3 | SPV provisioning API, partner integrations | M | An admin creates an SPV by API |

Sizes are relative (S, M, L), not estimates.

Existing specs to reuse in [`us_gtm/`](us_gtm/): investor qualification, US tax forms, tax center, bank instruction controls, legal structure, closing room. They are **plans, not built features**. For SPVs, note that `us_fund_legal_structure.md` groups SPVs by `Entity.parent_entity`, which is a firm hierarchy and not a fund-to-SPV link.

### 10.1 The approach

**In plain words:** an SPV is not a new product inside CapHive. It is **a fund of a special type**, so ledger, calls, statements, documents and the portal work from the first day. We add what is different.

| Principle | What it means in practice | Why |
|---|---|---|
| An SPV is a `Fund` with a type | New fields on the fund; no parallel "SPV" records | Everything built for funds keeps working |
| New behaviour only where a type or market is set | Indian funds behave exactly as before | No risk to existing clients |
| Rules are data | State deadlines, fees and limits are editable rows | Law changes without a release |
| Record first, automate later | Store the split and the reason; do not compute it | We learn the real rules from use |
| Preview before doing | Conversion, filing and publishing show the result first | These are hard to undo |
| Say how sure we are | "Verified" (checked at source) against "Evidenced" (receipt uploaded) | Avoids false comfort |
| Partners for licensed work | Formation, banking, tax | Liability stays where the licence is |

| Component | How it would be built | Reuses | New |
|---|---|---|---|
| SPV type and template | Fields on the fund; a template record creates unit class, documents and checklist | Funds, form types, formula copy | Template record |
| IO → SPV | One operation per investor, in one transaction per SPV | The onboarding wizard's steps (`InvestorOnboard`), account numbering | Preview screen |
| US onboarding | US form types plus structured fields that rules can read | KYC, e-sign, AML | Eligibility status, tax form record |
| Filings | A filing record with trigger, due date, proof and status | Compliance duties, calendar, tasks | "First sale" triggers; EDGAR read and submit |
| Waterfall | A calculator that stores each step per investor | Distributions, payouts | The calculator |
| K-1 delivery | Bulk upload, match on account number, publish | Documents, access rights, import matching | Publish state, download log |
| Journey | An SPV journey template | The capital call journey | SPV checks |
| Wording | Terms chosen by the fund's market | i18n, `en-US` | `terms.<market>.*` |

The technical design (data model, policies, query budgets) is **not** in this document and would be written per phase before any code.

## 11. Security

**In plain words:** we hold tax numbers, bank details and ownership records. A leak or a redirected wire is the worst thing that can happen to a client, and US buyers will ask how we prevent it before they sign.

*SOC 2 Type II* is an independent audit that security controls worked over a period of months.

| Area | Requirement | Today | What could happen |
|---|---|---|---|
| Tax IDs | Encrypt at rest, mask on screen, keep out of logs, exports and AI prompts | ❌ plain text in the `pan` column | A leak exposes investors to identity theft |
| AML accuracy | Screen entities as entities; rescreen periodically; OFAC explicit | ❌ always `individual` (`aml_api_response_service.rb:77`) | We admit a sanctioned party |
| Offering controls | Server-side lock and deadline on EOIs | ❌ toggle is display only | Records and the legal position disagree |
| Wire fraud | Verified bank details, second approval on change, out-of-band confirm | ❌ | Investor money is sent to a criminal |
| Access | Pundit policy on every new record; investor sees only own K-1 | Existing pattern, apply it | One investor sees another's tax form |
| Audit | Who was offered, allocated, approved; filing proof | ⚠️ | We cannot show what was decided or when |
| Filing tokens | Encrypted, expiry tracked, never logged | Not built | Someone files in the SPV's name |
| Privacy | Reg S-P: incident response, 30-day notice, vendor list | Needs documented programme | Regulatory finding for the client; lost trust |
| Assurance | US buyers will ask for SOC 2 Type II | Confirm status | Deals stall in the buyer's security review |
| Data residency | US investor data on the US site only | US deployment config exists | Breach of contract or privacy duties |

## 12. Notifications

**In plain words:** who is told what, so no deadline depends on somebody remembering. All are new or extended notifications for SPV events.

| Trigger | To | Channel | Why |
|---|---|---|---|
| IO opened, EOI reminder, allocation set | Investor | Email, portal, app | Investors act before deadlines |
| Accreditation or W-8 expiring | Investor, ops | Email, task | Expired evidence blocks signing later |
| Wire received, short or unmatched | Investor, ops | Email, task | Shortfalls delay the investment |
| Filing due in 10, 5, 1 days; overdue | GP, compliance | Task, email | Missed filings are the costliest silent failure |
| Headcount or ERISA threshold near | GP | In-app, task | Warn before the limit, not after |
| K-1 available or corrected | Investor, tax delegate | Email, portal | Investors are waiting to file taxes |
| Distribution approved | Investor | Email, portal | Investors check their bank details before money moves |

## 13. What we do not do

**In plain words:** the lines we do not cross, mostly because each needs a licence or carries professional liability. Say these clearly in sales.

| Not us | Who | Why | What we do instead |
|---|---|---|---|
| Legal advice or drafting | Counsel | Liability; we merge approved templates | Hold counsel's templates and fill them in |
| Hold or move money | Partner bank | Licensing | Produce instructions and payment files; match what arrives |
| Sign a filing | GP's authorised signer | CapHive may submit an approved filing (section 8.3), never sign it | Prepare it, show the signer every value, send after approval |
| Prepare or sign tax returns | Tax preparer | Professional liability | Give the preparer clean data; deliver the K-1s |
| Act as broker-dealer, charge success fees on raises | | Broker registration risk | Charge a software fee that does not depend on money raised |
| Run a public deal marketplace | | Changes our regulatory position | Private invitations only |
| Automate expense allocation (yet) | GP decides, we record | Learn real rules first | Record the split, basis and approver |

## 14. Decisions needed

**In plain words:** choices that change what gets built. Each has a recommendation; none is settled until you say so.

| # | Decision | Recommendation | Why, and what changes if you choose otherwise |
|---|---|---|---|
| 1 | Software only, partners, or full service? | Software + partners | Partners give one-stop buying without licences. Software-only drops G10; full service needs a US operations team |
| 2 | First segment? | GPs with funds who add co-invest SPVs | Uses what we have. Choosing syndicates means competing on price and service |
| 3 | Standalone LLCs first, or series LLC too? | Standalone first | Simpler law and bank accounts. Series LLC adds compartment records |
| 4 | 506(b) only at launch? | Yes; add 506(c) with a verification vendor | Fewer checks at launch. Adding 506(c) needs verification evidence and a vendor |
| 5 | US AML and accreditation vendor? | Check IDFy's US coverage before picking another | We already integrate IDFy. A new vendor adds cost and a second integration |
| 6 | Pricing model? | Per firm plus per active SPV; compare with section 3.3 | Predictable for GPs with many SPVs. Per-raise pricing risks broker-fee concerns |

## 15. How far to trust this

- **Code findings** come from reading `main`; nothing was run. "Missing" means searches found nothing.
- **US deployment:** the code has a US configuration; the live US server was not inspected.
- **Market figures** are mostly secondary and vendor sources.
- **Regulatory rows** marked "general knowledge" or "Counsel" were not checked against a source.

## 16. The screens after implementation

**In plain words:** what a user would actually see. The mock-ups are in [`us_spv_mocks/index.html`](us_spv_mocks/index.html). Open it in a browser **with the app running on `localhost:3001`**, because it loads the app's own styles. They are sketches with invented data, not built screens.

```mermaid
flowchart LR
  A[GP: S1 list, S2 new] --> B[S5 offers, S4 allocate, S6 create]
  B --> C[S3 SPV home]
  C --> D[Investor: S7 join]
  D --> E[S8 review, S9 close, S10 bank, S11 register]
  E --> F[S12 filings, S13 file, S14 verify]
  F --> G[S15 vehicles, S16 exit, S17 tax docs]
  G --> H[Investor: S18 my SPV]
  G --> I[S19 wind-down]
```

| ID | Screen | Seen by | Journey step | Closes gaps | What it is for |
|---|---|---|---|---|---|
| S1 | All SPVs | GP, compliance | Anytime | G6, G16 | A manager with a dozen SPVs needs one list showing which needs attention. |
| S2 | New SPV from template | GP | 1 Set up | G6, G7 | Everything that is the same from SPV to SPV is chosen once, in the template. |
| S3 | SPV home | GP | All | G6, G14, G15 | One page answers: where is this SPV, and what must happen next? |
| S4 | IO allocation | GP | 3 Allocate | G1, G4, G27 | Priority rights first, everyone else in proportion, and hand changes are kept. |
| S5 | Waitlist and offer log | GP, compliance | 2 Syndicate | G26, G27 | Proves who was offered the opportunity, what they did, and who was left out and why. |
| S6 | Create SPV from IO: preview | GP | 4 Form SPV | G8, G13, G14 | Nothing is created until the GP has seen what will happen and what is wrong. |
| S7 | Investor: join the SPV | Investor | 5 Onboard | G11, G12, G13 | One form, pre-filled, asking only what is new. |
| S8 | Eligibility review | GP, compliance | 5 Onboard | G11, G14, G2 | People look only at the exceptions. |
| S9 | Closing | GP | 6-7 Sign, fund, close | G15, G19, G20 | Who has signed, who has paid, and when the filing clock starts. |
| S10 | Bank instructions change | GP, second approver | 6 Fund | G19 | Changing where money goes needs two people and a phone check. |
| S11 | Member register | GP, auditors | Closing onward | G20 | The official list of owners on any date. |
| S12 | Filings tracker | GP, compliance | 8 File | G16, G24 | Every deadline for every SPV, created by the system. |
| S13 | Form D: review and file | Authorised signer | 8 File | G17, G18 | The signer sees every value and where it came from before anything is sent. |
| S14 | Filing verification | GP, compliance | 8 File, then monthly | G17 | Compares what the public record says with what our books say. |
| S15 | Allocation record across vehicles | GP, examiners | At investment | G26, G28 | Answers 'why this split and who paid what?' from one page. |
| S16 | Exit waterfall | GP | 11 Exit | G21 | Shows every step and number, so the split can be checked by hand. |
| S17 | Tax documents | Operations | 10 Annual | G23 | Upload once, check the matches, publish, and see who has opened theirs. |
| S18 | Investor: my SPV | Investor | Ongoing | G23, G29 | The investor's whole relationship with the SPV on one page. |
| S19 | Wind-down | GP | 12 Close | G25 | An SPV cannot be closed while anything is open. |

Gaps with no screen of their own are behind the scenes: G3 (encryption), G5 (dates), G9 (templates), G10 (formation vendor), G22 (fee presets, part of the S2 template), G29 (wording, visible on every screen) and G30 (API).

**Still to do before building:** each mock names the screen it copies; they have not been compared side by side with those live screens, and no phone layout is drawn.
