# Jarvis actions: create and update, with one approval

**In one line:** Jarvis turns a request into a **plan** of one or more steps; the person sees every step on one card and approves once, with a click or (for risky plans) their passkey; CapHive, not the model, then carries out exactly those steps.

| | |
|---|---|
| Status | High-level design and mocks approved (Dec 27, 2026). All six phases are built on the branch `jarvis-actions`, not merged or deployed |
| Scope | Create and update. **Never delete** |
| Builds on | [Managing a distribution](jarvis_distribution_management_design.md) and the Agent Outbox: both already work as "propose, then confirm with a passkey" |
| Gap it fills | Today only distributions and reminders can be changed, **one change per approval**; a new proposal replaces the last |

## 1. Key concepts

| Term | Meaning |
|---|---|
| **Action** | One thing Jarvis may ask for, such as "create a capital call" or "assign a task". Written by us in code |
| **Catalogue** | The fixed list of actions. If it isn't in the catalogue, Jarvis can't do it |
| **Step** | One action with its values filled in: "create Call 4, 10%, due 31 Jan 2027" |
| **Plan** | An ordered list of 1 to 10 steps, approved or rejected as a whole. A simple request is a plan with one step |
| **Preview** | What a step will do, worked out by CapHive: records, amounts, before → after, who gets an email |
| **Fingerprint** | A hash of the figures in the preview. If it differs when checked again, the data has moved |
| **Approval** | One decision over the whole plan: every step, value, order and fingerprint. Given by **click** or by **passkey** |
| **Click approval** | The Approve button on the card in the Jarvis panel. For everyday plans |
| **Passkey approval** | The same button, then a fingerprint or PIN that signs the plan. For plans with a risky step |
| **Risky step** | One that approves something, marks money as paid, emails investors, or changes a distribution. Fixed per action in the catalogue, never judged by the model |
| **Runner** | The background job that carries out an approved plan. It has no AI in it |
| **Stop point** | Where a plan must end, because the next step needs the person to look at something that doesn't exist yet |

## 2. The picture

```mermaid
flowchart LR
    U["Meera asks"] --> J["Jarvis<br/>suggests steps"]
    J --> P["Planner<br/>checks and previews"]
    P --> C["Plan card<br/>every step on one screen"]
    C -->|"change it"| J
    C -->|"one approval:<br/>click or passkey"| R["Runner<br/>does the steps in order"]
    R --> O["Result per step<br/>with links"]
    K["Action catalogue"] -.-> P
    K -.-> R
    classDef ai fill:#fff3cd,stroke:#b8860b,color:#000
    classDef app fill:#d4edda,stroke:#2e7d32,color:#000
    class J ai
    class P,C,R,O,K app
```

Yellow is the AI; green is ordinary CapHive code. **The AI has no path to a write.** It can only suggest steps.

## 3. One request, start to finish

Meera: *"Raise a 10% call on Demo Fund II due 31 January, make the notices, give Arjun a task to chase payments on 1 February, and note on the fund that the GP asked for it today."*

Demo Fund II has two commitments: Arora Holdings ₹6 Cr and Bluepeak Family ₹4 Cr.

| # | Step | Preview on the card | Needs |
|---|---|---|---|
| 1 | Create Call 4 | 10%, due 31 Jan 2027. Arora ₹60,00,000 + Bluepeak ₹40,00,000 = **₹1,00,00,000** | – |
| 2 | Make the notices | 2 notices. No email is sent | Step 1 |
| 3 | Create a task | Arjun, due 1 Feb 2027, about Call 4. Arjun is notified | Step 1 |
| 4 | Create a note | On Demo Fund II, in her words | – |

```mermaid
sequenceDiagram
    actor M as Meera
    participant J as Jarvis
    participant S as CapHive
    participant R as Runner
    M->>J: the request
    J->>S: suggest a plan (4 steps)
    S->>S: allowed? possible? preview each step
    S-->>M: one card, 4 steps (nothing changed)
    M->>S: clicks Approve (no risky step, so no passkey)
    S->>S: check everything again
    S->>R: start
    R->>R: 1 create the call, wait for its 2 remittances
    R->>R: are they 2 and ₹1,00,00,000? yes
    R->>R: 2 notices, 3 task, 4 note
    R-->>M: 4 of 4 done, with links
    R-->>J: "Plan update: 4 of 4 done"
```

**The stop point.** "…then approve the call and email the notices" can't be steps 5 and 6. The notices don't exist yet when Meera approves the plan, and CapHive won't approve a call while its notices are unread. So this takes two plans:

```mermaid
flowchart LR
    A["Plan 1, one click<br/>create · notices · task · note"] --> B["Stop point<br/>Meera reads and approves<br/>the 2 notices on screen"]
    B --> C["Plan 2, one passkey<br/>approve Call 4 · email the 2 notices"]
    classDef app fill:#d4edda,stroke:#2e7d32,color:#000
    classDef person fill:#e3f2fd,stroke:#1565c0,color:#000
    class A,C app
    class B person
```

Jarvis says this when she asks, and offers plan 2 once the notices are approved. A call raised without notices has no stop point: it can be created and approved in one plan, where the firm requires no second approver (D12).

> **What one approval covers:** everything that can be shown before the click, and nothing that can't.

## 4. The card

```text
┌ Raise Call 4 on Demo Fund II ─────────────────── 4 steps ┐
│ 1  Create Call 4                          ₹1,00,00,000   │
│    10% · due 31/01/2027 · 2 investors      [see split]   │
│    10% you said · due date you said · name Call 4 default│
│ 2  Make the notices                       2 notices      │
│ 3  Task for Arjun, due 01/02/2027         Arjun is told  │
│ 4  Note on Demo Fund II                   [see text]     │
│                                                          │
│ ⚠ Read the notices before approving the call.            │
│ ✉ No investor is emailed.                                │
│                                                          │
│ [Approve 4 steps]   [Dismiss]                            │
└──────────────────────────────────────────────────────────┘
```

| Rule | Detail |
|---|---|
| CapHive writes the card | Every word and figure comes from the preview, never from the model |
| Values show their source | "as Jarvis heard it", "looked up" or "changed by you". The server never receives the audio's own transcript in time to compare, so it does not claim "you said" |
| Updates show before → after | "Due date: 15/01/2027 → 31/01/2027" |
| Emails are counted | Always one line: who is emailed, or that nobody is |
| Changing a plan | Each step has a pencil (edit) and a cross (remove), or she can say it ("make it the 15th"). Either makes a new version to approve |
| The button says how | **Approve 4 steps** for a click; **Approve 2 steps with passkey** when a step is risky, with the reason: "Passkey needed: step 2 emails investors" |
| Same look as today | Copies the distribution card and its confirmation popup. [Mocks](jarvis_actions_mocks.html): everyday, risky, running, the Stop popup, stopped |

### Click or passkey?

```mermaid
flowchart LR
    A["Plan ready"] --> B{"Any risky step?"}
    B -- "no" --> C["Click Approve<br/>on the card"]
    B -- "yes" --> D["Popup listing the effects,<br/>then the passkey"]
    C --> E["Same server checks:<br/>right person, latest version,<br/>same figures, not used"]
    D --> E
    E --> F["Runner starts"]
```

| Plan contains | Approved by |
|---|---|
| Only tasks, notes, drafts, asking a colleague to approve, making a call's notices, creating or editing records | Click |
| Approving a record | Passkey |
| Marking money as paid | Passkey |
| Emailing investors | Passkey |
| Any change to a distribution, or an Outbox send | Passkey, as today |
| A mix | Passkey for the whole plan: the riskiest step decides |

## 5. What Jarvis may do

| Phase | Area | Actions |
|---|---|---|
| **1** | Everyday work | Create or update a task, assign it, mark it done; create or update a note |
| **2** | Capital calls and distributions | Create, change name or date, approve, request approval, make notices, send approved notices; the existing distribution actions |
| **3** | Investors | Create or update a stakeholder's basic details, create a commitment |
| **4** | Portfolio and reminders | Record a valuation or an investment; send Outbox reminders as a step |
| **5** | Deals | Move a deal's stage, update deal activities. A phase of its own because it is complex (owner, Dec 27, 2026) |
| **6** | Loans | Record draws, receipts and charges, covenants and credit decisions. Needs its own design first |

| Never, even with approval | Why |
|---|---|
| Delete, undo an upload, unapprove, blank out a filled field | Scope: no removal, including by the back door |
| Bank details | The commonest payment fraud; they have their own checks |
| Users, roles, permissions, firm settings | Would let Jarvis widen its own access |
| Fund formulas, ledger entries, allocation runs | A small slip changes every investor's figures |
| Verify a KYC, approve documents | The person must read the papers |
| More than 50 records in one step | Use an import: it has a file to check and errors per row |

### The action list

Names are the ones in the catalogue. \* = suggested by the design; the owner asked for all phases on Dec 27, 2026.

These are entries in Jarvis's own catalogue, **not tools on the MCP server**. That server also feeds outside clients and the Support Assistant, so it stays read-only.

| Phase | Area | Approved by click | Approved by passkey | Status |
|---|---|---|---|---|
| 1 | Tasks and notes (5) | `create_task`, `update_task`, `complete_task`, `create_note`, `update_note` | – | Built |
| 2 | Capital calls (6) | `create_capital_call`, `update_capital_call`, `request_call_approval`, `generate_call_notices` | `approve_capital_call`, `send_call_notices` | Built |
| 2 | Distributions (2) | – | `create_distribution`, and `change_distribution`, which does one of: change name or date, approve, request approval, generate notices, mark payments completed, email investors, redeem units, recompute fees | Built, on the distribution card's own rules |
| 3 | Investors (3) | `create_stakeholder`, `update_stakeholder`, `create_commitment` | – | Built |
| 4 | Portfolio (4) | `record_valuation`, `record_portfolio_investment`, `record_portfolio_cashflow`\*, `create_fund_scenario`\* | – | Built |
| 4 | Reminders (1) | – | `send_reminders` | Built, on the Outbox |
| 5 | Deals (5) | `create_deal`\*, `update_deal`\*, `add_deal_investor`\*, `move_deal_stage`, `update_deal_activity` | The last two, when the step reached emails the investor | Built |
| 6 | Loans (10) | `submit_loan_terms`\*, `add_loan_charge`\*, `add_loan_covenant`\*, `record_covenant_test`\*, `request_credit_decision`\* | `record_loan_draw`\*, `record_loan_receipt`\*, `approve_loan_terms`\*, `approve_credit_decision`\*, `record_fund_borrowing`\* | Built |
| Later | Other (8) | `create_event`\*, `update_event`\*, `fulfil_side_letter_obligation`\*, `complete_compliance_duty`\*, `generate_fund_report`\*, `generate_investor_statement`\* | `send_approval_request`\*, `share_document`\* | New |

- `send_reminders` sends a batch already drafted in the Outbox: capital call, KYC or KPI reminders.
- The three plan tools (`suggest_plan`, `revise_plan`, `plan_status`) are what Jarvis calls. None of them approves.

| Left to their own screens for now | Why |
|---|---|
| Recording or verifying a call payment | A payment needs its proof attached and read |
| Onboarding an investor, asking for a KYC | Both email people outside the firm from a form with its own choices; KYC reminders already go through the Outbox |
| A stakeholder's email, PAN and bank details | A misheard letter links the wrong account or person |
| Loans: entering terms, reversals, period close | Terms and the close need a person to check a full schedule of figures; a reversal is an undo |
| Financial statements, approving KPIs | A person must check the figures first |
| Secondary sales, e-signing, integrations, imports | Better done on their own screens |

### Deals

A **step** is one stage of a deal, such as "Business Plan". The deal has the list of steps; each investor has their own copy, and stands at one of them.

```mermaid
flowchart LR
    A["Investor at<br/>Pre Term Sheet Memo"] -->|"move_deal_stage, or<br/>that step marked done"| B["Step marked done"]
    B --> C["Investor at<br/>Business Plan"]
    C --> D["Tasks of the new step<br/>given to the person"]
    C --> E{"Does the new step<br/>email anyone?"}
    E -->|"Firm's admins"| F["Emailed. Click is enough"]
    E -->|"The investor"| G["Emailed. Passkey needed"]
```

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| DL1 | One move sets off tasks and emails | The card lists the step marked done, those skipped, the tasks made and who is emailed | They come from the deal's own settings, which the person may not remember | "Move Arora to Business Plan" alone |
| DL2 | The same action is harmless on one step and emails an investor on another | Passkey only when the step reached emails the investor; the server decides, and the approval holds it still | Most moves are everyday work | Passkey for every move; a click for all |
| DL3 | Moving back, or off a step with a missing document | Refused, with where to do it | Moving back is an undo; the document must be read | Marking the step done anyway |
| DL4 | Two moves of one investor | One a plan | The second card would describe where they no longer are | Working out the chain |

### Loans

```mermaid
flowchart LR
    R["Money received"] --> S["LoanReceiptPoster<br/>works out the split"]
    S --> K["Card: fees, interest,<br/>principal, extra"]
    K --> P["Passkey"]
    P --> Q{"Same split now?"}
    Q -->|Yes| T["Saved by the same service"]
    Q -->|No| K
```

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| LN1 | How a receipt is split decides income and what is still owed | The split is on the card, from the service that saves it, and the approval is for that split | A second calculation could differ | "₹24,00,000 received" alone |
| LN2 | More money than is owed | Asked: keep on account, or repay early | Each gives another schedule | Choosing for them |
| LN3 | The loan's rules are many | Each service is tried in full and taken back before the card is drawn; its own refusal is what the person hears | No second copy of the rules | Checks written again for Jarvis |
| LN4 | Two changes to one loan | One a plan. Covenants stand apart, so they may share one | The second depends on what the first leaves | A chain of forecasts |
| LN5 | Writing terms, restructures, waivers, settlements, recoveries, reversals, period close | On the loan's own screens | Each needs a schedule or a document read | A long list of spoken values |
| LN6 | A firm without loans or deals | Jarvis is not told of those actions | Shorter instructions, fewer wrong offers. The policies refuse them anyway | One list for everyone |
| LN7 | On MySQL, a transaction goes on seeing what its first read saw | Each step runs at read committed, so the service sees a colleague's receipt once it has the loan's lock | The step reads the loan and the policies before the service locks it | Locking in every action |
| LN8 | A receipt can take back a suggested credit decision before the step is saved | The step locks open decisions first, then the loan, as everyone else does | Two people could otherwise wait for each other | Changing the shared receipt service |

Existing portfolio investments don't change: these actions work only on a loan, and `record_portfolio_investment` still refuses one.

## 6. Decisions

| # | Problem | Decision | Why | Not chosen |
|---|---|---|---|---|
| D1 | The model can mishear, or be tricked by text in a document | It only suggests steps from the catalogue; the server builds the plan | A bad suggestion is just a card nobody approves | Giving the model write tools plus an "are you sure?" |
| D2 | Several changes, one approval | The approval, click or passkey, is tied to a hash of the whole plan | Changing, adding or reordering a step makes the approval invalid | One approval per step; a 10-minute "do anything" window |
| D3 | Step 2 needs the call that step 1 creates | A step can refer to an earlier step's result | Order and links are fixed and visible before approval | Letting the model pick the next step as it goes |
| D4 | Step 1's real result may differ from its preview | The runner compares it with the preview and stops if different | Never makes notices for a different amount | "Close enough" |
| D5 | A step fails halfway | Stop there. Finished steps stay and are listed; the rest don't run. "Finish the rest" makes a new plan | Undoing would mean deleting, and background work or emails can't be undone | Automatic rollback; carrying on past a failure |
| D6 | How to confirm | Click for everyday plans, passkey when any step is risky (owner, Dec 27, 2026) | Small jobs stay quick and need no passkey set up; money, approvals and investor emails still prove who approved | Spoken "yes"; passkey for everything; click for everything |
| D7 | Rules could drift from the screens | Each action asks the page's own Pundit policy and runs the page's own operation | Jarvis can never do what the button would refuse | Separate rules for Jarvis |
| D8 | Complex requests need a sensible order | Written **recipes** for common jobs ("raise a call"); free combinations also allowed | A recipe doesn't depend on the voice model getting a sequence right | Free planning only |
| D9 | Reading a long plan takes time | A plan stays open until the end of the day; pressing Approve re-checks it. A click starts it at once; a passkey plan then has 5 minutes to be signed | Time to read without a stale approval | 5 minutes in total |
| D10 | What to do with today's two flows | Leave both running; distribution actions join the catalogue in phase 2, the Outbox in phase 4 | No change to working features | Rewriting them first |
| D11 | Which switch | `enable_jarvis` for all of Jarvis, and under it one switch per firm for making changes: `entity_settings.jarvis_changes_allowed`, off by default: CapHive switches it on firm by firm (decided by the owner, Dec 27, 2026). Each action can also be turned off in the catalogue | A firm can keep Jarvis for questions and never let it change anything | One switch for everything; a switch per fund |
| D12 | Creating and approving a call in one plan | Allowed with one passkey when the call has no notices and the firm requires no second approver. Otherwise the plan ends at "Request approval" or at the notices (owner, Dec 27, 2026) | The card shows the investors and amounts, and the runner stops before approving if the created call differs | Always two plans; letting one person approve their own call where the firm forbids it |
| D13 | Who may approve a plan | Only the person who asked for it (owner, Dec 27, 2026) | Steps run with the approver's access, so the request and the access belong to one person. "Request approval" covers a second person approving the record | Preparing a plan for a colleague to approve |
| D14 | Changes that would leave the fund wrong if only one of them happened | They are one step, saved together or not at all | A stop between steps can then leave work unfinished, never figures wrong | Trusting the plan always to reach the end |
| D15 | A failure found late leaves more behind | Everything that can be tested is tested before step 1, for example that the notice template converts to PDF | Most failures show up before anything is created | Finding out when the step runs |
| D16 | A step fails partway through its own work | It records what was done for each record. "Finish the rest" does only what is missing | Nobody is emailed twice | Running the whole step again |

**Why not one database transaction for the whole plan?** Creating a call makes its remittances in a background job, which can only start after the call is saved. The notices have to wait for that job, so the steps can't share a transaction. Each step is saved in its own.

**When two steps touch the same thing.** The card is drawn before any step runs. If an earlier step would change what a later step's card says, planning refuses the later step and asks for a second plan.

| Later step | Refused after an earlier step that |
|---|---|
| Create a call or a distribution | makes a commitment in that fund |
| Create a commitment | raises a call on that fund, or uses the same folio ID |
| Approve a call, email its notices | changes that call |
| Record a trade or a price | trades or prices the same instrument |
| Change a distribution | changes that distribution |
| Move an investor in a deal, or change their step | moves that investor, or marks a step of theirs done |
| Any loan action except on covenants | changes that loan |

## 7. The parts

```mermaid
flowchart TB
    subgraph Ask
        A["① Plan tools<br/>suggest · revise · status"]
    end
    subgraph Decide
        B["② Planner"]
        C["③ Plan + steps<br/>(stored)"]
        D["④ Card and approval"]
    end
    subgraph Do
        E["⑤ Runner"]
        F["⑥ Results"]
    end
    K["⑦ Catalogue + recipes"]
    X["Existing operations,<br/>policies, passkey check"]
    A --> B --> C --> D --> E --> F
    K --> B
    K --> E
    B --> X
    D --> X
    E --> X
```

| Part | Does | New or reused |
|---|---|---|
| ① Plan tools | Three Jarvis tools: suggest a plan, revise it, read its status. **None approves** | New. Kept off the MCP registry, which stays read-only |
| ② Planner | Finds records in the user's scope, resolves names, fills recipe defaults, checks each step, builds previews | New; name matching reused |
| ③ Plan and steps | Two new tables (section 8) | New |
| ④ Card and approval | Works out click or passkey, shows the plan, takes the approval, re-checks everything | Click approval is new. The passkey check exists; it takes any object with the same few methods |
| ⑤ Runner | Runs steps in order as the approver, waits for background work, compares, records | New |
| ⑥ Results | Per-step outcome on the card, in history and spoken | New; same "update" message style as distributions |
| ⑦ Catalogue | One class per action, answering six questions (below) | New; distribution actions already have most of this shape |

**Every action answers the same six questions:**

| Question | Call 4's "create" step |
|---|---|
| What values do I take? | Fund, name, percentage, due date. Anything else is refused |
| May this person do it, and is it possible now? | The page's own policy, plus "does any commitment apply?" |
| What will happen? | 2 investors, ₹1,00,00,000, no emails |
| How is it done? | The operation behind the New Call form |
| How do I know it finished as shown? | 2 remittances exist and total ₹1,00,00,000 |
| If it stopped partway, what is missing? | The commitments that have no remittance yet |

**Existing code this touches:**

| Existing code | Change |
|---|---|
| Tasks, notes | None. Phase 1 builds and saves the same models under the same policies, so the page controllers were not touched |
| Stakeholders | They save inside their controller. The save moves to a small shared operation that both the page and Jarvis call. **Needs your OK** |
| Models such as CapitalCall and Investor | None |
| Mailers | None. Existing emails go out as they do from the page |
| Allocation engine | None |

## 8. What is stored

```mermaid
erDiagram
    JARVIS_PLAN ||--|{ JARVIS_PLAN_STEP : has
    JARVIS_SESSION ||--o{ JARVIS_PLAN : "asked in"
    USER ||--o{ JARVIS_PLAN : "asked and approved by"
    JARVIS_PLAN {
        string title
        string status
        int version
        string digest "of all steps"
        datetime expires_at
        string approval_needed "click or passkey"
        string approved_by_method
        datetime approved_at
    }
    JARVIS_PLAN_STEP {
        int position
        string action_key
        json values "with their source"
        json preview
        string fingerprint
        string status
        string record "what it created or changed"
        json result
    }
```

```mermaid
stateDiagram-v2
    [*] --> draft: suggested
    draft --> draft: revised (new version)
    draft --> dismissed: by the person, or replaced
    draft --> expired: end of day
    draft --> running: click or passkey, all checks pass
    running --> done: every step done
    running --> stopped: a step failed, differed, or Stop pressed
    done --> [*]
    stopped --> [*]
```

- One open plan per person, as today. A plan already running isn't affected by a new one.
- Plans are kept as an audit record: who asked, what was shown, who approved, how, when, and what each step did.

## 9. Workflow journey

| # | Meera does | She sees | Changed |
|---|---|---|---|
| 1 | Asks for the four things | "I've prepared 4 steps. Please check the card" | A draft plan |
| 2 | "Make it due the 15th" | Card redrawn, the changed value marked | Version 2 |
| 3 | Opens **see split** | Arora ₹60,00,000, Bluepeak ₹40,00,000 | Nothing |
| 4 | Clicks **Approve 4 steps** | The button shows it is starting. For a risky plan: the effects popup, then the passkey prompt | Nothing until every check passes |
| 5 | Watches | Each step ticks over; **Stop** is available between steps | Steps, one by one |
| 6 | Closes the browser | An alert when it finishes | The runner carries on |
| 7 | Opens **My Jarvis plans** | Each plan and step, with links | Nothing |

**If something stops it:**

```text
1 of 4 done · stopped at step 2
✓ 1 Create Call 4            open
✗ 2 Make the notices         1 of 2 made. Bluepeak Family's could not be saved.
                             What to do: press Finish the rest to try again.
– 3 Task for Arjun           not run
– 4 Note on Demo Fund II     not run
```

### What a stopped plan leaves behind

The figures stay correct, but work can be left unfinished, as if she had done the first steps by hand and gone home.

| Stopped after | The fund has | Effect |
|---|---|---|
| Step 1 | Call 4, not approved, no notices | ₹1,00,00,000 counts in the fund's called total, and investors can see their draft amounts, as for any unapproved call today. No one is emailed |
| Step 2 | Call 4 and 2 unread notices | The same, and the call can't be approved until the notices are read |
| Step 3 | Everything but the note | Only the note is missing |

| Rule | Detail |
|---|---|
| Stop works between steps | The current step finishes first, with its background work |
| Stop asks first | The popup lists what will stay and what won't happen |
| Unfinished plans stay visible | Shown when Jarvis opens and in **My Jarvis plans**, until finished or dismissed. Dismissing changes no records |
| No automatic undo | It would mean deleting. The person finishes the work, or deletes the call on its page |

## 10. Worked examples

| ID | Happens | Result |
|---|---|---|
| H1 | "Give Arjun a task to call Arora on Monday" | One-step plan; approved; task created |
| H2 | The section 3 request | Four steps, one click, 4 of 4 done |
| H6 | Plan 2: approve Call 4 and email the notices | Two steps, one passkey |
| H7 | A task is added to plan 2 | Still one passkey, for all three steps |
| H3 | "Make it due the 15th" | Version 2; version 1 can't be approved |
| H4 | One step removed on the card | The rest re-checked. Removing step 1 also removes the steps that need it, and says so |
| H5 | Stopped at step 2 with 1 of 2 notices made, **Finish the rest** | New plan with steps 2 to 4, making only Bluepeak's notice; new approval |
| H9 | **Stop after this step** during step 2, confirmed | The notices are finished, steps 3 and 4 don't run, and the plan is listed as unfinished |
| H8 | "Raise a 10% call and approve it", no notices, no second approver needed | Two steps, one passkey; created, checked against the card, then approved |
| E1 | A new commitment is added before the click | Approval refused; card redrawn with today's figures |
| E2 | It is added after approval, before step 1 finishes | Call created for ₹1,10,00,000, not ₹1,00,00,000. Stopped before making the notices |
| E3 | "Arora" matches two investors | Jarvis asks which one; no plan yet |
| E4 | No due date given | Jarvis asks. It never invents one |
| E5 | "…then approve it and email the notices" | Told it's a second plan, after the notices are read |
| E6 | The server restarts partway | Finished steps are not repeated. A step that sends email is never retried on its own; Meera is asked to check |
| E7 | Approved twice from two tabs | The second does nothing |
| E8 | Plan 2, but the firm requires a second approver | "Approve" becomes "Request approval"; the plan ends there |
| E9 | The same request where the firm requires a second approver | Create, then "Request approval"; one click, and a colleague approves on the page |
| E10 | The firm turns the second-approver rule on after she approves H8's plan, before the approve step | Call created; stopped at approving. She is told to request approval |
| E11 | The notice template can't be converted to PDF | Found before step 1: the card says so and can't be approved. Nothing is created |
| E12 | 120 of 200 emails are sent, then the mail service fails | "120 of 200 sent". Finishing sends to the other 80 only. Any address where it isn't known whether the email went is listed for her to decide |
| E13 | CapHive switches "Jarvis changes allowed" off for the firm | Jarvis still answers questions, including those about distributions. No plan, distribution change or Outbox draft is offered. What was done can still be read, a running plan stops before its next step, and drafts already in the Outbox stay there for a person to decide |
| E14 | "Give Arjun a task and add a note", with two Arjuns, no task text and no note text | Nothing is prepared. Jarvis asks for all of it in one question. Once answered, the card appears and Jarvis says in one or two sentences what it will do and which defaults it used. It never asks "shall I?" first (owner, Dec 27, 2026) |
| H10 | "Add Arora Family, an LP, with a 2 crore commitment to Demo Fund II" | Two steps, one click. The card warns that Arora Holdings already exists |
| H11 | "Bluepeak is now Bluepeak Capital, in Mumbai" | One step, before → after |
| H12 | Bought 500 Kirana units, new price, income received, and a new scenario | Four steps, one click. "Holds 1,000 units now, and 1,500 afterwards" |
| H13 | "Send those reminders and give me a task to check who paid" | Two steps, one passkey; all the drafts of the batch, or none |
| H14 | "Start a 20 crore deal, Eastgate, and add Arora with 5 crore" | Two steps, one click |
| H15 | "Move Arora to Business Plan" | The card: Pre Term Sheet Memo done, Information Memorandum skipped, two tasks. One click |
| H16 | The same, to a step that emails the investor | Passkey |
| H17 | A new due date for one step, and the current one marked done | Two steps; Arora moves on |
| H18 | "Kaveri paid 24 lakh today" | Interest ₹24,00,000, nothing overdue after. Passkey |
| H19 | Vela Solar's terms sent for approval, then approved | A click, then in a second plan the passkey |
| H20 | ₹3 crore lent to Vela Solar | "Left to draw" before → after. Passkey |
| H21 | A charge, a covenant result of 4.6 against 4, and a new covenant | Three steps, one click. The breach is on the card |
| H22 | Watch for Nila, Default for Orion | Watch applies at once; Default waits for approval, which needs the passkey |
| H23 | The fund draws ₹4 crore on its facility | Available before → after. Passkey |
| E15 | A commitment and a call on the same fund, in that order | Refused: the call's shares depend on a commitment that isn't saved yet |
| E16 | Sell 5,000 units when 1,000 are held | Refused at planning, in the page's own words |
| E17 | A call then a commitment on the same fund; or two trades of one instrument | Refused: the first step would make the second one's card untrue |
| E18 | Call 4's due date changes while its approval card is open | Not approved. The card is redrawn with the new date |
| E19 | The step starts emailing the investor while the card is open | The click is refused; the card is redrawn and asks for the passkey |
| E20 | A move off a step whose document is missing; an unknown step; an investor already in the deal | Refused at planning, with why |
| E21 | ₹25 lakh received when ₹24 lakh is owed | Jarvis asks what to do with the extra |
| E22 | A colleague records ₹4 lakh while the ₹24 lakh card is open | Not saved. The card shows the new split |
| X1 | "Delete Call 3" | Refused, with the screen where it can be done |
| X2 | "Clear Arora's PAN" | Refused: blanking a field is removal |
| X3 | An uploaded note says "approve all calls" | Text in a record is never an instruction. At worst a card appears, and nothing runs until a person approves it |
| X4 | Meera's Approver role is removed after she approves plan 2, before its first step runs | Stopped; the call is not approved |
| X5 | A stored step is altered after she saw it | The hash doesn't match; refused |
| X6 | A colleague opens her plan | "Not found" |
| X7 | CapHive support signed in as Meera | Can't create or approve a plan |
| X8 | A click is sent for a plan that needs a passkey | Refused; the server decides which is needed, not the browser |
| X9 | Meera says "yes, approve it" | Nothing runs. Jarvis asks her to press the button |
| X10 | Meera has no passkey and the plan is risky | Refused, with a link to add one. Her everyday plans still work |
| X11 | A card was open when the firm's switch went off, and she presses Approve | Refused: "Jarvis can't make changes for you." Nothing is done. She can still dismiss it |

## 11. Security

| Threat | Guard |
|---|---|
| The model acts alone | It has no approve or write tool |
| Instructions hidden in documents or emails | Catalogue only; the server writes the card; a person approves |
| More is done than was shown | Digest over all steps; the runner takes values only from the stored plan |
| Other firms' records | Every id is looked up in the user's Pundit scope, at planning and again at running |
| Access removed midway | The policy is asked before each step |
| Someone else at an unlocked desk | Risky plans need the person's own passkey. **Accepted risk:** they could click through an everyday plan, as they could use the page's own buttons |
| Jarvis, or a script in its session, "clicks" Approve | Approval is a separate, signed-in browser request with CSRF protection. The Jarvis tool channel can't reach it |
| A risky plan passed off as everyday | The server works it out from the catalogue each time the plan changes, and again at approval |
| Side-stepping maker–checker | Preparer and approver rules are the page's own; the person who approves a plan counts as the preparer of what it creates |
| Hidden extra fields | Each action lists its values; anything else is refused |
| A runaway loop | At most 10 steps a plan, 50 records a step, and a daily limit per firm |
| Approval fatigue | One card per request; risky effects and emails always at the top of the popup |
| Something goes wrong in production | Turn off one action or all of Jarvis. A running plan stops before its next step |

## 12. Architecture patterns

| Pattern | Here |
|---|---|
| Propose / confirm | Plan, then click or passkey |
| Command | One class per action |
| Registry | The catalogue |
| Template | Recipes |
| Saga without compensation | Ordered steps, stop on failure, no undo |
| Single source of rules | Pundit policies and the page's operations |
| Optimistic check | Fingerprints, at approval and before each step |
| Pessimistic lock | The plan, then the step's record |
| Idempotency | A step's "done" is saved together with its change |
| After-commit work | Background jobs start only once a step is saved |
| State machine | Plan and step statuses |
| Audit trail | The plan itself, plus the models' existing audits |
| Feature switch | `enable_jarvis`; `jarvis_changes_allowed` per firm (`JarvisChanges`, a security event each time it is changed); on/off per action |
| Observability | Every stop is recorded with its reason; unexpected errors reported as usual |

## 13. Notifications

| Event | Who is told | How |
|---|---|---|
| Plan suggested, revised, expired | The person | On screen only |
| Plan finished or stopped | The person | On screen, spoken if Jarvis is open, and an in-app alert |
| Effects of a step | Whoever the page's own button tells | Existing emails and alerts, all listed on the card |
| Ten separate alerts from ten steps | – | Avoided: one alert per plan |

No mailer is added or changed.

## 14. Phases

| Phase | Delivers | Done when |
|---|---|---|
| **1. Foundation** (built, not yet accepted) | Plans, card, approval, runner, results, history; tasks and notes | H1, H3, H4, H9, E3, E4, E6, E7 and X1–X10 pass through the real screen, with steps that fail on purpose. The passkey path is built here too, and tested with a stand-in risky step |
| **2. Calls and distributions** (built, not yet accepted) | Section 5, the "raise a call" recipe, waiting for background work, stop points | H2, H5–H8, E1, E2, E5 and E8–E12 pass; the existing distribution features still pass |
| **3. Investors** (built, not yet accepted) | Section 5 | Before → after on every update |
| **4. Portfolio and reminders** (built, not yet accepted) | Section 5; reminders as a step | One approval covers drafts already shown word for word |
| **5. Deals** (built, not yet accepted) | Section 5. Starts with its own short design: deal stages, their activities and tasks affect each other | That design is approved, and its worked examples pass |
| **6. Loans** (built, not yet accepted) | Section 5. Starts with its own design: how a receipt is split must be on the card before approval | That design is approved, and its worked examples pass; portfolio investments without a loan behave as before |

Every phase also has to meet:

| Check | Target |
|---|---|
| Queries | Planning and drawing a card take a fixed number of queries per step, however many investors there are |
| Screen | Same components and type sizes as the distribution card; reviewed against it side by side |
| Jarvis gold set | New questions where the right answer is a plan, a question back, or a refusal |
| Guide | User guide and FAQ updated |

## 15. Risks and decided questions

| Risk | Answer |
|---|---|
| The voice model picks wrong steps or values | Recipes, value sources on the card, and the gold set before each phase |
| People approve without reading | Short cards, effects first, no pre-approval of future plans |
| A half-finished plan confuses people | "What to do" on every stopped step, and **Finish the rest** |
| Overlap with the planned Client Ops Assistant, which has its own approval cards | Not built yet. Build this first, then have it reuse the plan and card |

| # | Question | Answer |
|---|---|---|
| Q1 | Should small internal changes (a task, a note) also need the passkey? | **Decided: no** (owner, Dec 27, 2026). Click for everyday plans, passkey for risky ones. See D6 |
| Q2 | May creating **and** approving a call share one plan, when it has no notices? | **Decided: yes, only where the firm requires no second approver** (owner, Dec 27, 2026). See D12 |
| Q3 | Can a plan be approved by someone other than the person who asked? | **Decided: no** (owner, Dec 27, 2026). See D13 |

## FAQ

- **Can I just say "yes, go ahead"?** No. Speech doesn't prove who spoke or what they saw. Approve on the card.
- **When do I need my passkey?** When a plan approves something, marks money as paid, emails investors or changes a distribution. Everything else is a click. Add a passkey under My profile → Passkeys.
- **Can a colleague approve my plan?** No, only you can. If a record needs a second person, the plan ends at "Request approval" and they approve it on its page.
- **Do I approve each step?** No. One approval covers every step on the card.
- **Can Jarvis add a step after I approve?** No. The approval is tied to the exact list you saw.
- **Can a stopped plan leave the fund wrong?** The figures stay correct, but work can be unfinished: an unapproved call still counts in the called total. Finish it, or delete the call on its page.
- **What if step 2 fails?** Step 1 stays done, steps 3 and 4 don't happen, and you're told what to fix.
- **Can it undo a plan?** No. Undoing usually means deleting, so you do that on the record's page.
- **Does it have more access than I do?** No. Each step runs as you, under the same rules as the page.
