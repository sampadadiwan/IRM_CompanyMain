# Plaid fund bank feed — Proposal

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.
> **Assumptions made while designing:** see [design.md › Assumptions](design.md#assumptions) (card on the call's Reconciliation tab, company admins connect, exact still needs the sender's account).
> **Background:** [docs/modules/integrations/plaid_bank_feed.md](../../../docs/modules/integrations/plaid_bank_feed.md) (scoping note, worked examples P1–P8).

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- **Matching capital call money is a manual chore every call.** Today someone downloads the fund's bank statement
  as a spreadsheet, opens the capital call, clicks **Run Reconciliation** and uploads it. They repeat this every
  few days until every investor has paid.
- **Payments show late.** An investor's wire lands at 10:14, but CapHive only knows once someone uploads a statement,
  often the next day. Until then the call's "collected" figure and the investor's status are wrong.
- **US managers expect a bank feed.** US fund software connects to the bank through Plaid. A US prospect asking
  "do you connect to our bank?" currently hears "upload a spreadsheet".
- **The matching already exists.** CapHive's reconciliation matcher reads the statement, finds the investor,
  checks the amount and records exact matches. Only the **input** is manual. That makes this a small, contained
  change.

```mermaid
flowchart LR
    W["Investor wire lands<br/>10:14 Dec 3"] --> G["⏳ Gap: nobody has<br/>uploaded a statement"]
    G --> U["Ops downloads +<br/>uploads statement<br/>next morning"]
    U --> M["Matcher records<br/>the payment"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class G,U manual
```

## What Changes

- A fund's US bank account can be **connected once** to CapHive through Plaid. The fund's finance lead signs in to
  the bank in Plaid's popup.
- From then on, **deposits arrive by themselves**, usually within minutes of the bank posting them.
- Each time new deposits arrive, CapHive **runs the same reconciliation** on every open capital call of that fund.
  The results show on the call's **Reconciliation** tab exactly as an upload's do.
- Exact matches are recorded as payments when the fund has **Auto-apply exact matches** on (the existing setting).
  Everything else waits on the Reconciliation tab for a person, as today.
- **Uploading a statement still works.** It is the fallback when the bank feed is broken or for a bank Plaid can't
  reach. A deposit that both the feed and an upload show is not recorded twice: it goes to **Needs review**.
- A broken bank connection is shown clearly, with a **Reconnect** button. The firm's admins get one alert.
- **US only.** The bank feed is offered only where CapHive has Plaid set up (the US site). It is never offered on the
  India site.
- Read-only. CapHive never moves money through Plaid.
- No **BREAKING** changes. Funds that don't connect a bank see nothing new except a "Connect bank" card.

### Key concepts

```mermaid
flowchart LR
    BANK["Fund's bank account<br/>(Chase ****4521)"] -- "read by" --> PLAID["Plaid<br/>(bank-connection service)"]
    PLAID -- "sends" --> FEED["Bank feed<br/>(deposits)"]
    CONN["Bank connection<br/>(on the fund)"] -- "owns" --> FEED
    FEED -- "matched by" --> REC["Reconciliation<br/>(existing matcher)"]
    REC -- "on each" --> CALL["Open capital call"]
    REC -- "exact → " --> PAY["Payment recorded"]
    REC -- "unsure → " --> REV["Needs review<br/>(a person decides)"]
```

| Concept | What it means for you | Example |
|---|---|---|
| **Plaid** | A US service banks allow to share account activity with apps, with the account holder's consent. | Used by thousands of US finance apps. |
| **Bank connection** | The link between one of your funds and one bank login. One fund can have more than one. | Alpha Growth Fund I ↔ Chase (accounts ****4521). |
| **Bank feed** | The deposits CapHive reads through the connection. Only money **in**, and only once the bank has posted it. | $250,000 from Smith Family Trust, Dec 3. |
| **Pending deposit** | A deposit the bank shows but hasn't posted yet. CapHive **ignores** these until they post. | A wire showing "pending" at 09:00 and posted at 15:00. |
| **Open capital call** | An approved call of the fund where at least one investor still owes money. | Call #3, $4.75M of $5M still due. |
| **Reconciliation** | CapHive's existing matcher: who paid, against which call, and is the amount right. | It already runs on uploaded statements. |
| **Needs review** | A deposit CapHive won't record by itself. A person confirms, reassigns or ignores it. | A $249,975 wire ($25 bank fee short) when tolerance is $0. |
| **Reconnect** | Signing in to the bank again through Plaid when the bank asks for it. Nothing is lost while you wait. | Chase asks for a new login every 12 months. |

**Bank connection — its own rules:**
- **What:** one fund + one bank login. It lists the accounts you chose when connecting.
- **Why:** each fund has its own bank account, so the feed belongs to the fund, not the firm.
- **What it does NOT cover:** investors' own bank accounts, and paying money out.
- **Example:** Alpha Growth Fund I has one connection, "Chase ****4521". Beta Fund II connects its own bank separately.

**Pending vs posted — its own rules:**
- **What:** banks first show some deposits as pending, then post them, sometimes with new details.
- **Why it matters:** recording a pending deposit could record it twice once it posts.
- **What CapHive does:** waits for the posted deposit and matches only that.
- **Example:** pending at 09:00 → nothing happens; posted at 15:00 → matched and recorded.

### Flow Diagram

**Before — every few days during a call, by hand:**

```mermaid
flowchart LR
    A["Ops logs in to<br/>bank website"] --> B["Downloads statement<br/>(xlsx)"]
    B --> C["Opens Call #3 ›<br/>Run Reconciliation"]
    C --> D["Uploads the file"]
    D --> E{"Exact match?"}
    E -- "yes" --> F["Payment recorded"]
    E -- "no" --> G["Needs review on<br/>Reconciliation tab"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class A,B,C,D manual
```

**After — once the bank is connected, nobody clicks:**

```mermaid
flowchart LR
    A["Bank posts the wire"] --> B["Plaid tells CapHive"]
    B --> C["CapHive reads new<br/>deposits"]
    C --> D["Reconciliation runs on<br/>each open call"]
    D --> E{"Exact match?"}
    E -- "yes" --> F["Payment recorded"]
    E -- "no" --> G["Needs review on<br/>Reconciliation tab"]
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    class B,C,D new
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| **Dana Ortiz** | CFO of the GP, fund-side admin with Integrations access, signs in to the fund's bank online | Connects the bank once; reconnects when the bank asks |
| **Sam Lee** | Fund operations, fund-side user | Watches the Reconciliation tab, confirms deposits that need review |
| **CapHive support** | Staff | Switches the Plaid connector on for the firm (Admin › Entities) |
| **Smith Family Trust** | Investor (LP) | Wires its $250,000 for Call #3. Sees nothing new. |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["Fund in USD on the US site"] --> Z2["Remittance Reconciliation agent<br/>set up for the firm"]
        Z2 --> Z3["Support switches on<br/>Plaid for the firm"]
    end
    subgraph PA["Part A — once (setup)"]
        A1["A1 Dana: Call › Reconciliation ›<br/>Bank feed › Connect bank"] --> A2["A2 Plaid popup:<br/>pick Chase, sign in, pick ****4521"]
        A2 --> A3{"A3 Bank allowed it?"}
        A3 -- "no / cancelled" --> A1
        A3 -- "yes" --> A4["A4 Connected · first read<br/>last 90 days of deposits"]
    end
    subgraph PB["Part B — every time a deposit lands"]
        B1["B1 Bank posts wire"] --> B2["B2 Plaid tells CapHive<br/>(within minutes)"]
        B2 --> B3["B3 CapHive reads new deposits"]
        B3 --> B4["B4 Reconciliation on each<br/>open call"]
        B4 --> B5{"B5 Exact match +<br/>auto-apply on?"}
        B5 -- "yes" --> B6["B6 Payment recorded"]
        B5 -- "no" --> B7["B7 Sam reviews on<br/>Reconciliation tab"]
        B7 --> B6
    end
    subgraph PC["Part C — if something changes later"]
        C1{"C1 Bank asks to<br/>sign in again?"} -- "yes" --> C2["C2 Needs reconnecting ·<br/>alert to admins"]
        C2 --> C3["C3 Dana: Reconnect"] --> B3
        C4["C4 Bank feed down,<br/>call due today"] --> C5["C5 Sam uploads a statement<br/>(as today)"]
    end
    P0 --> A1
    A4 --> B1
    B6 --> C1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef later fill:#fff3cd,stroke:#b8860b,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2,C3,C4,C5 later
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| The firm is on the **US** site | Plaid only works with US (and some other non-Indian) banks | CapHive's US site |
| The fund's currency is **USD** | Deposits are matched in the fund's currency | Fund › Edit |
| **Integrations** on, and **Plaid** switched on for the firm | Same per-firm switch as every connector | CapHive support › Admin › Entities |
| **Remittance Reconciliation agent** set up (tolerance, auto-apply, report email) | The bank feed uses the same settings as uploads | Support Agents › Remittance Reconciliation |
| Dana can sign in to the fund's bank online | Plaid needs the bank's own login to get consent | The bank |
| At least one **approved** capital call | Deposits are matched to calls | Capital Calls |

### Part A — once (setup)

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Dana | Call › Reconciliation › **Bank feed** card › **Connect bank** | Clicks | Checks Dana may manage the fund's connections, the fund is in USD and Plaid is on for the firm. Opens Plaid's popup. | Plaid's popup over the page |
| A1x | Dana | same | Fund is in INR | Refuses | Card says "Bank feeds need a USD fund on the US site" and has no button |
| A2 | Dana | Plaid popup | Picks Chase, signs in at Chase, ticks checking ****4521 | Chase asks Dana to approve sharing with CapHive | Chase's own approval page |
| A3 | Dana | Plaid popup | Approves | Plaid gives CapHive a one-time pass. CapHive swaps it for a long-lasting key, stored encrypted on the fund's connection. | Popup closes |
| A3x | Dana | Plaid popup | Closes it, or Chase declines | Nothing saved | Card still says "Not connected"; "Connection cancelled" notice |
| A3y | Dana | same | Chase ****4521 is already connected to this fund | Refuses the duplicate | "Chase ****4521 is already connected to Alpha Growth Fund I" |
| A4 | System | background | — | First read: the last 90 days of posted deposits in USD. Then reconciliation runs on each open call. | Card: "Connected · Chase ****4521 · last read 10:02 · 14 deposits" |

### Part B — every time a deposit lands

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B1 | Smith Family Trust | its bank | Wires $250,000 | — | — |
| B2 | System | background | — | Plaid tells CapHive there's news for the Chase connection. CapHive checks the message really is from Plaid, then schedules a read within a minute. | Nothing yet |
| B3 | System | background | — | Reads what's new: added, changed and removed deposits. Keeps posted USD deposits only; skips pending ones and money going out. | Connection's Activity: "Read 3 · New deposits 1 · Skipped 2 (pending / outgoing)" |
| B4 | System | background | — | Runs Reconciliation on each open call of the fund, oldest first, over all feed deposits since that call's date (minus 7 days) | Call #3's Reconciliation tab reloads by itself |
| B5–B6 | System | Call #3 › Reconciliation | — | The wire's sending account (4417889210) is the trust's KYC account and the amount is $250,000 = exact. Auto-apply is on, so it records the payment. | Row "Smith Family Trust · $250,000 · Recorded" |
| B7 | Sam | Call #3 › Reconciliation › **Confirm** | Confirms a Needs review row | Existing Confirm action records the payment | Row turns Recorded |
| B8 | Sam (optional) | Call › Reconciliation › Bank feed card › **Sync now** | Clicks | Reads now instead of waiting for Plaid | "Reading now" |
| B9 | Sam (optional) | Call #3 › Actions › **Run Reconciliation** › **Use the bank feed** | Re-runs the match without a file | Same as B4 for this call | Progress panel, then results |

### What you see

**Capital call › Reconciliation tab — Bank feed card (connected):**

```
┌────────────────────────────────────────────────────────────────────────────┐
│ 🏦 Bank feed  ⓘ                                                            │
│ Connected to Chase · ****4521 (Operating)  · ● Healthy                     │
│ Last read Dec 3, 2026 10:21 · 1 new deposit today                          │
│                                        [ Sync now ]  [ Open connection ]   │
└────────────────────────────────────────────────────────────────────────────┘
```

**Call #3 › Reconciliation tab after the Dec 3 read** (same panel as an upload, new source line on top):

```
Source: Bank feed · Chase ****4521 · read Dec 3, 2026 10:21 (deposits since Nov 24, 2026)

 Investor               Folio   Due          Deposit       Difference  Result
 Smith Family Trust     1042    $250,000.00  $250,000.00   $0.00       ✓ Recorded
 Rivera Holdings LLC    1017    $500,000.00  $499,975.00   −$25.00     Needs review  [Confirm] [Reassign]
 BOOK TRANSFER …7788     —       —           $1,000,000.00  —          Internal (ignored)

 Call #3 collected:  $250,000.00 + earlier $0.00 = $250,000.00 of $5,000,000.00 (5.0%)
```

- Rivera's arithmetic: $500,000.00 due − $499,975.00 received = **−$25.00**. Tolerance is $0, so it is not exact →
  Needs review. Sam confirms it, and the $25 shortfall stays due on Rivera's remittance, as it does today.
- The window starts Nov 24: Call #3's date (Dec 1) minus 7 days.

### What goes wrong

**The bank asks Dana to sign in again (Dec 10):**
1. Plaid tells CapHive the Chase login has expired. The next read is refused.
2. The connection goes to **Needs reconnecting**. The firm's admins get **one** email: "Alpha Growth Fund I's bank feed
   (Chase ****4521) stopped: Chase needs you to sign in again."
3. The Bank feed card turns amber with a **Reconnect** button. The Reconciliation tab says
   "Bank feed stopped Dec 10 — reconnect, or upload a statement".
4. Dana clicks **Reconnect**, signs in to Chase in Plaid's popup.
5. CapHive reads from where it stopped. Wires that arrived Dec 10–12 are matched now; **nothing is lost**.
6. If Sam uploaded a statement on Dec 11 meanwhile, a wire recorded by the upload and seen again by the feed goes to
   **Needs review** ("may already be recorded from an uploaded statement, payment #8812"). It is never recorded twice.

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Switch Plaid on for the firm | CapHive support | Once per firm |
| 2 | Connect bank | Dana | Once per fund (per bank login) |
| 3 | Confirm Needs review deposits | Sam | Only when CapHive isn't sure |
| 4 | Reconnect | Dana | When the bank asks (often yearly) |

---

## User Stories

### US-1: Connect the fund's bank

**As** Dana (fund-side admin), **I want** to connect Alpha Growth Fund I's Chase account once, **so that** investor
wires show up in CapHive without uploads.

**Acceptance criteria:**
- The capital call's Reconciliation tab shows a **Bank feed** card when the firm has Plaid on and Dana may manage the fund's connections.
- **Connect bank** opens Plaid's popup. After Dana approves at the bank, the card says "Connected to Chase · ****4521".
- Closing the popup saves nothing and shows "Connection cancelled".
- The same bank account can't be connected twice to the same fund.
- A non-USD fund's card says "Bank feeds need a USD fund on the US site" and has no Connect button.

### US-2: Deposits are matched without anyone uploading

**As** Sam (fund ops), **I want** each new posted deposit matched against the fund's open calls automatically, **so
that** collected figures are right the same day.

**Acceptance criteria:**
- Within minutes of Plaid announcing a new posted deposit, each open call's Reconciliation tab reloads with the new
  results.
- Exact matches are recorded only when **Auto-apply exact matches** is Yes; otherwise they wait for Confirm, as today.
- Pending deposits and money going out are never matched.
- Re-reading the same deposit never records a second payment.

### US-3: Know when the feed stops

**As** Dana, **I want** to be told when the bank stops sharing, **so that** I reconnect before a call's due date.

**Acceptance criteria:**
- The bank refusing access → connection **Needs reconnecting**, one email to the firm's admins, Reconnect button.
- Plaid warning that consent expires soon → a warning on the card and one email, with the date.
- After Reconnect, deposits missed while broken are read and matched.

### US-4: Upload still works, and never double-records

**As** Sam, **I want** to upload a statement when the feed is down, **so that** I can finish a call on its due date.

**Acceptance criteria:**
- **Run Reconciliation** offers **Use the bank feed** (when connected) and **Upload a statement** (always).
- A deposit already recorded from one source, seen again from the other on the same remittance with the same amount
  and date, becomes **Needs review** with the reason. It is never auto-recorded.

### US-5: Disconnect

**As** Dana, **I want** to disconnect the bank, **so that** CapHive no longer reads it.

**Acceptance criteria:**
- **Disconnect** asks for confirmation (summary card popup), tells Plaid to forget CapHive's access and deletes the
  stored key.
- Payments already recorded and past reconciliation results stay.

---

## UI Behavior

### Capital call › Reconciliation tab › Bank feed card

```
Not connected:
┌────────────────────────────────────────────────────────────────────────────┐
│ 🏦 Bank feed  ⓘ                                                            │
│ Not connected. Connect the fund's bank once and investor wires are matched │
│ to capital calls as they land — no statement uploads.                      │
│                                                    [ Connect bank ]        │
└────────────────────────────────────────────────────────────────────────────┘

Needs reconnecting:
┌────────────────────────────────────────────────────────────────────────────┐
│ 🏦 Bank feed  ⓘ                                                            │
│ Chase · ****4521 · ▲ Needs reconnecting since Dec 10, 2026                 │
│ Chase needs you to sign in again. Deposits since Dec 10 will be read once  │
│ you reconnect.                          [ Reconnect ]  [ Open connection ] │
└────────────────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- Styled like the existing Xero fund books card (same card, badge and button styles). The ⓘ tooltip explains what is
  read (posted deposits only) and what isn't (money out, pending, investors' accounts).
- **Open connection** goes to the existing Integrations connection page: Activity, Pause, Sync now, Disconnect.
- Only company admins (who manage the firm's integrations) see Connect / Reconnect / Disconnect. Other fund-side
  users see the status line only. Investors never see the card.

### Capital call › Run Reconciliation modal

```
┌───────────────────────────────────────────────────────────── ✕ ┐
│ Run Reconciliation · Call #3                                    │
│                                                                 │
│ ( • ) Use the bank feed                                         │
│       Chase ****4521 · last read Dec 3, 2026 10:21              │
│       Deposits since Nov 24, 2026 (call date − 7 days)          │
│ (   ) Upload a statement (xlsx)                                 │
│       [ Choose file ]                                           │
│                                                                 │
│                              [ Cancel ]  [ Run Reconciliation ] │
└─────────────────────────────────────────────────────────────────┘
```

**Behavior notes:**
- **Use the bank feed** is shown only when the fund has a bank connection, and is the default then. It is disabled with
  "Bank feed stopped — reconnect first" when the connection needs reconnecting.
- Results land in the same Reconciliation tab, with a **Source** line naming the bank feed or the uploaded file.

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Checking an investor's own bank account (Plaid Auth / Identity) | Bank Instruction Controls (US GTM, future change) |
| Paying distributions or fees out | Later; needs dual control |
| Matching money going out (distributions sent, fees paid) | Phase II |
| Fund ledger bank reconciliation | Phase II |
| India (Account Aggregator) | Separate integration |
| Banks Plaid can't reach (some commercial treasury portals) | Upload, as today; BAI2/SFTP later |
| Changing how the matcher scores or tiers deposits | Unchanged |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| Fund currency | Must be USD to connect | — |
| Site | Plaid set up for this site (US only) | Hidden elsewhere |
| Accounts chosen in Plaid | At least one deposit (checking/savings/money market) account | — |
| Same bank account on the same fund | Once only | — |
| Deposit currency | Same as fund currency; others skipped and counted | — |
| Deposit state | Posted only; pending skipped | — |
| Deposit direction | Money in only | — |
| First read | Last 90 days | 90 days |
| Matching window per call | From call date − 7 days | 7 days |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| New posted deposit, exact, auto-apply on | Payment recorded; Reconciliation tab reloads; report email if on |
| New posted deposit, exact, auto-apply off | Row "Matched — Confirm" on the tab |
| Pending deposit | Nothing; counted "skipped (pending)" in Activity |
| Same deposit read again | No second payment; row shows "already recorded" |
| Deposit recorded by upload, then seen by feed (same remittance, amount, date) | Needs review: "may already be recorded from an uploaded statement (payment #…)" |
| Bank withdraws a posted deposit that was not recorded | Removed from the feed; disappears at the next match |
| Bank withdraws a posted deposit that **was** recorded | Payment kept; Activity warning and admin email: "Chase withdrew a deposit already recorded as payment #… — check it" |
| Bank needs sign-in | Needs reconnecting; one alert; Reconnect |
| Consent expires within 7 days | Amber warning on card; one email with the date |
| No open calls | Deposits are stored; matching runs when a call is approved and someone runs it, or at the next new deposit |
| Two open calls | Each call reconciled; a deposit recorded on Call #3 shows "recorded on Call #3" on Call #4 |
| Remittance Reconciliation agent not set up | Deposits stored; card warns "Set up the Remittance Reconciliation agent to match deposits" |
| Plaid switched off for the firm by support | Reads stop; card says "Bank feed switched off for your firm"; settings kept |
| Disconnect | Access removed at Plaid; key deleted; recorded payments and past results kept |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Whose bank? | The fund's own account only. Investors' accounts are a separate change. |
| 2 | Where does it live? | A connector in the existing Integrations framework, owned by the fund (like Xero fund books). |
| 3 | Which deposits are kept? | Posted, money-in, fund-currency deposits only. Pending, outgoing and other-currency rows are skipped. |
| 4 | What does a match run look at? | All feed deposits since the call's date − 7 days, so the tab always shows the full picture, not just the newest wire. |
| 5 | When does matching run? | After each read that brings new or changed deposits; on **Use the bank feed**; never on an empty read. |
| 6 | Upload while connected? | Allowed (fallback). Cross-source duplicates go to Needs review, never auto-recorded. |
| 7 | Who sets up Plaid credentials? | CapHive, once per site (US). Firms don't need their own Plaid account. |
| 8 | Report email | Same Report email setting; a feed run emails only when its results changed since the call's last report. |
| 9 | First read | 90 days of history. |
| 10 | Disconnect | Removes access and the key; keeps payments and results. |

---

## Capabilities

### New Capabilities

- `integrations/plaid`: connecting a fund's bank through Plaid, reading posted deposits, health (reconnect, consent
  expiry, withdrawn deposits), disconnect, US-only availability.
- `funds/capital-call-bank-feed-reconciliation`: how bank-feed deposits are matched to open capital calls — run
  triggers, matching window, the Run Reconciliation choice, cross-source duplicate guard, report email rule.

### Modified Capabilities

- None. The Integrations framework's requirements (connections, pull passes, entitlements, instant sync) are reused
  unchanged.

---

## Impact

- **Capital call › Reconciliation tab:** a new Bank feed card.
- **Capital call › Run Reconciliation:** a new "Use the bank feed" choice; a Source line on the results.
- **Reconciliation matcher:** a second input (the bank feed) beside the uploaded file; a wider duplicate check.
- **Integrations:** a new Plaid connector (catalogue card, connection page, Activity), its simulator for demos and tests.
- **Admin › Entities:** a Plaid switch per firm.
- **Outside systems:** Plaid (US site only). CapHive needs a Plaid production account before go-live.
- **Data:** a new store of the fund's posted bank deposits (date, amount, description, bank's reference).

---

## Benefits

1. Payments show in CapHive the same day the money lands, without anyone uploading.
2. Ops stop downloading and uploading statements during every call.
3. Collected figures, investor status and reminders are right sooner, so fewer "we already paid" chases.
4. A clear answer for US prospects: "connect your bank once".
5. Fewer typing and file mistakes: the bank's own data goes straight to the existing matcher.

---

## FAQ

| Question | Answer |
|---|---|
| Who can connect a bank? | Fund-side users who may manage the fund's integrations. Investors never see it. |
| Does CapHive see our bank password? | No. You sign in at the bank inside Plaid's popup; CapHive only gets a key to read activity. |
| Can CapHive move money? | No. Read-only. |
| Which banks work? | Most US banks Plaid supports. Some commercial treasury portals may not; check during onboarding. Uploads still work. |
| Is it available in India? | No. US site only. |
| What happens to statements we already uploaded? | Nothing. Their payments stay. A wire seen by both goes to Needs review, never recorded twice. |
| Do investors get anything new? | No new emails. Existing payment notifications behave as today. |
| How quickly do payments show? | Usually within minutes of the bank posting the wire. |
| What if the bank asks us to sign in again? | Admins get one email and a Reconnect button. Nothing is lost while it's stopped. |
| Does it cost the firm more? | Pricing is a business decision; Plaid charges CapHive per connected bank login. |
| How do we switch it off? | Disconnect on the connection page, or ask support to switch Plaid off for the firm. |
| How is it built? | See [design.md](design.md). |

---

## Design Principle for the Next Phase

- **Reuse the Integrations framework whole:** connection, Activity, health, Reconnect, Pause, Sync now, alerts,
  simulator, per-firm switch. The new code is a provider, a client, a connect screen and a mock.
- **Reuse the matcher whole:** the feed only replaces how deposits are read (step 1–2). Scoring, tiers, auto-apply,
  Confirm/Reassign/Undo, the report and email stay as they are.
- **Reuse Instant sync's "nudge":** Plaid's message only says "go and read". It is never trusted for data.
- **Risks the design must face head-on:**
  - Plaid's popup is not a redirect sign-in. The connect step must fit the framework without a second sign-in
    system.
  - The payment's reference field is 40 characters; Plaid's transaction id plus a marker may not fit.
  - The duplicate guard is widened (feed ↔ upload). Keep the change small and limited to the cross-source case.
  - A match run per open call per read: keep it bounded (only on new deposits; small window).
