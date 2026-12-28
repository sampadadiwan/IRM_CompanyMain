# Compliance Monitoring User Guide

Compliance Monitoring checks each of your funds every night against rule packs — CapHive's regulator packs (such as SEBI — AIF) and your own fund-agreement rules — and keeps a register of breaches, duties and document facts that people work to closure.

> **Where to find it:** Company menu (house icon, top right) → [**Compliance**](/compliance). Each fund also has a **Compliance** tab on its page. You need the **Compliance** permission on your user and your firm; editing needs **Compliance Edit** (or company admin) and approving needs **Compliance Approve** (or company admin).

## Key concepts

```mermaid
flowchart TB
    subgraph LIB["The rules"]
        P["Pack<br/>e.g. SEBI — AIF"] --> V["Version<br/>v1, v1.1 …"]
        V --> CK["Checks<br/>computed from data"]
        V --> DU["Duties<br/>done by a person"]
    end
    subgraph FUND["One fund"]
        AT["Pack attached<br/>with a classification"]
    end
    V --> AT
    AT --> RUN["Nightly run 02:00"]
    RUN --> RES["Result per check"]
    RES -- "failing" --> RI["Register item<br/>one per breach episode"]
    RI --> RQ["Request<br/>maker asks, checker approves"]
    DOC["Document"] --> RD["Facts read by AI<br/>a person confirms"]
    RD -- "confirmed only" --> RUN
```

| Concept | What it means for you | Example |
|---|---|---|
| Pack | A set of rules from one source, attached to funds | "SEBI — AIF" from CapHive; "Horizon — fund agreement", your own |
| Locked pack | A CapHive regulator pack: you use it as published; per fund you may only make a limit stricter | 25% → 20% for one fund is allowed; 30% is refused |
| Version | A dated edition of a pack; the old one stays readable | SEBI v1 today, v1.1 from its effective date |
| Classification | Which part of a pack applies to a fund | "Category II" → 25% concentration limit |
| Input | Something the packs need that CapHive cannot guess; mapped once for your firm | "Sponsor/manager" = investors in category "Sponsor" |
| Check | One rule tested from your data every night | Largest company ≤ 25% of investable funds |
| Result | What a check found on one night, with the arithmetic | ₹72.00 cr ÷ ₹270.00 cr = 26.67% > 25% — Breach |
| Register item | One breach from the night it starts to the night it clears — not one per night | "Concentration — open since 5 Nov, fix by 5 Dec" |
| Explained | A breach an approver accepted until a review date. It isn't fixed, but it no longer counts as open or overdue | "Minimum investment — accepted for Kavya Rao until 27/03/2027" |
| Room left | How far a figure is from its limit | "₹2.50 cr left" or "₹4.50 cr over" |
| Close to limit | The check passes, but 90% or more of a maximum is used | 24.07% of a 25% limit |
| Maker–checker | A change that weakens monitoring needs two people: one asks, another approves | Meera asks to explain a breach; Rahul approves |
| Duty | Something a person must do and prove, which data cannot show | "Quarterly SEBI report filed", due 15 days after the quarter |
| Fact | A value the AI read from a document; it counts only after a person confirms it | "Amount approved ₹15.00 cr (page 2)" |

**The four results of a check**

| Result | Means |
|---|---|
| Pass | Within the limit |
| Breach | Outside the limit — a register item opens |
| Needs review | A person must look; never counted as a pass |
| Could not check | Something is missing (an input, a rate, a date) — the result names it; never a pass |

## The screens

| Screen | How to get there | What you do there |
|---|---|---|
| Compliance home | [**Compliance**](/compliance) | Work down **Needs you**; see every fund, its packs and open items; cards for breaches, close to limit, needs review, overdue items and stale runs |
| Approvals | [**Compliance → Approvals**](/compliance/requests) | Every request that needs a second person; **Review** shows what will change, then **Approve** or **Reject** |
| Fund dashboard | A fund's **Compliance** tab, or **View** on the home page | The latest result of every check with its **Room left**, one tab per pack; **Run now**; **Preview** an upcoming version |
| Result | Click a check on the fund dashboard | **About this check**, then **How we checked**: the verdict, each step with its source, what gets it back within the limit, the records that fail, and the setup used that day |
| Register | [**Compliance → Register**](/compliance/register) | Open, Explained, Closed and All tabs; **Filter**, search, **Download**; open an item |
| Register item | **View** on a register row | **What's next**, **Who fails** with a button to each record, **About this check**, **How we checked**, **Assign**, **Request explanation**, **Approve explanation** / **Reject explanation**; **Actions** → Request override, Disable check |
| Duties | [**Compliance → Duties**](/compliance/duties) | **Filter**, search; **Mark done** with a note and evidence |
| Facts to confirm | [**Compliance → Facts to confirm**](/compliance/facts) | Open a document, check each fact against its quote and page, correct it, **Confirm facts** |
| Fund packs | Compliance home — the funds grid | Which pack each fund carries, its classification, version and latest results; **Attach** on every row |
| Rule library | Compliance home → **Manage → Rule library** | Packs and their versions; **New entity pack**; a version's **Checks**, **Duties**, **Definition** and **Publish** tabs; **Describe in words** |
| Setup | Compliance home → **Manage → Setup** | Inputs, monitoring on/off, owner, AI drafting and AI document reading switches |

Every compliance page has the same **section bar** (Home · Register · Approvals · Duties · Facts to confirm · Packs · Setup, with counts; **Approvals** shows only to people who can ask for a change or approve one), an **i** beside the title that says what the page is for, and a **What's next** box with up to three things you can do now. The sections below match those pages.

Help on the screens:

| Help | What it gives you |
|---|---|
| **Key concepts**, on Compliance home and on a fund's **Compliance** tab | Three slides on how packs, checks, results and breaches fit together. Rest the mouse on an **ⓘ** for more |
| **What do these mean?**, above a list | Each result or status, what it means and what to do |
| The **i** beside a heading, card or field | One sentence about it. On a phone, tap it |
| The popup before a button acts | What will happen, and what will not. **Cancel** changes nothing |

## Compliance home

**Needs you** comes first: at most eight rows of work waiting for you, most urgent first, each with one button. A row leaves by itself when the work is done.

| Row | Who sees it |
|---|---|
| **Overdue** breach | The person it is assigned to, the compliance owner and approvers |
| **Reopened**, **Yours** or **Unassigned** breach | The person it is assigned to; unassigned ones go to everyone with **Compliance Edit** |
| Requests waiting for a decision | People who can decide them |
| **Stopped** check | Everyone with **Compliance Edit** |
| Duty overdue, or due in 7 days | Its owner |
| Facts to confirm | Everyone with **Compliance Edit** |

Below it, the funds grid lists every fund you can see with its packs and open items. The cards count breaches, checks close to their limit, items needing review, overdue items and stale runs. A grey line under the intro says which run the results come from ("Results from the 02:00 IST run on 06/11/2026 · next run 07/11/2026 02:00 IST"); it turns amber when the last successful run is more than 26 hours old.

## Getting started

Until your setup is complete, Compliance home shows **Getting started** — eight steps, each ticked off from your own data:

| # | Step | Done when |
|---|---|---|
| 1 | Owner and approvers | A compliance owner is chosen and at least one person can approve |
| 2 | Attach packs | At least one fund carries a rule pack |
| 3 | Map inputs | Every input the attached checks read is mapped (otherwise those checks show Could not check) |
| 4 | Reference lists | Every list a check compares documents with has names (or "Not needed for your packs") |
| 5 | First run | A run has succeeded — **Run now** gives you results today instead of after 02:00 |
| 6 | Digest recipients | At least one user carries the Compliance notification tag |
| 7 | Monitoring on | Monitoring is switched on in Setup |
| 8 | Open items owned | Every open register item is assigned, explained or waiting for approval |

The first step not done shows **What's needed now**, why it matters and a button that takes you there. A step reopens by itself if your setup changes — for example when a new pack needs an input you have not mapped. When all eight are done the panel folds to **Setup complete · Show steps**.

## Your first week

1. Day 1 — Setup: choose the owner, attach SEBI — AIF to your funds, map the inputs, then press **Run now** on one fund.
2. Day 1 — Read the results: open each breach and read **About this check** and **How we checked**.
3. Day 2 — Turn monitoring on, and tag the people who should get the morning digest.
4. Days 2–5 — Work the register: assign each breach, fix the data or request an explanation; confirm the facts read from your IC notes.
5. Every morning — the digest tells you what changed; **What's next** on each page says what to do.

If setup is still incomplete after 7 days (and again after 21), the compliance owner gets one reminder naming the next step.

## How to read a result

A result page answers three questions, top to bottom:

- **About this check** — what the check tests, why it matters and what usually causes a failure.
- **How we checked** — "Step by step, from your records as they stood at the 02:00 IST run on …": a one-line verdict, then numbered steps, each with its value and a link to the records it came from. The last step is the result, in its colour.
- **What's next** — what you can do: for a breach, **Assign it**, **Request an explanation**, or fix the data (the next run clears it by itself).

Records dated before a check started are not checked; the page says how many ("22 investments made before this check started are not checked") with a link to them.

## Room left

Each limit check on a fund's **Compliance** tab says how far it is from its limit. The fund's figures come from the last run, not from this minute.

| You see | Means |
|---|---|
| **₹2.50 cr left** | It passes, and this much more fits |
| **₹4.50 cr over** | It is a breach by this much |
| **₹0.00 cr above the minimum** | A minimum that is met exactly. This is normal |
| **Close to limit** | It passes, but 90% or more of a maximum is used. Check before the next investment |
| **—** | There is no single amount: the check tests each name on its own, or it could not be checked. The **i** says which |

## Approvals

[Approvals](/compliance/requests) lists every request that needs a second person: explain a breach, change a limit, switch a check off, take a pack off a fund, change a classification, or move to a new version early.

1. Click **Review** on a row. The popup shows today's setting, what it becomes, and what that would do to the fund as of the last run.
2. **Approve** it, or **Reject** it with a reason.

You can't approve your own request unless you are the only approver. An approver sees every request about the funds they can see; anyone else sees their own.

## The register

One row per breach episode — opened by the first failing run, closed by the first passing run. Use the Open, Explained, Closed and All tabs, **Filter** and search; open an item to assign it or request an explanation. **Who fails** on the item lists each name, how far off it is, and a button to the record to fix.

**Explained** holds breaches an approver accepted. They are not open and never overdue. One goes back to **Open** when a new name fails, an accepted name gets worse, or its review date arrives. An approver sees **Approve** and **Reject** in **What's next**; the person who asked sees who will decide.

## Duties

Things a person must do and prove that data cannot show — a filed report, an audit, due diligence on a new investor. Click **Mark done**, add a note and, where required, the evidence file. The cards above the grid follow your filter.

## Facts to confirm

Values read from your documents (by AI or entered by hand). Open a document, check each value against its quote and page, correct it if needed and click **Confirm facts**. Only confirmed facts count in a check.

## Packs and versions

The rule library holds CapHive's regulator packs (locked) and your own packs. Each version is a frozen copy of the rules with the date it takes effect; its **Checks** tab shows each check with its plain-words description. A version cannot be published until every check has one.

## Describe a check in words

On a draft version of your own pack, **Describe in words** lets AI draft a check from a sentence. It proposes the name, figure, limit and a plain-words description; correct any field, test it on a fund, then save.

## Fund packs

The funds grid on **Compliance home** has one column per pack you use: each cell shows the fund's classification · version under that pack and its latest results (breaches, needs review, could not check). A fund with no pack is **Not monitored** — never shown as compliant. Every row has **Attach**, which opens the attach form with that fund chosen; **Attach pack** above the grid lets you choose the fund. Search and **Filter** narrow the funds, and the cards above total the funds shown.

## Setup

Map each input once for your firm, choose the compliance owner, fill in the reference lists your checks need, and switch monitoring and the AI helpers on or off. Monitoring cannot be switched on while an input is missing.

### A breach, start to finish

```mermaid
stateDiagram-v2
    [*] --> Open: nightly run fails
    Open --> InProgress: Assign
    Open --> PendingApproval: Request explanation
    InProgress --> PendingApproval: Request explanation
    PendingApproval --> Explained: approver approves
    PendingApproval --> InProgress: approver rejects
    Explained --> Open: a new name fails,<br/>one gets worse, or the review date arrives
    Open --> Closed: a run passes
    InProgress --> Closed: a run passes
    Explained --> Closed: a run passes
```

### Maker–checker

```mermaid
sequenceDiagram
    actor Meera as Meera (asks)
    participant App as CapHive
    actor Rahul as Rahul (approves)
    Meera->>App: Explain the breach, with a reason
    App-->>Rahul: Email + in-app: approval needed
    Rahul->>App: Approve explanation
    App-->>Meera: In-app: your request was approved
```

## Bulk Actions

The compliance grids have no bulk actions. Use **Filter** and search to narrow a grid, and **Download** on the register for a spreadsheet.

| Action (exact label) | What it does | Shown when |
|---|---|---|
| **Download** (Register) | Builds an Excel file of results and register items for a period you choose, for the funds you can see | Always on the register |

## Frequently Asked Questions

### Navigation and getting there

**Where do I find Compliance?**
Open the Company menu (house icon, top right) and choose [**Compliance**](/compliance). Each fund also shows a **Compliance** tab on its own page with that fund's results, one tab per pack.

**Is there a quick introduction to compliance for someone new?**
Yes. Click **Key concepts** on [**Compliance**](/compliance) home, or at the top of a fund's **Compliance** tab. Three slides show how packs, checks and results fit together, how a rule becomes a result, and what happens to a breach. Each idea has an **ⓘ** with more detail. It opens only when you click it.

**Why don't I see Compliance in the Company menu?**
Your user needs the **Compliance** permission and your firm must have Compliance switched on. Investors and investor advisors never see Compliance, and a user who is currently acting in their investor role is refused until they switch back to their staff role.

**How do I open the compliance register?**
Go to [**Compliance**](/compliance) and click **Register**, or go straight to [the register](/compliance/register). It opens on the **Open** tab; use **Explained**, **Closed** or **All** to see more.

**Where do I see one fund's results?**
Open the fund from [**Funds**](/funds) and choose its **Compliance** tab, or click **View** next to the fund on the Compliance home page. Each attached pack has its own tab with the latest result of every check.

### Creating, updating and managing compliance checks

**How do I attach a pack to a fund?**
On **Compliance home**, click **Attach** on the fund's row (or **Attach pack** above the grid and choose the fund), choose the pack, and enter the classification (or leave it blank to use the fund's Category). You need **Compliance Edit** or company admin. The fund is checked from the next nightly run.

**How do I map inputs such as "Sponsor/manager"?**
Open **Compliance → Manage → Setup**. The **Inputs** card lists every input your attached packs need, with ✓ when mapped and ✗ when missing. Until an input is mapped, the checks that need it show **Could not check**.

**How do I turn monitoring on?**
Open **Compliance → Manage → Setup** and click **Turn monitoring on** in the **Monitoring** card. From then on every attached fund is checked each night at 02:00 in your firm's time zone.

**How do I create our own rules (an entity pack)?**
Open **Compliance → Manage → Rule library**, click **New entity pack**, give it a name and a source (for example LPA) and click **Create pack**. It starts with a draft version: add checks with **Describe in words** or on the **Definition** tab, test it on a fund, then publish it on the **Publish** tab.

**How do I describe a check in words?**
Open a draft version from the **Rule library** and click **Describe in words**. Write the rule with its source, for example "No more than 15% of investable funds in any one sector — LPA clause 8.2", and click **Draft check**. Review each field, correct anything marked **Assumed**, click **Test run** on a fund, then **Save check**.

**How do I assign a register item?**
Open the item from the register and click **Assign**, choose a user of your firm and click **Assign** in the popup. The person is emailed and in-app notified, and the item moves to **In progress**.

**How do I explain a breach?**
Open the item and click **Request explanation**. Write a reason of at least 10 characters, choose the date it must be looked at again (90 days from now unless you change it, one year at most), then click **Send for approval**. The item shows **Pending approval** until an approver other than you decides.

**How do I mark a duty done?**
Open [**Duties**](/compliance/duties) and click **Mark done** on the row. Add a note and attach the evidence file, then click **Mark done** in the popup. Some duties require evidence and refuse Done without a file.

**How do I confirm facts the AI read from a document?**
Open [**Facts to confirm**](/compliance/facts) and click **View** on the document. Check each value against its quote and page, correct the box if the AI misread it, and click **Confirm facts**. Only compliance editors can confirm.

**How do I record that a paper IC note was signed?**
Open the IC-note result from the fund's **Compliance** tab. In **Records that fail**, click **Mark signed** on the row, enter the date written on the signed copy and click **Mark signed**. The date cannot be in the future.

**How do I filter the register?**
Click **Filter** on the register and add conditions such as Fund, Pack, Check, Status, Closed reason, Opened on, Fix by, Overdue, Assigned to or Escalated on, then search. A status condition in the filter replaces the Open/Explained/Closed/All tab, so the two never disagree.

**How do I download the register?**
On the register click **Download**, choose the period and click **Download**. The Excel file covers the funds you can see and is built when you click; it is not stored.

**How do I read a result?**
Open the result from the fund's **Compliance** tab. **About this check** says what it tests and why. **How we checked** gives the verdict, then each step with a figure, how it was worked out and where it came from — click the source to see the records. For a breach of a percentage limit, the page shows how far to reduce the largest item, or how far the total must grow, to get back within the limit.

**What does "How we checked" mean?**
It is how the nightly run reached the result, step by step, from your records as they stood at that run. Nothing in it is typed in by hand, and it never changes afterwards — a later run writes a new result.

**Why does a result say some records "made before this check started are not checked"?**
A record-level check (such as "every investment has a signed IC note") only applies from its start date. Older records are counted but not checked; the link next to the sentence opens them.

**What is Getting started, and why did a step reopen?**
Getting started is the list of eight setup steps on Compliance home, ticked off from your own data. Nothing is stored as done, so if your setup changes — say a new pack needs an input you have not mapped — that step shows as not done again until you fix it.

**Can a compliance check limit loans to one borrower, or how much is overdue?**
Yes, in your own pack, if your firm has loans. A limit check can read what borrowers owe and what is overdue, and group it by borrower, rating or seniority, for example "No more than 25% of loans to one borrower". Add it with **Describe in words** on a draft version, test it on the fund, then publish.

**Can a check watch the fund's own borrowing, such as a credit line?**
Yes. A limit check can read the draws recorded on the loans' **Borrowing** screen: how much was drawn, how much is still owed and for how many days. "No borrowing for more than 30 days" is one example. Draws that aren't recorded there can't be seen.

**Where do I approve compliance requests?**
Open [**Compliance → Approvals**](/compliance/requests) and click **Review**. The popup shows what will change and what that would do to the fund as of the last run. Then click **Approve**, or **Reject** with a reason.

**How do I see how much more a fund can invest before it hits a limit?**
Open the fund's **Compliance** tab and read **Room left**. "₹2.50 cr left" means that much more fits under the limit, as of the last run. Checks using 90% or more of a maximum are marked **Close to limit** and counted on a card.

**How do I find out who is failing a check?**
Open the item from the register. **Who fails** lists each name, how far off it is, and a button that opens the record to fix. After an accepted breach reopens, new names come first and are marked **New**.

**Can Jarvis or the Support Assistant answer compliance questions?**
Yes, for anyone who can open Compliance. Ask what is in breach, who fails a check, how much room is left, which duties are due or which requests wait for you. They read the same rows as the screens and say which run the figures come from. They can't assign, explain or approve anything, and they never say that a fund is compliant.

### Why use compliance monitoring

**Why use compliance monitoring instead of a spreadsheet?**
Limits such as single-company concentration can be breached with no action on your part — for example when investable funds shrink. The nightly run catches those, keeps the arithmetic of every result, and keeps one register item per breach until the data clears it.

**Why is a fund marked "Not monitored"?**
It has no pack attached, so nothing is checked. CapHive never shows an unmonitored fund as compliant. Attach a pack with **Attach** on its row in the funds grid on **Compliance home**.

**Why do some changes need a second person (maker–checker)?**
Overriding a limit, disabling a check, detaching a pack, explaining a breach, adopting a version early and changing a fund's classification all weaken or exempt monitoring, so an approver other than the requester must approve. If your firm has exactly one approver, they may approve their own request and it is labelled "Self-approved — single approver".

### What happens when I …

**What happens each night?**
At 02:00 in your firm's time zone every fund with an active pack is checked and new results are written; nothing is overwritten. At 08:00 overdue items are escalated once to the owner and approvers, and the daily digest is emailed to users tagged **Compliance**. Each person's digest covers only the funds they can see, and each line links to the item.

**What happens when a check fails?**
A register item opens with a fix-by date (the run date plus the check's time to fix). While the check keeps failing it stays one item. When a later run passes, the item closes by itself as **Cleared by data**.

**What happens when I click Run now?**
CapHive queues a run of every check for that fund today and shows "Running". Results appear when it finishes — refresh the page after a minute. Past dates are never re-run.

**What happens when an explanation is approved?**
The item shows **Explained**, leaves the open and overdue counts, and the requester is notified in-app. It covers only the names that failed that day. It reopens when a new name fails, an accepted name gets worse, or the review date arrives, and the item says which. A rejected explanation returns the item to **In progress**.

**What happens when a nightly run fails?**
The fund's results stay on the last successful run and show "results may be out of date" after 26 hours. The fund's compliance owners are notified and CapHive support is emailed.

**What happens when I confirm facts?**
The facts count from the next nightly run. A correction keeps the AI's value and yours in the fact's history. Facts that are not confirmed never count in any check.

### Troubleshooting and edge cases

**Why did a breach we accepted come back?**
An approval covers the names that failed on that day, until its review date. The item reopened because a new name failed, an accepted name got worse, or the date arrived. The item and the digest say which. Fix the data, or click **Request explanation** again.

**Why isn't an accepted breach counted as open or overdue?**
An approver has accepted it until a review date, so nobody needs to act on it now. It stays on the register's **Explained** tab and is still a breach, not a pass.

**Why does Room left show a dash?**
The check tests each name on its own, tests documents rather than an amount, or could not be checked. Hold the pointer over the **i** beside the dash, or tap it, to see which.

**Why does a check say "Could not check"?**
Something it needs is missing — an unmapped input, an exchange rate for the run date, a fund start date or a document fact. The result names what is missing. Fix that and the next run checks it; it is never shown as a pass.

**Why can't I approve my own request?**
Maker–checker requires an approver other than the person who asked. Ask another user with **Compliance Approve** (or a company admin). Only a firm with exactly one eligible approver may self-approve, and it is labelled.

**Why is Save check greyed out on a drafted check?**
A draft can be saved only after a test run since its last change. Click **Test run** on a fund, then **Save check**. Any field change clears the test run.

**Why don't I see Mark done on a duty?**
The duty is already done, or you do not have **Compliance Edit** (or company admin). Done duties show the date and who marked them.

**Why are documents waiting to be read?**
Reading is off for that document type, the monthly reading cap is reached, or the document was uploaded less than an hour ago. Turn reading on per document type in **Setup**; over the cap, documents wait for next month.

**Why is a check on loans or borrowing refused with "Loans can only be used in a limit check"?**
Loans and the fund's borrowing can be compared only with a limit. Other kinds of check, such as one that looks at each record or its documents, can't read them. Write it as a limit, for example "at most 25% to one borrower".

**Why does a loan check say "Could not check"?**
Often a loan or a draw is in another currency and there is no exchange rate to the fund's currency for that date. The result names the missing rate. Add it under Company menu → [**Exchange Rates**](/exchange_rates), then click **Run now** or wait for the night's run.

**Why don't loans open from a check's working?**
The link to the fund's loans shows only for people who may see loans: your own staff with access to the fund, never investors or advisors. The figures in the check stay visible to anyone who can see the result.

## Related Guides

- [Fund ratios](fund_ratios_user_guide) — the fund page tabs, next to which the Compliance tab sits.
- [Document management](document_management_user_guide) — uploading the IC notes and other documents the checks read.
- [E-signing](esigning_user_guide) — e-signed documents count as signed automatically.
- [Approvals](approvals_user_guide) — other approval flows in CapHive.
- [AI features](ai_features_user_guide) — how AI is used and controlled across CapHive.
- [Managing Loans](managing_loans_user_guide) — the loans and borrowing a limit check can read.
