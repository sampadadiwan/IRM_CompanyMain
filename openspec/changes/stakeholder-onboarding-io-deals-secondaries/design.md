# Onboard a stakeholder for opportunities, deals and secondary sales: design

> **Audience:** the firm's product owner first (part 1), then engineering (parts 2 to 4).
> **Screens:** [mocks.html](mocks.html)
> **Status:** design only, except [Ask for KYC](#ask-for-kyc), which is built for advisors' single onboarding.
> **Read on 2026-12-29:** `spv_phase0` at `1e238893ef` (funds today) and the `IRM-rm` worktree, branch `rm_to_advisor` at `ed37fe28cd` plus its uncommitted work (single-prospect onboarding, still being edited). Everything here comes from reading the code; nothing was run.

**Three rules set by the user**

| # | Rule | Effect on this design |
|---|---|---|
| R1 | Follow funds exactly: no separate approval of an advisor's submission, and the firm's staff are emailed when an advisor onboards into an opportunity, deal or sale (funds: nothing new) | What an advisor submits is created at once. An opportunity interest still goes through the normal interest approval **every** interest gets |
| R2 | Do not change onboarding for funds in any way | Fund screens, fund sheet and fund behaviour stay as they are. See [How funds are kept identical](#how-funds-are-kept-identical) |
| R3 | An advisor needs Onboard on that specific record | A permission on one fund, opportunity, deal or sale never counts for another |

**Decisions needed**

| # | Question | Recommendation |
|---|---|---|
| Q1 | The cross-company email fix closes a hole that funds have today. Should it apply to funds too? It is the only fund change on the table | **Yes.** It only refuses emails that belong to a company that is not an investor. If no, funds stay as they are, hole included |
| Q2 | Should the new stakeholder be given access to the deal or sale, as a fund commitment gives access to the fund? | **Yes**, it is what funds do. They could then see that deal or sale |
| Q3 | Add one column, `expression_of_interests.import_upload_id`? It changes an existing model | **Yes.** Without it, Delete Imported Data cannot take back an interest added to an existing stakeholder |

## Contents

- [1. The idea](#1-the-idea)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
- [3. One card per box](#3-one-card-per-box)
- [4. Reference](#4-reference)

---

## 1. The idea

### What this adds

- Today **Onboard Stakeholder** creates a stakeholder, a login, a KYC and a **fund commitment** in one go, from a wizard or a sheet, by the firm's staff or by an outside advisor.
- The same flow will work from an **opportunity**, a **deal** and a **secondary sale**. Only the last step differs.

| Started from | Last step creates | Who may start it |
|---|---|---|
| Fund (today, unchanged) | A commitment | Staff, or an advisor with Onboard on that fund |
| Opportunity | An interest | Staff who may add an interest, or an advisor with Onboard on that opportunity |
| Deal | A deal investor | Staff who may add a deal investor, or an advisor with Onboard on that deal |
| Secondary sale | A **buyer's** interest, never a seller's offer | Staff who may manage the sale's interests, or an advisor with Onboard on that sale |

### The idea in one picture

```mermaid
flowchart LR
  G["① Give Onboard<br/>firm names one advisor<br/>on one record"] --> E["② Way in<br/>staff: the record's page<br/>advisor: Onboard LPs"]
  E --> D["③ Wizard or sheet<br/>for that one record"]
  D --> C["④ Permission check<br/>staff rule or<br/>Onboard rule"]
  C -->|yes| N["⑤ Create together<br/>stakeholder, login,<br/>KYC, advisor"]
  C -->|no| X["Refused<br/>nothing created"]
  N --> L["⑥ Last step<br/>interest, deal investor<br/>or buyer interest"]
  L --> S["⑦ Afterwards<br/>who sees what,<br/>who is told"]
```

| Box | In one line |
|---|---|
| ① Give Onboard | The firm lets one advisor bring investors into one record |
| ② Way in | A button beside the ones each side already uses |
| ③ Wizard or sheet | The current steps; the sheet is one per kind of record |
| ④ Permission check | Asked when the page opens, on each row, and again before saving |
| ⑤ Create together | All or nothing, as today |
| ⑥ Last step | The only part that differs |
| ⑦ Afterwards | The same rules as for funds, wherever they can be the same |

### Key concepts

```mermaid
flowchart LR
  F["Firm"] -->|gives| O["Onboard"]
  O -->|on one| R["Record"]
  A["Advisor"] -->|holds| O
  A -->|brings in| S["Stakeholder"]
  S -->|gets a| K["KYC"]
  S -->|and a| L["Last step"]
  L -->|in the| R
```

| Term | Meaning | Example | Stored in |
|---|---|---|---|
| Firm | The company that owns the record | Alpha Capital | `entities` |
| Record | The fund, opportunity, deal or sale being onboarded into | Lotus Growth Round | its own table |
| Stakeholder | The investor, as the firm knows them | Dune Family | `investors` |
| Investor advisor | A person in another firm who acts for investors | Priya Nair, Wealthwise | `users` with the advisor role |
| Onboard | Permission to bring new investors into **one** record | Priya on Lotus | the Onboard bit in `access_rights.permissions` |
| Interest | A request to invest. Not a commitment | ₹50,00,000 in Lotus | `expression_of_interests` |
| Deal investor | An investor's line on a deal, with a status | Dune on Project Cedar | `deal_investors` |
| Buyer interest | An offer to buy shares in a sale | 1,000 shares of Zenith | `interests` |
| Upload | One sheet, tied to one record | cedar-investors.xlsx | `import_uploads` |

#### Onboard, in plain words

Onboard is a guest pass to **one** room. Meera (at the firm) gives Priya a pass for *Lotus Growth Round*. Priya can bring new investors in through that door and no other.

```mermaid
flowchart TB
  P["Priya holds Onboard<br/>on Lotus only"] -->|yes| A["Lotus<br/>opportunity"]
  P -->|no| B["Another<br/>opportunity"]
  P -->|no| C["Project Cedar<br/>deal"]
  P -->|no| D["Alpha AIF I<br/>fund"]
```

| Question | Answer |
|---|---|
| Who gives it? | Anyone at the firm who may edit that record, on its **Onboarding Partners** page |
| What does it allow? | Adding **new** investors to that record, by wizard or sheet |
| What does it not allow? | Opening the record, or seeing its other investors or documents |
| Does the ordinary Grant Access give it? | No. Nor does being an investor's advisor |
| Does Onboard on a fund cover the firm's deals? | No. Each record is given separately |
| When does removing it take effect? | On the advisor's next click, and on sheet rows not yet read |
| What happens to investors already brought in? | They stay with the advisor |
| Do the firm's own staff need it? | No. Their existing permissions decide |

### Compared with fund onboarding as it works today

"Same" means the same rule and the same shared step.

| | Fund, today | Opportunity | Deal | Secondary sale |
|---|---|---|---|---|
| Stakeholder, login | Created together | Same | Same | Same |
| Blank KYC | Always | Only if [Ask for KYC](#ask-for-kyc) is on | Only if it is on | Only if it is on |
| Advisor's permission | Onboard on that fund | Onboard on that opportunity | Onboard on that deal | Onboard on that sale |
| Last step creates | Commitment | Interest | Deal investor | Buyer interest |
| **Separate approval of what an advisor sent** | None | None | None | None |
| What normally follows for that record, whoever added it | Nothing: the commitment is live | **Normal interest approval**: starts unapproved | Nothing: starts at the deal's first status, usually Active | Normal short-listing: starts as pending |
| Last step optional? | For staff yes; for an advisor no | No | No | No |
| Amount | 0 allowed, usual at onboarding | Between the smallest interest and the raise | More than 0 | Whole shares, at a price in the sale's range or its fixed price |
| KYC linked to the last step | Yes, on the commitment | Yes, on the interest | **No link field**; it is on the stakeholder | **No link field**; it is on the stakeholder |
| Closed to advisors when | No closing check | Past last date, interests locked, or an SPV exists | Not "Open", or archived | Outside its dates |
| KYC email | If switched on | Same | Same | Same |
| Alert to the firm's staff, advisor onboarding only | None | Email and in-app: tag `IO` | Email and in-app: tag `Deal` | Email and in-app: tag `Secondary` |
| Other email | An SPV's new member is told what to do next | None | None | None |
| Investor's own access to the record | Given | Given | Given (**Q2**) | Given, as Buyer (**Q2**) |
| Document generation | Staff only | Not offered | Not offered | Not offered |
| Ad-hoc fund KYC email | Offered | Not offered: it belongs to a fund | Not offered | Not offered |

### Ask for KYC

**Built 2026-12-29.** A setting on each opportunity, deal and secondary sale: whether an investor onboarded there gets a KYC. Where this page says a KYC is created for one of these, read "if Ask for KYC is on".

| Question | Answer |
|---|---|
| Where is it? | A toggle on the New and Edit forms, and a line on the record's details |
| Who sets it? | Only those who can edit the record |
| Default | Off, also for records that already exist |
| Off | No KYC is created. The wizard has five steps: no KYC step, no Notify step, no KYC email |
| On | A blank KYC is created as before. The person onboarding cannot skip it |
| Does the request decide? | No. The server reads the setting, so posted KYC details are ignored when it is off |
| Funds | No such setting. A KYC is always created |
| Turned on later | Applies to the next investor. Nothing is added to those already onboarded |

```mermaid
flowchart LR
  O["Onboard into a<br/>fund"] -->|always| K["Blank KYC"]
  P["Onboard into an<br/>opportunity, deal, sale"] --> Q{"Ask for KYC"}
  Q -->|on| K
  Q -->|off| N["No KYC"]
```

**What depends on the KYC being there**

| Part | With no KYC |
|---|---|
| Advisor's later access | Not affected. It comes from the access right and the advisor link, and carries over to an SPV |
| Creating an SPV from the opportunity | Works, with the warning "No KYC yet". An investor's existing KYC is used if they have one |
| US SPV member | **Blocked** ("No KYC on this commitment"): no documents to sign and no capital calls until a KYC is added to the commitment |
| SPV signatory emails | Taken from the interest's signatory if it has one, else added by hand |
| Documents generated from an interest | Not generated until a KYC is linked |
| Interests list | The KYC column says "Missing" |
| New SPV member's email | Says to wait for the KYC form, and links to the commitment |
| Emails to staff about a new interest or prospect | Still say "Check the KYC". Not changed: mailers are left alone |

Column: `ask_for_kyc` (not null, default false) on `investment_opportunities`, `deals` and `secondary_sales`; see `migrations/`. Code: `InvestorOnboarding#asks_for_kyc?`. Scenarios: `advisor_prospect_interest.feature`.

**What the advisor can see afterwards**

| | Fund, today | Opportunity, deal or sale |
|---|---|---|
| Lands on | The new KYC page | Onboard LPs, with a message naming what was created |
| The new investor's own line | Commitment | Interest, deal line or buyer interest |
| Other investors | Never | Never |
| Fill in the KYC | Yes | Yes |
| **Open the KYC page** | Yes | **No, until the investor has a commitment** |
| **Receives the KYC email** | Yes | **No, until the investor has a commitment** |

The last two rows are the main difference. An advisor's sight of a KYC comes only through a fund commitment. That is an existing, deliberate rule and is not changed. So on these records the KYC email needs the investor's own login (step 3), and the wizard says so.

**When the stakeholder already exists**

| Who | Fund, today | Opportunity, deal, sale |
|---|---|---|
| Wizard, staff or advisor | Refused | Same |
| Sheet by staff: name **and** email match, new Import Ref | Another KYC and commitment are added | Another KYC and interest are added. On a deal, refused if they are already on it: one line per investor |
| Sheet by staff: both match, no Import Ref | Row skipped | Same |
| Sheet by staff: only one matches | Row fails | Same |
| Sheet by an advisor | Never added to; the row is skipped or fails | Same |

### Walkthrough: one example, start to finish

**Setup.** Alpha Capital runs the opportunity *Lotus Growth Round* (smallest interest ₹10,00,000) and the deal *Project Cedar*. Meera works there. Priya Nair is an advisor at Wealthwise.

**Legend.** ✓ done, ● we are here, ○ not started, ↺ undone.

| # | When | What happens | Behind the scenes | Where things stand |
|---|---|---|---|---|
| 1. Give Onboard | Mon | Meera opens Lotus, Onboarding Partners, and gives Priya Onboard | ① saves one permission. No email | **● Priya can onboard**<br/>○ Dune in Lotus |
| 2. Onboard one | Mon | Priya opens Onboard LPs and picks **Onboard one LP** for Lotus | ② lists only records that gave her Onboard | ✓ Priya can onboard<br/>**● Dune's form** |
| 3. Fill and submit | Mon | Dune Family, own login on, ₹50,00,000 | ④ passes; ⑤ and ⑥ save everything together | ✓ Priya can onboard<br/>**● Dune in Lotus, unapproved** |
| 4. Normal approval | Tue | Meera approves the interest like any other | Existing approval; Dune gets the existing approval email | ✓ Dune in Lotus<br/>**● Dune's KYC** |
| 5. Stall | Wed | Priya uploads a Lotus sheet; one row asks for ₹5,00,000 | That row fails, nothing of it is kept; the others go in | ✓ 2 rows created<br/>**● 1 row to correct** |
| 6. Wrong record | Wed | Priya tries Project Cedar's address | ④ refuses: her permission is on Lotus | ✓ Lotus unchanged<br/>**○ Cedar, nothing created** |
| 7. Undo | Thu | Meera removes Onboard | Next click refused | **↺ Priya can onboard**<br/>✓ Dune stays with Priya |

```
 Onboard LPs                                    Priya Nair, Wealthwise
 ┌ Alpha Capital: opportunities ───────────────────────────────────┐
 │ Lotus Growth Round   INR   31/03/2027  [Onboard one LP] [Upload]│
 └─────────────────────────────────────────────────────────────────┘
```

**What to notice**

- Step 3 has no wait for the firm to accept Priya's submission. Step 4 is the approval every interest gets, including one Meera adds.
- In step 6 the permission on Lotus did nothing for Cedar, though both belong to Alpha Capital.

### Key ideas

| Idea | Why |
|---|---|
| Only the last step differs | One flow to learn; one set of rules for stakeholder, login, KYC and advisor |
| Funds are the reference and are not edited to fit | The new kinds copy funds, never the other way round |
| One record per wizard and per sheet | An advisor's permission is on one record, so nothing on the sheet can point elsewhere |
| Created now, normal life afterwards | What follows depends on the record, not on who brought the investor |

### FAQ

- **Does the firm approve what an advisor sends?** No, exactly as for funds. An opportunity's interest is then approved or not like every other interest.
- **How does the firm notice a new one?** An advisor's entry sends an email and an in-app notice to staff tagged `IO`, `Deal` or `Secondary`, or to all employees if nobody is tagged. A sheet sends one summary per record. Staff onboarding sends nothing.
- **Can an advisor add a seller to a sale?** No. A seller already holds shares, so they are already the firm's stakeholder.
- **Can the advisor add a second interest for an investor they already brought in?** Not here. Onboarding is for new investors; the investor's own screens are used after that.
- **What if an opportunity becomes an SPV?** The approved interest becomes a commitment using the same KYC, and the advisor gets access to the SPV. That exists already.

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
  G["① Onboarding<br/>Partners"] --> E["② Record pages,<br/>Onboard LPs"]
  E --> W["③ Wizard"]
  E --> I["③ Sheet"]
  W --> C["④ Onboarding<br/>Authority"]
  I --> C
  C --> N["⑤ InvestorOnboard<br/>shared steps"]
  N --> F["Fund commitment<br/>unchanged"]
  N --> P["⑥ Prospect<br/>last step"]
  P --> S["⑦ Existing<br/>visibility rules"]
  classDef new fill:#d4edda,stroke:#28a745
  classDef mod fill:#fff3cd,stroke:#ffc107
  classDef old fill:#e9ecef,stroke:#6c757d
  class I,P new
  class E,W,N mod
  class G,C,F,S old
```

Green is new, amber is changed, grey is reused. "Changed" is measured against `rm_to_advisor`.

| Box | Real names | Change |
|---|---|---|
| ① | `OnboardingPartnersController` | Reused |
| ② | `expression_of_interests/_index`, `deals/_list_view_header`, `deal_investors/_index`, `interests/_index_header`, `onboard_lps/index` | One button each; sheet button for the three kinds |
| ③ wizard | `InvestorOnboardingsController`, `investor_onboardings/new` | Staff allowed for the three kinds; wording |
| ③ sheet | `ProspectOnboarding` import type, `ImportProspectOnboarding`, `ProspectOnboardingColumns` | New, beside the fund importer |
| ④ | `OnboardingAuthority`, `OnboardingTarget` | Reused |
| ⑤ ⑥ | `InvestorOnboard`, new `ProspectOnboard` built on it | The prospect part moves to its own class |
| ⑦ | Existing policies | Reused |

### One run, end to end

```mermaid
sequenceDiagram
  participant U as Priya or Meera
  participant W as Wizard or sheet
  participant A as Permission check
  participant E as Engine
  participant D as Database
  U->>W: submit Dune for Lotus
  W->>A: may this person?
  A-->>W: yes
  W->>E: create
  E->>A: ask again
  E->>D: stakeholder, login, KYC
  E->>D: advisor, last step
  D-->>E: saved together
  E->>U: KYC email to Dune if on
  E-->>U: created
```

### Lifecycles

```mermaid
stateDiagram-v2
  state "Interest" as I {
    [*] --> Unapproved
    Unapproved --> Approved: firm approves
    Approved --> Unapproved: firm unapproves
  }
  state "Buyer interest" as B {
    [*] --> Pending
    Pending --> ShortListed
    Pending --> Rejected
    Pending --> Withdrawn
  }
```

A deal investor takes the deal's first status and then moves as any other. No status is added.

### What changes against `rm_to_advisor`

That branch treats an advisor's submission as something the firm then accepts. R1 removes that.

| # | There today | In this design |
|---|---|---|
| 1 | Wizard banner: the firm "will accept or decline their interest" | "Onboarding into **Lotus Growth Round** at **Alpha Capital**." as for funds |
| 2 | Step 5: "then accepts or declines it" | "Created in the stakeholder's name when you click Onboard." For an opportunity it adds "It then goes through the normal interest approval." |
| 3 | After submit: "will approve or decline", "take it forward or decline", "short-list or reject" | Says what was created. Only the opportunity mentions the normal approval |
| 4 | Onboarding Partners help: "an interest for you to decide on" | "one at a time or from a sheet", as for funds |
| 5 | An alert goes to the firm's staff for each opportunity interest sent (`NewInterestNotifier`) | Sent once for an advisor's onboarding; not for staff onboarding. The investor's own New interest form still sends it |
| 6 | A buyer interest emails the investor's sale contacts and the sale's chosen staff (`notify_interest`) | Skipped from onboarding, wizard and sheet. The ordinary form is unchanged; no mailer is edited |
| 7 | A deal investor is given a waiting status ("Pending", or the first undecided one) | The deal's first status, as the firm's own Import Investors sheet does |
| 8 | Staff are sent to the record's page instead of the wizard | Staff use the wizard |
| 9 | One at a time, advisors only | Wizard and sheet, both sides |
| 10 | Investor gets access to an opportunity, not to a deal or sale | Access given for all three (**Q2**) |
| 11 | Step 6 says the advisor "receives the KYC email" | Corrected: not before a commitment |
| 12 | Unchanged: interest starts unapproved, buyer interest starts pending, advisor is the investor's advisor on that record | Kept |

### How funds are kept identical

**Baseline:** `spv_phase0` at `1e238893ef`. A difference from it is a defect, except Q1 if approved.

| Fund part | Where code is shared | How it stays the same |
|---|---|---|
| Fund sheet, sample file, help page | Not shared | The three kinds get their own import type, columns, samples and help page. `ImportInvestorOnboarding`, `InvestorOnboardingColumns::COLUMNS` and `investor_onboardings.xlsx` are not edited |
| Delete Imported Data for fund sheets | Not shared | The `InvestorOnboarding` entry in the model map is not edited; the new type has its own |
| Who may upload a fund sheet | `ImportUploadPolicy` | The fund rule stays; a second rule is added for the new type only |
| Wizard page | `investor_onboardings/new` | New text sits only behind "a target is present". With a fund or none, the page is compared character for character with the baseline |
| Form rules and engine | `InvestorOnboarding`, `InvestorOnboard` | The three kinds use subclasses. The fund classes gain only hooks that return today's answer |
| Onboard LPs | One page | Fund cards unchanged. An advisor with only fund permissions gets exactly today's page |
| Onboarding Partners | One controller | The fund page keeps its text and address |
| Staff's fund wizard | Same address | Without a target id, the same path as today |

**Differences `rm_to_advisor` has already introduced for funds, to be put back before merge**

| Difference | Put back by |
|---|---|
| Wizard page attribute `delegated-fund-id` became `delegated-to` | Keep the old attribute for funds; add the new one only with a target |
| Help text on Onboard LPs now names opportunities, deals and sales | Show the longer text only when the advisor holds one |
| Two refusals for advisors: company check on the primary email, and a neutral message for a login used elsewhere | **Q1**: keep for funds, or limit to the three kinds |

**Proof:** the baseline pages, the fund sample file and the results of the existing fund onboarding scenarios are saved first, then compared after every phase. The existing fund features must pass with no edit to them.

### The cross-company email rule

**The hole.** The new stakeholder is linked to whatever company already uses that primary email. The advisor then becomes an advisor **of that company**. With a fund company's email, an advisor could reach that company's own stakeholders and KYCs.

```mermaid
flowchart TB
  E["Primary email typed<br/>by an advisor"] --> Q{"Which company<br/>uses it?"}
  Q -->|none| OK["Allowed"]
  Q -->|an investor| OK
  Q -->|any other| NO["Refused<br/>nothing created"]
```

| Point | Rule |
|---|---|
| Applies to | Outside advisors, wizard and every sheet row, on opportunities, deals and sales. On funds: **Q1** |
| Allowed | A new company, or one of type Investor, Investment Advisor or Family Office |
| Message | "can't be used to onboard this stakeholder. Use the investor's own email, or ask the firm to add them". It never names the company |
| Checked | In the form, and again after the stakeholder is linked, because it may change in between |
| A login that belongs elsewhere | Refused with "… can't be given access to this stakeholder" |
| Staff | Not affected |

### What users see

| Who | Before (`rm_to_advisor`) | After |
|---|---|---|
| Staff on an opportunity, deal or sale | Add the stakeholder, KYC and interest on three screens | **Onboard Stakeholder** beside the existing button |
| Advisor on Onboard LPs | "Onboard one prospect" for these; a sheet for funds only | **Onboard one LP** and **Upload a sheet** for all |
| Investor | KYC email if switched on | Same |

| Journey | Staff | Advisor |
|---|---|---|
| Permission | None new | Meera gives Onboard on the record |
| Start | Record's list of interests or investors | Onboard LPs |
| Steps 1 to 4, 6, 7 | As fund staff today | As a fund advisor today |
| Step 5 | The last step for that record | Same |
| Many at once | **Import from Excel** on step 1 | **Upload a sheet**, or step 1 |
| Lands on | Stakeholder page, as for funds | Onboard LPs with a message |
| Undo | Delete Imported Data for a sheet; ordinary delete for one | Asks the firm |

| Screen standard | How it is met |
|---|---|
| Copies an existing screen | Each mock names the file copied; no new styles |
| Explains itself | Help icon by the title; step 1 says what is created |
| Empty state | Onboard LPs keeps "No fund has given you Onboard yet." |
| Closed record | "No longer takes interests" in place of the buttons |
| Errors | Listed at the top: "Nothing was saved", as today |
| Dates and amounts | Locale dates, record's currency, numbers right-aligned |
| Confirmation | Removing Onboard keeps today's prompt; the page is shared with funds, so restyling it is out of scope |

### Design decisions

| # | Decision | Status |
|---|---|---|
| D1 | No separate approval; staff emailed on advisor onboarding, except funds | Decided by the user |
| D2 | Fund flow untouched | Decided by the user |
| D3 | A separate sheet for each kind | Follows from D2 |
| D4 | Subclasses, not branches, for the new last step | Proposed |
| D5 | The last step is always made | Proposed |
| D6 | Staff judged by the record's own rule | Proposed |
| D7 | The investor gets access to the record | **Q2** |
| D8 | KYC email needs the investor's login | Follows an existing rule |
| D9 | Email rule on funds | **Q1** |
| D10 | Stamp interests with their upload | **Q3** |

**D3. A separate sheet for each kind.** *Problem:* the confirmed idea was one template with a different last part, but adding columns to the fund template changes it. *Decision:* a new import type, whose sheet has the fund sheet's stakeholder, user, KYC, advisor and email columns, and the kind's own last columns. *Why:* the fund file is not touched and each sheet shows only columns that apply. *Not chosen:* extra columns on the fund sheet, which would change its sample, help page and column check.

**D4. Subclasses.** *Problem:* the shared engine already carries prospect branches. *Decision:* `ProspectOnboarding` and `ProspectOnboard` inherit the shared steps and replace the last one. *Why:* the fund path cannot reach new code. *Not chosen:* a copy of the whole engine, which would drift; or more branches, which put funds at risk.

**D5. The last step is always made.** *Problem:* fund staff can switch the commitment off. *Decision:* no switch here. *Why:* the user started from this record. For a stakeholder and KYC alone, the stakeholder list's Onboard exists. *Not chosen:* a switch that leads to an investor with no link to the record they started from.

**D6. Staff rule.** *Problem:* `OnboardingTarget.open?` would stop staff adding a late interest, which they can do today. *Decision:* staff follow the rule behind the record's own New button; advisors follow `open?`. *Why:* onboarding should neither widen nor narrow what staff can do. *Not chosen:* one closing rule for both.

**D7. Investor's access.** *Problem:* a fund commitment and an opportunity interest give the investor access; a deal or sale does not. *Decision:* give it for all, silently, using the same access right the firm's other screens make. *Why:* R1. *Not chosen:* leaving it to staff, so the investor could not see what they were entered in.

**D8. KYC email.** *Problem:* an advisor cannot open the KYC before a commitment, so the email would reach nobody if no login is added. *Decision:* for these kinds, "Send the KYC email" asks for the investor's login in step 3. *Why:* a switch that silently sends nothing is worse than a clear message. *Not chosen:* letting advisors open uncommitted KYCs, which is refused by design.

**D10. Upload stamp.** *Problem:* deal investors and buyer interests record their upload; opportunity interests do not. *Decision:* add the column. *Why:* undo must work for interests added to existing stakeholders. *Not chosen:* relying on deleting the stakeholder, which misses those.

### FAQ

- **Why not wait for the other branch to finish?** This builds on it. The list above is what must change there.
- **Is any fund file edited?** Shared files are, only by adding hooks or target-only text. The fund importer, columns, sample and help page are not.

---

## 3. One card per box

### ① Give Onboard

- **Owns:** one permission per advisor per record. **Reads:** the record. **Produces:** an access right made by the record's own firm.
- Reached from the record's Access Rights tab, as `rm_to_advisor` has it. The advisor must already have an advisor login in another firm. Giving and removing are recorded as security events.
- **Worked examples:** H1, E1, X1, X2

### ② Way in

- **Owns:** the buttons. **Reads:** permissions and whether the record is open. **Produces:** a link naming one record.

| Record | Staff button goes beside | File |
|---|---|---|
| Opportunity | New interest | `expression_of_interests/_index` |
| Deal | Add Investor, and New Deal Investor | `deals/_list_view_header`, `deal_investors/_index` |
| Sale | New Interest, for staff only | `interests/_index_header` |

- Same label and icon as funds: **Onboard Stakeholder**, `ti-user-check`.
- **Worked examples:** H2, H3, E2, X3

### ③ Wizard or sheet

- **Owns:** what the person enters. **Produces:** one onboarding for the wizard, one per row for a sheet.
- The upload belongs to the record. The sheet has no column naming a record, so a Fund or Deal column is refused as "Column(s) not recognised".

| Sheet part | Columns |
|---|---|
| Stakeholder | Stakeholder Name\*, Primary Email\*, Category\*, Tags, Import Ref (optional, not in the sample) |
| User | Add User, First Name, Last Name, Email, Country Code, Phone, Notification Topics |
| KYC | Kyc Type, Form Tag, Pan/Tax Id, Investor Signatory Emails |
| Last step: opportunity or deal | Interest Amount\* |
| Last step: sale | Quantity\*, Price (required unless the sale has a fixed price) |
| Advisor | Add Advisor, Advisor Email, First Name, Last Name, Firm, Notification Topics |
| Email | Send Kyc Email, Kyc Email Template |

- \* required. Shared columns are read by the fund columns' own definitions, so a rule changed there reaches both.
- The advisor columns no longer need a commitment here: the advisor is added to the record.
- **Worked examples:** H4, H5, H6, E3, E4, E5, X4, X5, X6

### ④ Permission check

- **Owns:** yes or no. **Reads:** the live permission, never a stored copy.
- Staff: the stakeholder rule they already need, plus the record's own create rule. Adding an advisor as staff still needs a company admin.
- Advisor: Onboard on this record, made by its own firm, and the record still open. For a sheet it is asked for every row.
- **Worked examples:** E1, E6, X1, X2, X3

### ⑤ Create together

- **Owns:** order and undo. **Produces:** stakeholder, login, KYC, advisor. Any failure undoes all of it; emails wait until everything is saved.
- **Worked examples:** H2, X7, X8, X9

### ⑥ Last step

| | Opportunity | Deal | Sale |
|---|---|---|---|
| Made by | `EoiCreate` | `DealInvestorCreate` | `InterestCreate`, without its email step |
| Starts as | Unapproved | The deal's first status | Pending |
| KYC | Linked | On the stakeholder | On the stakeholder |
| Investor's access | Already given by the interest | Added (**Q2**) | Added as Buyer (**Q2**) |
| Limits come from | The opportunity | The deal: one line per investor | The sale: price range or fixed price |

- A deal's own steps are set up as for any new deal investor. Any reminders the firm put on those steps still apply.
- **Worked examples:** H2, H3, H7, E7, X4, X10

### ⑦ Afterwards

- **Owns:** nothing new. Existing visibility rules apply; see [Compared with fund onboarding](#compared-with-fund-onboarding-as-it-works-today).
- **Worked examples:** H8, E8, E9

### FAQ

- **Why is there no Import Ref in the sample?** The fund sheet leaves it out too; it is only for repeat uploads.

---

## 4. Reference

### Class diagram

```mermaid
classDiagram
  class InvestorOnboarding {
    fund form, unchanged rules
  }
  class ProspectOnboarding {
    target
    last step fields
  }
  class InvestorOnboard {
    shared steps
    fund commitment
  }
  class ProspectOnboard {
    last step
    investor access
  }
  class ImportInvestorOnboarding {
    fund sheet, unchanged
  }
  class ImportProspectOnboarding {
    one record per upload
  }
  class ProspectOnboardingColumns
  class OnboardingAuthority
  class OnboardingTarget
  InvestorOnboarding <|-- ProspectOnboarding
  InvestorOnboard <|-- ProspectOnboard
  ImportInvestorOnboarding <|-- ImportProspectOnboarding
  ImportProspectOnboarding --> ProspectOnboardingColumns
  ProspectOnboarding --> OnboardingTarget
  ProspectOnboard --> OnboardingAuthority
```

### Data model and schema changes

| Table | Change | Why |
|---|---|---|
| `expression_of_interests` | Add `import_upload_id` (nullable, indexed) | Marks which upload made it, for undo. `deal_investors` and `interests` have it already (**Q3**) |
| `investment_opportunities`, `deals`, `secondary_sales` | Add `ask_for_kyc` (not null, default false) | [Ask for KYC](#ask-for-kyc) |

Nothing to backfill: old interests stay blank.

### Component contracts

| Component | Takes | Returns |
|---|---|---|
| Wizard page | One of `investment_opportunity_id`, `deal_id`, `secondary_sale_id` | The seven steps; more than one id is refused |
| Upload | Type `ProspectOnboarding`, owner = the record | One result per row: success, with warnings, skipped, or the error |
| `ProspectOnboard` | A form, optionally an upload | The records made, or errors and nothing saved |
| Delete Imported Data | An upload | Removes last-step rows first, then advisor links, KYCs, logins, stakeholders. Staff only, as for funds |

### Notifications

| Event | Who is told | Funds today | These kinds |
|---|---|---|---|
| Onboarded with the KYC email on | The investor's login; the advisor only if they can open the KYC | Email | Same email, same rule |
| Onboarded by an advisor | Firm's staff with the `IO`, `Deal` or `Secondary` tag, else all employees | Nothing for funds | Email and in-app notice; one summary per record for a sheet. `notify_interest` to the investor's sale contacts is still not triggered |
| Onboarded by staff | Firm's staff | Nothing | Nothing |
| Onboard given or removed | Nobody | Nothing | Nothing |
| Investor given access to the record | Nobody | Nothing | Nothing |
| Sheet finished | The uploader | Existing on-screen result | Same |
| Later: interest approved, buyer short-listed | Investor | n/a | Existing emails, unchanged |

No mailer or template changes.

### Transactions, errors and repeats

| Case | Behaviour |
|---|---|
| One part fails | Nothing of that investor is kept |
| Record closes while the form is open | Checked again before saving; refused for an advisor |
| Onboard removed during a sheet | Later rows fail; earlier rows stay |
| Double click on Onboard | The second is refused: the stakeholder already exists |
| Same sheet twice | Rows already in are skipped |

### Architecture and design patterns

| # | Pattern | How it is met |
|---|---|---|
| 1 | Clear boundaries | Everything new sits in the investor onboarding pack |
| 2 | Thin controllers | They authorize and call the engine |
| 3 | One job each | Permission, columns, saving and last step are separate |
| 4 | Reuse | Shared steps, existing create operations, existing screens |
| 5 | Configuration as data | N/A: no new setting |
| 6 | State machines | None added; existing starting states used |
| 7 | Append-only audit | Existing audit of each record; security events for Onboard |
| 8 | Background work | Sheets run in the existing import job |
| 9 | Notifications | None added |
| 10 | UI | Existing markup, no new styles |
| 11 | Queries | Permissions and columns loaded once per upload |
| 12 | AI | N/A: none used |
| 13 | Rollout | Four phases, each usable alone |
| 14 | No speculative code | One subclass, used by three kinds |

| Phase | Delivers |
|---|---|
| 0 | Fund baseline saved; fund differences put back |
| 1 | `rm_to_advisor` wording, alerts and starting status corrected |
| 2 | Wizard for staff on all three |
| 3 | Sheets for both sides, with undo |

### Performance and query budget

| Screen or job | Budget |
|---|---|
| Record page | One extra permission check for the button |
| Onboard LPs | One query per kind plus one for converted opportunities, whatever the number of records |
| Wizard page | As funds today, plus one for the record |
| Sheet | Record, categories and forms read once. Per row: a fixed number of queries, the same as a fund row plus the last step. Onboard is asked again per row on purpose |
| Baseline check | Test only |

### Security

| # | Item | How it is met | Where | Test |
|---|---|---|---|---|
| 1 | Authorization | Every action asks a policy; staff and advisor rules kept apart | Wizard, upload policy | X1, X3 |
| 2 | Tenant isolation | The firm comes from the record, never from the request | ④ | X2, X9 |
| 3 | Mass assignment | Firm, approval, status, upload and advisor link are never accepted | Wizard | X10 |
| 4 | No code from data | The kind comes from a fixed list | `OnboardingTarget` | X3 |
| 5 | Injection | Bound queries; names escaped on every page | All | X6 |
| 6 | Background jobs | Row runs as the uploader; permission re-read per row | Sheet | E6 |
| 7 | Files | Existing upload checks, `.xlsx` only | Upload | X5 |
| 8 | AI | N/A: none used | | |
| 9 | Tokens and links | The "created" message uses a signed id, readable only by the person who submitted | Onboard LPs | E8 |
| 10 | Cost | Existing limits; one job per sheet | Upload | E5 |
| 11 | Audit | Existing audits; no tax id in logs | All | H1 |
| 12 | Verification | Brakeman clean; scenarios for another firm's user and direct requests | Tests | X1 to X3 |
| 13 | Stored paths | N/A: none saved | | |
| 14 | File names from data | N/A: the sheet names no files | | |
| 15 | Hosts and URLs | Links made by the app only | All | H2 |
| 16 | Enforced at the endpoint | A hidden button is also refused by address and by upload | ④ | X1, X3 |
| 17 | Impersonation | Existing rules; the support person is recorded | Upload | Existing |
| 18 | Second person on money | No payment or approval is made here | ⑥ | H2 |
| 19 | Verification flags | Approved, short-listed and verified are never set | ⑥ | X10 |
| 20 | Security events | Onboard given and removed, naming the record | ① | H1 |
| 21 | Personal data | Advisors are not told who owns an email or tax id | ③ | X8, X9 |
| 22 | Emails with access | Only the existing KYC email | ⑤ | E9 |
| 23 | Front end | Text only; no new script source | Wizard | X6 |
| 24 | Inbound and switch-on | N/A: no inbound channel and no flag | | |

### Worked examples

**Shared setup.** Alpha Capital: opportunity *Lotus* (smallest ₹10,00,000, raise ₹5 crore, last date 31 Mar 2027), deal *Cedar* (statuses Active, Pending, Declined), sale *Zenith* (₹900 to ₹1,100 a share), fund *Alpha AIF I*. Meera is staff. Priya advises at Wealthwise.

New scenarios go in `features/funds/commitments/prospect_onboarding.feature` (P), `prospect_onboarding_import.feature` (I) and `fund_onboarding_unchanged.feature` (F). "Spec scenario" is the scenario's name.

**Happy path**

| # | Spec scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| H1 | Onboard given on a deal | Priya has none | Meera gives it on Cedar | Priya sees Cedar only; security event saved | P |
| H2 | Advisor onboards into an opportunity | Onboard on Lotus | Dune, ₹50,00,000 | Everything created; interest unapproved and linked to the KYC; one `IO` notice to staff | P |
| H3 | Staff onboard a buyer | Meera manages Zenith's interests | 1,000 shares at ₹1,000 | Buyer interest pending; staff onboarding, so no alert; lands on the stakeholder | P |
| H4 | Advisor's sheet for a deal | Onboard on Cedar | 3 good rows | 3 deal investors, Active, each advised by Priya | I |
| H5 | Staff's sheet for an opportunity | Meera | 2 rows, one naming an advisor | 2 interests; one with that advisor | I |
| H6 | Delete Imported Data | H5 done | Meera deletes its data | Interests, KYCs and stakeholders gone; others untouched | I |
| H7 | Investor's access | H4 done | Dune's contact signs in | They can open Cedar; no email about it (**Q2**) | P |
| H8 | Funds unchanged | Baseline saved | Fund wizard, sheet, partners page | Pages, sample file, results and emails match | F |

**Edge cases**

| # | Spec scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| E1 | Onboard removed | Priya brought Dune in | Meera removes it | Next attempt refused; Dune still visible to Priya | P |
| E2 | Closed opportunity | Last date passed | Priya and Meera each open it | Priya: "No longer takes interests". Meera can add, unless interests are locked | P |
| E3 | Amount at the limits | Lotus | ₹10,00,000 and ₹5 crore | Both accepted | I |
| E4 | Second interest by sheet | Dune exists | Staff row, both match, new Import Ref | Another KYC and interest; stakeholder unchanged | I |
| E5 | Same sheet twice | H4 done | Uploaded again | All rows skipped | I |
| E6 | Onboard removed mid-sheet | 3 rows, removed after the first | Import continues | 1 created, 2 failed | I |
| E7 | Fixed price | Zenith at ₹1,000 | Sheet without Price | Interest at ₹1,000 | I |
| E8 | Someone else opens the message | Priya's link | Another advisor opens it | No message shown | P |
| E9 | KYC email without a login | Lotus, advisor only | "Send the KYC email" on | Asked to add the investor's login; nothing saved | P |

**Error cases**

| # | Spec scenario | Given | When | Then | Feature |
|---|---|---|---|---|---|
| X1 | No Onboard | Priya has none | Opens, posts and uploads directly | All refused | P |
| X2 | Onboard on another record | Onboard on Lotus and AIF I | Tries Cedar | Refused; nothing created | P |
| X3 | Staff without the record's right | Employee who may not edit Cedar | Opens and posts | Refused; no button | P |
| X4 | Outside the limits | Lotus, Zenith | ₹9,99,999; ₹1,101 a share | Row fails; nothing of it kept | I |
| X5 | Wrong columns | Cedar sheet | A Fund column; no Interest Amount | Upload stopped, column named | I |
| X6 | Unsafe text in a name | Any | Name holds HTML | Shown as text | P |
| X7 | Existing stakeholder in the wizard | Dune exists | Onboarded again | Refused; nothing created | P |
| X8 | Login used elsewhere | Email is Beta Capital's user | Priya adds it as the login | Refused; Beta not named | P |
| X9 | Another company's email | Email is Beta Capital's, a fund company | Wizard and sheet, all three kinds | Refused; Priya has no link to Beta | P, I |
| X10 | Extra fields posted | Lotus | Approved, status or firm added to the request | Ignored | P |
| X11 | Investor already on the deal | Dune on Cedar | Staff row with a new Import Ref | Row fails: "already added to this deal"; no extra KYC | I |

If Q1 is yes, X8 and X9 also run for a fund. Those scenarios are already written in `rm_to_advisor`.

### Testing

- Cucumber only, driving the real screens. One scenario per row above, with its ID in a comment.
- Reuse the steps in `advisor_replaces_rm_steps.rb` and `advisor_onboarding_steps.rb`.
- The existing fund onboarding features run unedited.
- `advisor_prospect_interest.feature` changes where it expects "Pending" or acceptance wording.

### Risks and open questions

| Risk | Answer |
|---|---|
| Shared code changes a fund screen | Baseline comparison in every phase (H8) |
| Firm misses an advisor's new fund entry, as funds send no alert | The user's choice. Opportunities, deals and sales do send one |
| A deal investor starts "Active" though only just introduced | It is what the firm's own sheet does. A deal with its own status list starts at its first one |
| The other branch keeps moving | Re-check the "changes against `rm_to_advisor`" list before starting |

Open: Q1, Q2 and Q3 at the top.

### Post-deploy steps

| Step | Environment | What to do | Why | Done when |
|---|---|---|---|---|
| Move `migrations/*.rb` to `db/migrate` | all | The normal deploy then adds `ask_for_kyc` (and the Q3 column, once written) | No flag, task or message to users is needed; advisors see nothing until a firm gives Onboard | Column present |

### FAQ

- **Can this ship without Q1?** Yes. The three kinds have the rule either way; the answer only decides whether funds get it.
- **Can this ship without Q3?** The wizard can. Opportunity sheets should wait, because undo would be incomplete.

## Decisions (2026-12-29)

- Investor gets access to the deal or sale when added, as for a fund: yes.
- Add `expression_of_interests.import_upload_id` so a sheet's interests can be undone: yes.
- Cross-company email rule for funds: not yet decided.
- Build: not yet approved; waiting for the mocks to be reviewed.

- Onboard LPs help text and the wizard attribute: leave both as `rm_to_advisor` has them; they are NOT put back (overrides the table above).
- 2026-12-29: advisor onboarding into opportunities, deals and sales emails the firm (tags IO, Deal, Secondary, else all employees); funds unchanged. The single-record notices are built; the sheet summary is part of this design.
- 2026-12-29: a KYC is no longer compulsory for opportunities, deals and sales. The firm chooses with [Ask for KYC](#ask-for-kyc), off by default. Funds always create one.
