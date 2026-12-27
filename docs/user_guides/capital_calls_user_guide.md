# Capital Calls User Guide

A **capital call** is how a fund draws down the capital that investors have already promised. When the fund is ready to invest or pay expenses, it "calls" a portion of each investor's commitment and asks them to wire the money by a deadline.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Cash Flows ▾ → Calls**. Create one with **New Call** on that tab; open a call to reach its **Actions** dropdown (Generate Documents, Generate Remittances, Approve, Send Notification, Allocate Units, Recompute Call). Needs the **Funds** module plus an access right on the fund with create/update permission; approving also needs the **approver** role.

This guide walks you through the full journey - issuing a call, working out each investor's share, sending notices, recording the money that comes in, and confirming receipt. No technical background is needed; everything is described in fund-operations terms.

---

## Table of Contents

1. [Where Capital Calls Fit](#where-capital-calls-fit)
2. [Key Terms in Plain English](#key-terms-in-plain-english)
3. [The Capital Call Journey](#the-capital-call-journey)
4. [Tracking a Call: the Journey Step Bar](#tracking-a-call-the-journey-step-bar)
5. [Creating a Capital Call](#creating-a-capital-call)
6. [How Each Investor's Amount Is Calculated (Call Basis)](#how-each-investors-amount-is-calculated-call-basis)
7. [Calling Different Closes at Different Rates](#calling-different-closes-at-different-rates)
8. [Excluding Investors From a Call](#excluding-investors-from-a-call)
9. [Adding Fees to a Call](#adding-fees-to-a-call)
10. [Generating Investor Remittances](#generating-investor-remittances)
11. [Generating and Approving Call Notices](#generating-and-approving-call-notices)
12. [Approving the Capital Call](#approving-the-capital-call)
13. [Sending the Call Notice](#sending-the-call-notice)
14. [Understanding Remittances](#understanding-remittances)
15. [The Remittance Status Lifecycle](#the-remittance-status-lifecycle)
16. [Recording Investor Payments](#recording-investor-payments)
17. [Verifying a Remittance](#verifying-a-remittance)
18. [Bulk Actions on Remittances](#bulk-actions-on-remittances)
19. [Working Across Currencies](#working-across-currencies)
20. [Investor Notifications](#investor-notifications)
21. [Allocating Fund Units](#allocating-fund-units)
22. [Refreshing Fees After a Change](#refreshing-fees-after-a-change)
23. [Importing Calls, Remittances and Payments](#importing-calls-remittances-and-payments)
24. [Worked Example, End to End](#worked-example-end-to-end)
25. [Quick Calculation Reference](#quick-calculation-reference)
26. [Frequently Asked Questions](#frequently-asked-questions)

---

## Where Capital Calls Fit

When investors join a fund they sign a **commitment** - a legal promise to provide up to a certain amount of capital over the fund's life. That money usually isn't transferred all at once. Instead, the fund draws it down in instalments as it finds deals and incurs costs. Each instalment is a **capital call** (sometimes called a *drawdown* or *capital drawdown*).

```mermaid
flowchart LR
    A[Investor signs commitment] --> B[Fund issues a capital call]
    B --> C[Each investor receives a remittance request]
    C --> D[Investors wire their share]
    D --> E[Fund team confirms receipt]
    E --> F[Fund units issued, optional]
    F --> G[Capital is now deployed]
```

Over a fund's life there are usually many capital calls, each drawing down a slice of the total commitment until the fund is fully called.

---

## Key Terms in Plain English

| Term | What it means |
|------|---------------|
| **Capital Call** | The fund-wide instruction to draw down capital - "we are calling 25% of commitments." |
| **Remittance** | One investor's slice of a capital call - the amount that *this* investor owes for *this* call. There is one remittance per investor commitment. |
| **Remittance Payment** | A single transfer of money an investor makes against their remittance. A remittance can be paid in one or several payments. |
| **Call Fee** | A charge bundled into or alongside the call - for example a management fee or upfront fee. |
| **Folio** | An investor's individual account within the fund, identified by a **Folio ID**. One investor can hold several folios. |
| **Fund Close** | A closing round of the fund (First Close, Second Close, and so on). Investors are grouped by the close they joined. |
| **Call Basis** | The method used to work out each investor's share of the call. |
| **Verified** | The fund team's confirmation that the money has arrived and the remittance is correct. |
| **Committed / Called / Collected** | *Committed* is what the investor promised in total; *called* is what has been requested so far; *collected* is what has actually been received. |

---

## The Capital Call Journey

A capital call moves through a clear sequence of stages. Approval is the formal sign-off: once a call is approved, **Generate Documents** is hidden, and although **Edit**, **Delete** and **Recompute Call** stay available, investors are never re-notified automatically when figures change.

```mermaid
flowchart TD
    A[Create the call] --> B[Generate remittances]
    B --> C[Generate call notices]
    C --> D[Review and approve each notice]
    D --> E[Approve the capital call]
    E --> N[Send the call notice]
    N --> F[Investors pay]
    F --> G[Verify remittances]
    G --> H[Allocate fund units]
```

> **Why approval matters:** once notices have gone out, investors are acting on those numbers, so treat an approved call with care; to correct one, an approver can **Unapprove** it first. Approving the call and sending its notice are two separate, deliberate steps — see [Approving the Capital Call](#approving-the-capital-call) and [Sending the Call Notice](#sending-the-call-notice).

---

## Tracking a Call: the Journey Step Bar

Every capital call created after your company's journeys were set up shows a **step bar** at the top of its page, listing every task the call goes through, and a **What's needed now** panel with the next thing to do and a button that takes you there. CapHive works out which task the call is on from the call's own data: approving notices, recording payments or verifying remittances moves it on by itself. You only click **Mark reviewed** for the two review tasks, which leave no trace in the data. Calls that existed before the journeys were set up show no step bar.

Once every task is done, the step bar stays on the page for the rest of the day so you can see the journey finish, then folds itself away: a day after the last task passed, the call page opens without it. It is never lost — a green route icon appears in the breadcrumb bar at the top of the page, next to the heart and the user guide icon, and clicking it shows the finished journey again (clicking it again puts it away).

Each task in the bar has a mark:

| Mark | Means |
|---|---|
| ✓ | done |
| **●** | **we are here**: the call is waiting on this task, it is not done yet |
| ○ | later; not reached yet |
| **↺** | **back here**: this task was done, but something was undone, so it must be done again |
| n/a | this call doesn't need the task (hover to see why) |

### The two journeys

Your company has two journeys. **Full: Notify Investors** is the default for new calls; **Light: Record Only** is used for calls created by the call importer, which are never approved or notified in CapHive. A company admin can change which one new calls get, add an approval step (for example a CFO sign-off) or remove tasks, under the [workflow templates](/workflow_templates).

```mermaid
flowchart LR
    A["Create remittances"] --> B["Add call notice template"] --> C["Generate notices"] --> D["Approve notices"]
    D --> E["Review email"] --> F["Check preview"] --> CFO["CFO sign-off"] --> G["Approve call"] --> H["Send notices"]
    H --> I["Collect payments"] --> J["Verify remittances"] --> K["Allocate units"]
```

| Task (Full) | Done when | Not applicable when | Moves back when |
|---|---|---|---|
| Create remittances | every commitment in the call's closes with a committed amount has a remittance (or, for an Upload call, the remittance upload has finished), or someone clicked **Mark reviewed** with a reason while some were missing | — | the call's percentage, amount, closes or date change: run **Recompute Call**; after a review, a new remittance is created |
| Add call notice template | the fund has a call notice template | the call is imported or set not to notify | the fund's template is removed |
| Generate notices | every investor who is emailed has a notice; an investor with unverified KYC gets none, and the panel says so (unless the template allows it) | as above | Recompute Call ran after the notices were made |
| Approve notices | every generated notice is approved on the Documents screen | as above | a notice is unapproved |
| Review email | someone clicked **Mark reviewed** | not notifying, or notices already sent | the call's or fund's capital call email is edited |
| Check preview | someone clicked **Mark reviewed** | as above | as above |
| CFO sign-off | an approver on the step approves (any one of them) | no approver has been picked on the step yet | earlier work is undone after the sign-off (the sign-off is reset) |
| Approve call | the call is approved | the call is imported | the call is unapproved |
| Send notices | every investor who should be emailed has been sent the notice | not notifying | a notice is marked unsent |
| Collect payments | every remittance has collected what it calls | — | a payment is deleted |
| Verify remittances | every remittance is verified | — | a remittance is unverified |
| Allocate units | every verified remittance has fund units | the call has no unit prices | units are removed |

```mermaid
flowchart LR
    A["Create remittances"] --> I["Collect payments"] --> J["Verify remittances"] --> K["Allocate units"]
```

**Light: Record Only** has just these four tasks, with the same rules.

### The CFO sign-off

The Full journey includes a **CFO sign-off** approval step before **Approve call**, set up with no approver. To use it, a company admin opens the Full journey under the [workflow templates](/workflow_templates), edits the **CFO sign-off** step and picks the approver(s); any one approval passes it, and a rejection sends the call back a step. Until someone is picked the step shows as n/a ("No approver set"), so no call waits on it. Approvers are fixed when a call's journey starts, so picking them affects calls created afterwards; to drop the step, delete it from the template.

### When an investor is left out of a call

**Create remittances** shows how many remittances exist, for example "11 of 12 remittances created".

- If an investor should be in the call, click **Generate Remittances** (in the panel or the **Actions** dropdown). It creates every missing remittance and leaves the existing ones unchanged; its confirmation says how many it will create.
- If the investor is deliberately left out (their remittance was deleted), click **Mark reviewed**, type a reason and **Save**. The task is ticked; hovering it shows who reviewed it and why.
- The review stops counting when a new remittance is created on the call, a new investor joins without one, or the call's figures change; the task then asks again. Deleting another remittance doesn't end it.
- After a figures change, run **Recompute Call** first. If a remittance is still missing, the panel says "Mark reviewed is available after Recompute Call".
- **Recompute Call** recalculates existing remittances only; it never creates missing ones.

### When work is undone

If someone undoes earlier work (unapproves the call, unapproves a notice, regenerates notices, marks a notice unsent, unverifies a remittance, changes the call's figures or date, runs Recompute Call, or edits the call email) the journey moves back at once and shows ↺. Sign-offs on **later** tasks that were given before the change are reset, because they no longer cover the current figures; approvers whose sign-off was reset get an email. A company admin can tick **Keep sign-off when moved back** on an approval step to opt it out.

### Reminders

When a task stays current longer than its reminder interval (2 days by default), the person who created the call (or the owner set on the task) gets a reminder email naming the task and what is missing, at most 3 times for that task. If several records are waiting on the same person, they get one combined email. Approvers of an approval step are reminded as they are today. The panel also shows how long the current task has been waiting.

---

## Creating a Capital Call

Open a **Fund**, choose **Cash Flows ▾ → Calls** and click **New Call**.

### Required information

| Field | What to enter |
|-------|---------------|
| **Name** | A unique label for this call within the fund (e.g. "Drawdown 3 - Q2 2026"). Duplicates are not allowed. |
| **Call Date** | The date the call is issued. Defaults to today. Also used as the default exchange-rate date. |
| **Due Date** | The deadline by which investors must pay. Defaults to two weeks out. |
| **Call Basis** | How each investor's amount is worked out - see [Call Basis](#how-each-investors-amount-is-calculated-call-basis). |
| **Fund Closes** (form label **Applicable To**) | Which closing rounds this call applies to. Required for every basis except "Upload". |
| **Percentage Called** | For the "Percentage of Commitment" basis, the percentage of each investor's commitment to draw (cannot exceed 100%). |

### Optional settings

| Field | What it does |
|-------|--------------|
| **Notes** | Internal notes, not shown to investors. |
| **Send Call Notice** | Whether **Send Notification** (after approval) is allowed to email investors at all. Default **Yes**. |
| **Send Payment Notification** | Email investors when their payment is received and confirmed. Default **Yes**. |
| **Generate Remittances** | Automatically create one remittance per investor on save. Default **Yes**; not on the form, so it can only be set to No through the call import. |
| **Remittances Verified** | Create remittances already marked as paid and verified - useful for loading historical calls that were settled long ago. Set only through the call import. |
| **Call Fees** | Fees to include in the call - see [Adding Fees](#adding-fees-to-a-call). |
| **Unit Prices** | The per-unit price and premium for each unit class, used when allocating fund units. |

### Rules to keep in mind

- The call name must be unique within the fund.
- Both Call Date and Due Date are required.
- Percentage Called cannot exceed 100%.
- Fund Closes must be chosen for every basis except "Upload".
- At least one commitment in the fund must belong to the call's fund closes ("All" means any commitment in the fund). This applies to every basis, including "Upload", and to calls created by import. Otherwise the call is not saved and you see: *"No commitments in this fund apply to this call. Add commitments for the selected fund closes before creating a capital call."* Editing an existing call is not checked.
- If you later change the percentage, total amount or fund closes, the system re-runs generation for any folio still missing a remittance; existing remittances are not recalculated (use **Recompute Call**).
- **Excluded investors** and **Other investors make up any shortfall** are set when the call is created and can't be changed afterwards - see [Excluding Investors From a Call](#excluding-investors-from-a-call).
- On calls created since this feature was released, nobody is called above their undrawn commitment (their commitment minus what other calls have already called). Older calls keep their amounts, even when recomputed.

---

## How Each Investor's Amount Is Calculated (Call Basis)

The **Call Basis** decides how the fund's draw is split among investors. There are three approaches.

### Option 1 - Percentage of Commitment

The most common method: call the same percentage of every investor's commitment.

> **Investor's call = Percentage Called × Committed Amount, plus any fees.**

You enter one percentage (say 25%), and each investor is asked for that share of what they committed. Different closes can be called at different percentages - see the next section.

**Example:** an investor who committed $4,000,000, called at 25%, owes **$1,000,000** before fees.

### Option 2 - Investable Capital Percentage (account-entry basis)

Used when each investor's share should follow a stored ratio rather than a flat percentage of commitment - for example their share of *investable* capital after excused or defaulting investors are removed.

> **Investor's call = Investor's stored share % × Total Amount To Be Called, plus any fees.**

You set one **Total Amount To Be Called** for the whole fund, and each investor's share comes from their most recent "Investable Capital Percentage" figure on or before the due date. If an investor has no such figure, their call is zero.

### Option 3 - Upload

For when amounts are decided outside the system (e.g. supplied by a fund administrator).

- Nothing is calculated automatically.
- You upload a spreadsheet with each investor's exact call amount, fees, and any investment amount.
- The figures from the file are used exactly as given.

```mermaid
flowchart TD
    A{How are amounts decided} -->|Flat percentage of commitment| B[Percentage of Commitment]
    A -->|Follows a stored ratio| C[Investable Capital Percentage]
    A -->|Decided externally| D[Upload a spreadsheet]
```

---

## Calling Different Closes at Different Rates

A fund often closes in several rounds. Later investors may be "trued up" so that, over time, everyone reaches the same called percentage - which means a single call can apply different rates to different closes.

- When you select specific closes, only investors in those closes receive a remittance.
- You can give each close its own percentage.

**Example:**

| Fund Close | Percentage Called |
|------------|-------------------|
| First Close | 25% |
| Second Close | 10% |
| Third Close | *not included in this call* |

Selecting **All** applies one percentage to every investor in the fund.

---

## Excluding Investors From a Call

Sometimes an investor must sit out one call - for example an LP with excuse rights for a deal, or one barred from a sector. On **New Call**, step **3. Call Basis & Amounts**, pick them in **Excluded investors**. They get no remittance in that call, so no call notice, reminder or generated document for it either. The field is not shown for **Upload** calls, where the uploaded sheet already decides who pays.

### Who covers the excluded investor's share

Leaving someone out leaves a gap: the amount they would have paid. The checkbox **Other investors make up any shortfall** decides what happens to it:

| Checkbox | What happens | Example (₹10 cr call, C's share ₹2 cr) |
|----------|--------------|----------------------------------------|
| Ticked | The others cover the gap in proportion to their own share | A ₹5.00 cr, B ₹3.75 cr, D ₹1.25 cr - total stays ₹10 cr |
| Not ticked | Everyone else pays their normal share; the gap is reported as a shortfall | A ₹4.00 cr, B ₹3.00 cr, D ₹1.00 cr - total ₹8 cr, shortfall ₹2 cr |

The checkbox starts ticked for **Investable Capital Percentage** calls (you typed in the amount you need) and unticked for **Percentage of Commitment** calls (a "10% call" normally means 10% for everyone). Once you tick or untick it yourself, switching the call basis keeps your choice. It only appears when there is a shortfall to decide about.

### Nobody is called above their undrawn commitment

On calls created since this feature was released, an investor's amount is never more than their undrawn commitment - what is left of their commitment after other calls. If covering a gap would push someone over, they are capped and the amount cut is passed to the investors who still have room (checkbox ticked) or reported as a shortfall (not ticked). If nobody has room left, the remainder shows as "no investor has undrawn commitment left". This applies even when nobody is excluded.

### Seeing how each amount was worked out

- **Before saving:** step 3 shows an **Allocation preview** that updates as you change the basis, closes, percentages, amount or exclusions, with the line beside the checkbox saying whether the total stays or drops and why.
- **On the call page:** a line above the tabs says who is excluded and whether the others make up the shortfall, with a **See the Allocation tab** link. The **Edit** form shows the same read-only, in step 1 and step 3.
- **On the call:** an **Allocation** tab lists every investor with their **Base** (normal share), **+ Excluded share**, **− Cap cut**, **+ Capped share** and **= Final** amount, plus their own % of commitment. A column appears only when it changed someone's amount. Hover over the ⓘ next to a final amount to see that investor's working step by step, and read **How these amounts were worked out** above the table for the call's rules. Cards at the top count the excluded and capped investors and show how much was called and how much went uncalled; the search box filters by investor name or folio. It appears only when someone was excluded or capped.
- **On a remittance:** a **How this amount was worked out** card adds the lines up to **Capital called**. Investors viewing their own remittance see "other investors" instead of other investors' names.

---

## Adding Fees to a Call

Call fees let you bundle charges - such as management fees - into a capital call. Each fee is attached to the call and worked out per investor.

### Fee types

| Fee type | How it behaves |
|----------|----------------|
| **Fees Part Of Capital** | Added into the investor's call amount. Counts toward the money they transfer and toward called capital. |
| **Other Fees** | Charged in addition to the call amount and shown as a separate line (e.g. a late-payment charge). |
| **Investment Amount** | A portion of the call earmarked as a direct investment. Added alongside capital fees. |

### How a fee amount is found

The standard approach links a fee to a **named charge** already recorded against each investor. You give the fee a **name**, a **start date**, and an **end date**, and the system adds up every matching charge dated within that window. This is how recurring management fees and one-off upfront fees are typically applied.

> For unusual fee arrangements, your CapHive support team can configure a custom calculation on your behalf. Day-count management-fee calculations are supported.
> A fee set up this way (a formula fee) is changed or deleted by CapHive support only: on the call's edit form its Notes show read-only, marked **Formula — support only**, with no delete button. You can still edit the call's other fees as usual.

### Fee transparency

For every investor, the system keeps a full breakdown of exactly which charges made up each fee - name, date, and amount - so any fee figure can be traced back to its components if an investor queries it.

---

## Generating Investor Remittances

When you save a capital call (or change its percentage or total), the system creates one **remittance** per eligible investor.

### Who is "eligible"

An investor receives a remittance when:

- Their commitment belongs to one of the call's selected fund closes, **and**
- They are not one of the call's **Excluded investors**, **and**
- They don't already have a remittance for this call. (Generation never creates duplicates - running it again is safe.)

### Generation options

| Setting | Result |
|---------|--------|
| **Generate Remittances = Yes** | Remittances are created automatically when you save (default). |
| **Generate Remittances = No** (import only) | You add remittances yourself, manually or by upload. |
| **Remittances Verified = Yes** (import only) | Remittances are created already verified and marked Paid, with a matching payment recorded. Use this only for loading settled, historical calls. |

> **Tip:** generation runs in the background. The capital call page shows its progress and lists the remittances by itself when they are ready.

---

## Generating and Approving Call Notices

A **call notice** is the personalised letter each investor receives telling them how much to pay and by when. Notices must be produced and approved *before* you approve the call.

### Producing notices

**For the whole call:** open the call and choose **Actions → Generate Documents**. The system creates one notice per investor in the background using your fund's **Call Template**.

**For a single investor:** open that remittance and choose **Actions → Generate Documents**.

### Prerequisites

- A document template tagged **"Call Template"** must exist for the fund (or for the specific commitment). Add one with the fund's **Actions → Fund Setup → New Template**; see [Document Templates](document_templates_user_guide).
- The investor must have a verified **KYC record**. A template with **Generate only when KYC is verified** unticked also covers investors whose KYC is not verified yet, but never one with no KYC at all.
- If your fund is set to send notices "per KYC", investors with several folios receive a single combined notice instead of one per folio.

### Approving each notice

Every generated notice must be reviewed and **approved** individually:

1. Open a remittance and go to its **Documents** tab.
2. Read the notice and click **Approve**.
3. Repeat for every investor.

Only **approved** notices are attached to the investor email. Requiring explicit approval guarantees a person has reviewed each letter before it reaches an investor. Any notice left unapproved will block the call's approval.

---

## Approving the Capital Call

Approval is the formal "go" step. Sending the call notice to investors is a
**separate step you trigger afterwards** — see [Sending the Call Notice](#sending-the-call-notice)
below.

### Before you approve, confirm

1. Notices have been generated and **every** one is approved.
2. The due date, amounts, and investor list are correct - investors are not re-notified automatically if they change afterwards.

### Approving

1. Open the capital call.
2. Choose **Actions → Approve**.
3. The system checks that all notices are approved. If any are outstanding, approval is blocked with a clear message and you'll need to approve those notices first.
4. Once approved, the call records who approved it. No email goes out yet.

> **If Approve is greyed out:** your organisation may have a review workflow configured for capital call approvals. If so, this call must complete that review before Approve becomes available again. Check the call's Workflow tab to see the review's current status — see the [Workflow Templates guide](workflow_templates_user_guide.md) for details.

### What happens on approval

- The approved call becomes visible to investors in their portal, and remittances become eligible for **Verify**.
- **Generate Documents** and **Approve** disappear; **Send Notification**, **Allocate Units** (when unit prices are set) and **Unapprove** (approvers only) appear. **Edit**, **Delete** and **Recompute Call** stay available, so treat an approved call with care.
- Nothing is emailed to investors yet — that happens when you separately choose **Send Notification** (below).

If a notice needs correcting after approval, an approver can choose **Actions → Unapprove** (so **Generate Documents** is available again), regenerate and re-approve the notices, and approve the call again. Unapproving undoes nothing else, and investors who were already sent the original notice keep it.

### Maker–checker: a second person approves

Your company can require that **the person who prepared a call cannot approve it** — a second approver must. A company admin switches this on in the entity settings (**Approvals → Require a second person to approve capital calls and distributions**). It is **off** for every company until switched on, so nothing changes until you choose it.

**Who counts as a preparer** (shown on the call page as **Prepared by**, with an ⓘ that explains it):

| Action | Makes you a preparer? |
|---|---|
| Creating the call (form, API) or importing it | Yes |
| Changing a figure: percentage called, amount, closes, call date, call basis, fee formulas, unit prices | Yes |
| Changing a remittance's call amount or fees, deleting a remittance, or changing a fee line | Yes |
| Clicking **Recompute Call** when the fees actually change | Yes |
| Editing the name, notes, custom fields or notification switches | No |
| Recording a payment or verifying a remittance | No |
| CapHive support acting as one of your users | The support person is recorded, not your user |

**With maker–checker on:**

1. A preparer opens **Actions** and sees **Approve** greyed out. Hovering over it says *"You prepared this call, so another approver must approve it (maker–checker is on)."*
2. They choose **Actions → Request approval**. A popup lists who will be emailed (every approver with access to the fund who did not prepare the call), reminds them they can't approve it themselves, and confirms that nothing else changes. **Proceed** sends an email and a bell alert to each of those approvers.
3. One of them opens the call (the email has an **Open call** button) and approves it as usual. The usual checks still apply: notices must be approved and validation rules must pass.
4. If someone changes the call's figures **after** it was approved, the approval is **withdrawn** in the same save. The person who made the change sees *"Its approval was withdrawn because the figures changed — another approver must approve it again."*, and the approvers and preparers are told. Notices already emailed to investors are not recalled.

**Not affected:** Unapprove (any approver may still unapprove), generating and approving notices, Send Notification, recording payments, verifying remittances, a new commitment's remittance added to an already-approved call, and open-ended fund settlements (approved by the system).

**With maker–checker off** (the default), a preparer may approve their own call exactly as before; the page then labels it *"Yes · by Sam Mehta (also prepared it)"* so a self-approval is visible in review.

**Switching maker–checker off is announced:** every other company admin and approver of the company gets an email and a bell alert saying who switched it off and when, so the control can't be removed quietly.

---

## Sending the Call Notice

Once a call is approved, notifying investors is a deliberate second step.

1. Open the approved capital call.
2. Choose **Actions → Send Notification**.
3. Confirm in the dialog. It tells you whether an email will actually go out (it won't if **Send Call Notice** is off for this call) and links to see who will be notified.
4. Investors with an outstanding remittance receive their notice email, with the approved notice document attached, unless that investor is set to skip notices.

Clicking **Send Notification** again is safe — investors already notified are not emailed a second time; it only reaches investors who haven't received their notice yet. Use the **Capital Call Reminder** button on the call's **Remittances** tab (see [Investor Notifications](#investor-notifications)) if you want to re-send to investors already notified.

> **Sandbox mode:** if your organisation has Sandbox Mode turned on for this entity, the confirmation dialog warns you that the email will go to the sandbox address list instead of the real investors. The same warning appears when sending a notice from an individual remittance.

---

## Understanding Remittances

A remittance is one investor's record for one capital call. It shows:

- **Call Amount** - what they owe (base call + capital fees + any investment amount).
- **Other Fee** - anything charged separately.
- **Collected Amount** - how much has come in so far.
- **Outstanding Balance** - Call Amount + Other Fee − Collected Amount.
- **Status** - Pending, Paid, Overdue, or Overpaid.

### Key fields

| Field | What it tells you |
|-------|-------------------|
| **Folio ID** | The investor's account in this fund. Appears once per call. |
| **Call Amount** | Total to be transferred (base + capital fees + investment amount). |
| **Capital Fee** | The fee portion bundled into the call amount. |
| **Other Fee** | Anything charged on top of the call amount. |
| **Investment Amount** | Portion of the call earmarked as a direct investment. |
| **Collected Amount** | Running total received. |
| **Outstanding Balance** | What is still owed. |
| **Committed Amount** | The investor's commitment captured at the time the remittance was created. |
| **Remittance Date** | The date used for currency conversion (defaults to the call date). |
| **Payment Date** | The date of the most recent payment received. |
| **Verified** | Whether the team has confirmed receipt. |
| **Notification Sent** | Whether the notice email has gone out. |
| **Arrear Amount** | Any unpaid balance carried over from an earlier call. |
| **Percentage** | The effective percentage of commitment this call represents for the investor. |

### Two currencies, always

Every remittance keeps amounts in two currencies:

- **Folio currency** - the currency the investor committed and pays in. This is what they actually wire.
- **Fund currency** - the fund's base currency, used for fund-level totals. Converted using the exchange rate on the remittance date.

---

## The Remittance Status Lifecycle

```mermaid
flowchart TD
    A[Remittance created] --> B[Pending - not yet verified,<br/>or still owing before due date]
    B -->|Team verifies| D{Outstanding balance}
    D -->|Fully paid, within rounding| E[Paid]
    D -->|Paid more than owed| F[Overpaid]
    D -->|Still owing, due date ahead| B
    D -->|Still owing, due date passed| C[Overdue]
```

| Status | When it applies |
|--------|-----------------|
| **Pending** | Not yet verified (whatever the due date), or verified but still owing with the due date still ahead. |
| **Overdue** | Verified, still owing, and the due date has passed. |
| **Paid** | Verified and settled (a small rounding tolerance is allowed so tiny currency differences don't block "Paid"). |
| **Overpaid** | Verified, but more was received than was owed. |

A daily background process re-checks **Pending** remittances and flips **verified** ones that still owe money to **Overdue** once their due date passes. Unverified remittances stay Pending whatever the due date, so verify partial payments if you want the overdue list to be accurate.

---

## Recording Investor Payments

A payment records actual money received from an investor. A remittance can have several payments if the investor pays in instalments.

### Adding a payment

1. Open the remittance.
2. On its **Payments** tab, click **New Payment**.
3. Enter:

| Field | What to enter |
|-------|---------------|
| **Amount (Folio Currency)** | The amount received, in the investor's currency. This is the main figure. |
| **Payment Date** | When the money was received. |
| **Reference No** | Bank or transaction reference. Must be unique within the fund. |
| **Notes** | Optional internal notes. |
| **Payment Proof** | Attach a bank statement, confirmation, or screenshot. |

### How currency is handled

- Enter the amount in the **folio (investor) currency**.
- The system converts it to the **fund currency** using the exchange rate on the payment date.
- If you supply both currency amounts yourself (typically via import), conversion is skipped.

### Effect on the remittance

- The **Collected Amount** updates automatically - no manual recalculation.
- The remittance's payment date moves to match the most recent payment.
- Adding, editing or deleting a payment un-verifies the remittance, so it must be verified again.

### Deleting a payment

A payment **cannot be deleted** once fund units have been allocated against it. Adjust or remove the unit allocation first. Reference numbers must stay unique within the fund.

---

## Verifying a Remittance

Verification is the team's confirmation that the money arrived and the figures are right.

### To verify

1. Open the remittance.
2. Choose **Actions → Verify** (the call must be approved first).
3. The system recalculates the call amount, updates the status (Paid / Overpaid / Pending / Overdue) and - if enabled - emails the investor a payment-received confirmation. Fees are not recalculated on verify; use **Recompute Call** for that.
4. Choosing **Unverify** removes verification (it's a toggle).

To verify many remittances at once, see [Bulk Actions on Remittances](#bulk-actions-on-remittances).

### Automatic re-check on new payments

When you add, edit or delete a payment on an already-verified remittance, the system **un-verifies** it so someone reviews the new total before re-confirming. Just re-verify once you've checked the updated figure.

---

## Bulk Actions on Remittances

There are two places to act on many remittances at once.

### Verify Pending Remittances (on a capital call)

Open the call (Sidebar → [**Funds → Funds**](/funds), open the fund, **Cash Flows ▾ → Calls**, click the call); on its **Remittances** tab click **Verify Pending Remittances**. The button appears only when the call is approved, you have update access on the call, and at least one of its remittances is unverified. It opens a dialog that:

- counts the **Eligible** remittances (unverified, with a collected amount greater than 0) and the **Not Eligible** ones (unverified, nothing collected yet — these are always excluded);
- lets you pick specific remittances in **Select Remittances to Verify**, or leave it blank to verify all eligible ones;
- tells you whether payment notifications will be sent (they are only when the call's **Send Payment Notification** is on).

Click **Verify Remittances** (disabled when nothing is eligible). Each selected remittance is verified exactly as **Actions → Verify** would do it — the call amount is re-derived and the status becomes Paid, Overpaid, Pending or Overdue, fees are not recalculated — and a payment-received email goes out for each not-yet-confirmed payment when notifications are on. Already-verified remittances are never touched.

### Bulk Actions on the remittance search page

The [remittance search page](/capital_remittances) lists remittances across all your funds; employees also reach it from the **Remittances** tile at the top of Sidebar → [**Funds → Funds**](/funds). Apply a filter (for example by capital call, commitment or investor) and a **Bulk Actions** dropdown appears; it is not shown on an unfiltered list, nor on a call's or commitment's **Remittances** tab.

| Action (exact label) | What it does | Shown when |
|---|---|---|
| **Toggle Verify** | Flips each remittance: unverified ones become verified (status recalculated, payment-received emails sent as for a single **Verify**) and verified ones become unverified (status back to Pending). Despite the "verify each remittance" confirmation text, it does **not** leave verified rows alone, and it does not check the call's approval the way the single **Verify** button does — filter to unverified remittances of approved calls first. | A filter is applied |
| **Mark Notification Unsent** | Sets **Notification Sent** to No on each remittance, so the next **Send Notification** on the call includes those investors again (for example after a correction or a bounced email). Nothing is emailed. | A filter is applied |
| **Mark Notification Sent** | Sets **Notification Sent** to Yes on each remittance, so **Send Notification** skips those investors (for example when they were notified outside CapHive). Nothing is emailed. | A filter is applied |

Both entry points apply to **every** matching remittance — on the search page that includes rows on other pages — and run in the background: you see "Bulk Action started, please check back in a few mins.", an in-app alert per remittance, and a final "*action* completed for N records" alert. Remittances that fail to save (for example a validation error) are counted in that alert and emailed to you. To undo, run **Toggle Verify** again on the same filtered set (emails already sent are not recalled), or run the opposite **Mark Notification** action; the notification flag changes are not written to the remittance's audit trail.

---

## Working Across Currencies

The system fully supports investors paying in different currencies from the fund's own.

```mermaid
flowchart LR
    A[Folio currency - what the investor pays] -->|rate on remittance date| B[Fund currency - fund-level totals]
    B -->|rate on payment date| C[Tracking currency - cross-fund reporting, optional]
```

- **Folio currency** - set on the commitment; everything investor-facing uses it.
- **Fund currency** - the fund's base currency; fund totals roll up here.
- **Tracking currency** - an optional reporting currency for dashboards that span multiple funds.

Amounts are stored and shown in each relevant currency, so you never have to convert by hand.

---

## Investor Notifications

The system can email investors automatically at key moments.

### Call notice

- **Sent when:** you choose **Send Notification** on an approved call (if **Send Call Notice** is on) — see [Sending the Call Notice](#sending-the-call-notice). The call must be approved first; none of the notifications on this page can be sent for a call that isn't approved yet.
- **To:** each investor with an outstanding remittance who hasn't already been notified, unless their commitment has the `skip_doc_gen` custom field set to Yes.
- **Contains:** the fund and call name, the approved notice document, and any documents you attached manually. A custom subject and body are used if a notification template applies (see [Custom Notification Templates](#custom-notification-templates) below).

**Reminders:** click **Capital Call Reminder** on the call's **Remittances** tab to re-send straight away to everyone still Pending or Overdue (except `skip_doc_gen` commitments); it ignores **Send Call Notice** and does not check whether the original notice was sent. You can also remind a single investor with **Actions → Send Call Reminder** on their remittance. Once a notice has been sent to an investor, later sends from that investor's remittance are treated as reminders automatically.

### Payment-received confirmation

- **Sent when:** a remittance is verified. A payment added to an already-verified remittance un-verifies it, so its confirmation goes out when the remittance is verified again.
- **To:** the investor.
- **Conditions:** the call is approved, **Send Payment Notification** is on, the remittance is verified, the payment is positive, and a confirmation hasn't already been sent for that payment.

### Skipping notices for an investor

Set the commitment custom field `skip_doc_gen` to Yes (there is no separate "Skip Call Notice" toggle) to exclude that investor from notice generation, call and reminder emails - handy for internal or fund-of-funds investors who don't need these communications.

### Correcting the notification status on a remittance

Each remittance tracks whether its call notice has been sent (shown as **Notification Sent** on the remittance). This flips to Yes automatically the first time a notice goes out, and it's what decides whether the button on that remittance offers to send the initial notice or a reminder. If it's ever wrong — for example a notice was sent outside the system, or a bounced email needs to be resent as if it were new — open the remittance and edit **Notification Sent** directly. To correct many at once, filter the [remittance search page](/capital_remittances) and use **Bulk Actions → Mark Notification Unsent** or **Mark Notification Sent** (see [Bulk Actions on Remittances](#bulk-actions-on-remittances)).

### Notification summary

| Event | Trigger | Who receives it | Controlled by |
|-------|---------|-----------------|---------------|
| Call issued | "Send Notification" clicked on an approved call | Investors with outstanding remittances, not yet notified | Send Call Notice + `skip_doc_gen` |
| Reminder | "Capital Call Reminder" clicked | Pending / Overdue investors | `skip_doc_gen` only |
| Single reminder | "Send Call Reminder" on a remittance | One investor | Send Call Notice + `skip_doc_gen` |
| Payment received | Remittance verified | The investor | Send Payment Notification |

All four require the capital call to be approved first.

### Custom Notification Templates

By default, the call notice, reminder, and payment-received emails use the system's standard wording. You can replace that wording with your own, at two levels:

- **A fund-wide default** — open the fund, go to its **Notifications** tab, and choose **New Call Notification** from the **New Notification** menu. This template becomes the default for whichever email you select (call notice, reminder, or payment confirmation) across **every call in that fund** that doesn't already have its own override.
- **A call-specific override** — open a specific call, go to its own **Notification** tab, and create a notification the same way. This applies only to that one call, for the email you select.

A call's own template, when one exists, always takes priority over the fund's default for that same email. If you set up a call-specific template for an email that already has a fund-wide default, the form warns you that saving it will override the fund's default for that call.

```mermaid
sequenceDiagram
    participant Call as Capital Call
    participant Fund

    Note over Call,Fund: An email is about to be sent (call notice, reminder, or payment confirmation)
    alt This call has its own template for this email
        Call-->>Call: Use the call's own template
    else No template on the call
        Fund-->>Fund: Does the fund have a default template for this email?
        alt Yes
            Fund-->>Call: Use the fund's default template
        else No
            Call-->>Call: Use the standard system wording
        end
    end
```

In the template, **For Notification** picks the email: **Notify capital remittance** (call notice), **Reminder capital remittance** (call reminder) or **Notify capital remittance payment** (payment received). Call notice and reminder emails always attach the approved notice and any manually uploaded documents. For placeholders, attachments and the other template fields, see [Custom Notifications](custom_notifications_user_guide).

---

## Allocating Fund Units

If your fund issues units to investors based on the capital they contribute:

- **For the whole call:** open the approved call and choose **Actions → Allocate Units** (shown when unit prices are set).
- **For one investor:** open the verified remittance and choose **Actions → Allocate Fund Units**.

How much is allocated:

- If the investor has paid **at least** the full call amount, units are allocated for the **call amount** (you can't allocate more than was called).
- If they've paid **less**, units are allocated for the **amount actually collected**.
- Already-allocated amounts are tracked, so partial allocations can build up over time as more money arrives.

Once units are allocated against a payment, that payment can't be deleted until the allocation is undone - and the remittance can't be deleted while any of its payments have units.

---

## Refreshing Fees After a Change

If you correct or backdate the charges behind a fee *after* remittances exist, those remittances can show stale figures. Use **Recompute Call** (sometimes called Refresh Fees) to bring them up to date.

1. Open the capital call.
2. Choose **Actions → Recompute Call**.
3. The system re-reads the charges in each fee's date range, recalculates fees and call amounts, and updates every status.
4. If anything goes wrong, the person who triggered it receives an email with the details.

> **Before refreshing:** if investors have already been told their amounts, decide whether they need to be re-notified of the change. Recompute Call stays available on approved calls, and investors are not notified by it.

---

## Importing Calls, Remittances and Payments

You can bulk-load data from spreadsheets. This is mainly for onboarding historical activity or working from an administrator's file.

### Importing capital calls

Each row creates a call. Key columns: Fund, Name (unique per fund), Percentage Called (comma-separated for multiple closes), Due Date, Call Date, Fund Closes (blank means All), Generate Remittances (Yes/No), Remittances Verified (Yes/No), Call Basis, optional Unit Price/Premium, Send Call Notice, and Send Payment Notification.

- A duplicate call name in the same fund is rejected.
- If you list several closes and several percentages, they pair up in order (First Close → first percentage, and so on).
- You can include an **Exchange Rates** sheet to set rates for multi-currency funds.

### Importing remittances

Key columns: Fund, Capital Call, Call Amount in folio currency (inclusive of capital fees), Capital Fees, Other Fees, optional fund-currency overrides, Investment Amount, Remittance Date, Verified, and Folio No. Each row is matched to the investor through the Folio No, so a commitment must already exist in that fund under the given folio. Imported remittances use the "Upload" basis.

### Importing payments

Key columns: Fund, Capital Call, Amount (folio currency), Currency, optional fund-currency amount, Folio No *or* Virtual Bank Account, Verified, Reference No, Payment Date, Notes, and Update Only. Each row is matched to the investor through the Folio No (or Virtual Bank Account).

- Either a Folio No or a Virtual Bank Account is required.
- The currency must match the investor's commitment currency.
- Reference numbers must be unique within the fund.
- An identical payment (same fund, remittance, amount, reference, and date) won't be duplicated.
- With **Update Only = Yes**, rows that don't match an existing payment are skipped.
- **Verified = Yes only works on an approved call.** Verifying requires approval, the same rule that
  greys out the Verify action on screen. If the call isn't approved the payment is still imported —
  the remittance just stays unverified, the row is marked *Success with warnings* in the Results
  file, and the import finishes with a warning naming the calls involved. Approve the call and
  verify the remittances (the **Verify Pending Remittances** bulk action does the lot); there's no
  need to re-upload the file. Note that **Verified** on the *remittance* import behaves differently
  — it creates the remittance already verified, so it works even before approval, which is what
  makes it usable for loading long-settled historical calls.
- **Use the same Verified value on every row for a folio.** Verified belongs to the remittance, not
  to the individual payment, so if you upload three payments for one folio all three rows must
  agree. Rows that disagree leave that remittance unverified and are flagged in the Results file —
  verify it from the screen once the payments are in.

---

## Worked Example, End to End

**Setup**

- Fund: *Acme Growth Fund I*, base currency **USD**.
- Three investors:

| Investor | Close | Commitment | Folio currency |
|----------|-------|-----------|----------------|
| Northwind LP | First Close | $5,000,000 | USD |
| Briar Capital | First Close | $3,000,000 | USD |
| Kestrel Family Office | Second Close | $2,000,000 | EUR (committed €1,850,000) |

**The call**

The fund issues "Drawdown 2", basis *Percentage of Commitment*, calling **First Close at 20%** and **Second Close at 12%**, plus a **1% management fee** as *Fees Part Of Capital*.

**Resulting remittances**

| Investor | Base call | Management fee (1% of commitment) | Total call amount |
|----------|-----------|-----------------------------------|-------------------|
| Northwind LP | 20% × $5.0M = $1,000,000 | $50,000 | **$1,050,000** |
| Briar Capital | 20% × $3.0M = $600,000 | $30,000 | **$630,000** |
| Kestrel (in EUR) | 12% × €1.85M = €222,000 | €18,500 | **€240,500** |

Kestrel pays in euros; their **€240,500** is also shown in USD on the fund's books using the exchange rate on the remittance date.

**Payment and status**

- Northwind wires $1,050,000 → after verification, status **Paid**.
- Briar wires only $600,000 → outstanding $30,000; after the due date it shows **Overdue** until the balance arrives.
- Kestrel wires €240,600 (slightly too much) → after verification, status **Overpaid** by €100.

**Capital raised on this call:** $1,050,000 + $600,000 + USD-equivalent of €240,500.

---

## Quick Calculation Reference

These are the same calculations described above, gathered in one place for reference.

**Percentage-of-commitment call**

> Call amount = (Percentage ÷ 100) × Committed amount + Capital fees + Investment amount

**Account-entry (Investable Capital %) call**

> Call amount = Total amount to be called × (Investor's stored share ÷ 100) + Capital fees + Investment amount

**Upload call**

> Call amount is taken from the file; the effective percentage is back-calculated as Call amount ÷ Committed amount (capped at 100%).

**Outstanding balance**

> Outstanding = Call amount + Other fee − Collected amount

**Percentage raised (call level)**

> Percentage raised = Collected amount ÷ Call amount × 100

**Status (after verification)**

> Fully paid → **Paid** · Paid more than owed → **Overpaid** · Still owing, due date past → **Overdue** · Still owing, due date ahead → **Pending**

Fund-, call-, and commitment-level totals (called and collected) are kept in step automatically as remittances and payments change - you never tally them by hand.

---

## Frequently Asked Questions

**Why is Approve greyed out on my capital call?**
Your company has maker–checker switched on and you prepared this call: you created or imported it, or changed its figures or a remittance's amount. Hover over Approve to see the reason, then use **Actions → Request approval** so an approver who did not prepare it is emailed. See [Maker–checker: a second person approves](#maker-checker-a-second-person-approves).

**Who gets the Request approval email, and what happens if there is nobody?**
Every active user with the Approver role and edit access to the fund who did not prepare the call. If nobody qualifies, nothing is sent and the message says to give a colleague the Approver role and fund access, or to switch maker–checker off. You can ask again after an hour.

**Why was my call's approval withdrawn?**
With maker–checker on, changing a figure of an approved call (percentage, amount, closes, call date, fees, a remittance's amount, or a fee line) withdraws the approval in the same save, so the approval always covers the figures investors receive. An approver who did not change them must approve it again.

**Does editing the call name or recording a payment withdraw the approval?**
No. Names, notes, custom fields, notification switches, recording payments, verifying remittances and a late commitment's new remittance never withdraw an approval or make you a preparer.

**What does "(also prepared it)" next to Approved mean?**
The approver was also one of the call's preparers — a self-approval. It is allowed while maker–checker is off and is shown so reviewers and auditors can see it.

**What is the step bar at the top of a capital call?**
It lists every task the call goes through and marks each one: ✓ done, ● the task the call is waiting on now, ○ later, ↺ done before but undone, n/a not needed for this call. CapHive works it out from the call's data, so it moves on as notices are approved, payments recorded and remittances verified. See [Tracking a Call: the Journey Step Bar](#tracking-a-call-the-journey-step-bar).

**Why does my call show no step bar?**
Only calls created after your company's journeys were set up get one; older calls are left exactly as they were. A call also has none if your company's journeys have not been set up yet.

**How do I set up the journeys for my company?**
A company admin opens [Workflow Templates](/workflow_templates) and chooses **Set up journeys → Set up capital call journeys** (once set up, the item shows **✓ Capital call journeys set up**). The confirmation says what will be added: the Full and Light journey templates, including a **CFO sign-off** step with no approver, and the rules that give imported calls Light and every other call Full. Confirming adds them; from then on every new call gets a journey, while existing calls are left as they are. Running it again never duplicates anything or undoes your changes; pick the CFO by editing the **CFO sign-off** step of the Full template. New fund companies get the journeys automatically.

**Do I need to refresh the call page to see the step bar move?**
No. When work finishes in the background — remittances or notices generated, notices approved, payments recorded or imported, units allocated, a sign-off given — every open page for that call updates its step bar and panel by itself, each showing what that viewer is allowed to see.

**Where has the step bar gone on an old call?**
It is hidden, not removed. A journey hides itself a day after its last task passed, so a settled call opens on its figures rather than on a finished checklist. Click the green route icon in the breadcrumb bar at the top of the page (next to the heart and the user guide icon) to show the whole journey again, including when each task was done; click it again to put it away. The icon only appears on records whose journey is complete.

**Why did the step bar move back and show ↺?**
Someone undid earlier work, such as unapproving the call or a notice, changing the call's figures, running Recompute Call or editing the call email. The banner above the bar says what changed, who did it and when, and the task marked ↺ is the one to redo.

**Why was my sign-off reset?**
You signed off before earlier work on the call was undone, so your approval no longer covers the current figures or documents. You get an email with the reason and are asked to sign off again once the earlier tasks are done. An admin can opt an approval step out with **Keep sign-off when moved back**.

**Why does Generate notices stay current after I generated the documents?**
Notices are not generated for investors whose KYC is not verified, unless the notice template allows it; the panel names how many. Verify their KYC and generate again. After a figures change, approved notices are never replaced automatically: unapprove them on the Documents screen first, then click **Generate Documents**.

**Does the step bar stop me approving or sending the call?**
No. In this release it is advisory only: Approve and Send Notification work as before. The confirmation dialogs don't list unfinished tasks — the step bar and **What's needed now** panel on the same page already show them, and they update by themselves as work finishes, so check them before you approve or send.

**Who gets the "needs attention" reminder emails?**
The person who created the call, or the owner set on the task by your company admin, once a task has waited longer than its reminder interval. Approvers of an approval step get the usual workflow reminders.

**Why can't I create a call on my new fund?**
A call needs at least one commitment in the fund closes it calls, otherwise it would have no investor to collect from. Add the commitments first, or pick closes that have commitments. When importing, import the commitments before the calls; a call row whose closes have no commitments fails with this reason in the import result. See [Rules to keep in mind](#rules-to-keep-in-mind).

**Where do I find capital calls in CapHive?**
Sidebar → [**Funds → Funds**](/funds), open the fund, then choose **Cash Flows ▾ → Calls** on the fund page. The tab lists every call for that fund with its due date, call, collected and due amounts and approval status, and each row opens the call's own page. The [capital calls across all funds](/capital_calls) are also in one list. See [Where Capital Calls Fit](#where-capital-calls-fit).

**What is on a capital call's page?**
The call page shows a stats strip and the call details, then **Edit**, **Delete** and an **Actions** dropdown, then the tabs **Remittances** (default), **Allocation** (only when someone was excluded or capped), **Documents**, **Notification** (this call's own email templates), **Workflow** (company admins only, when workflow templates are enabled) and **Reconciliation** (only when the Remittance Reconciliation agent is enabled). See [Understanding Remittances](#understanding-remittances).

**Where are the approve, notify, allocate-units and recompute actions?**
Open the call and click the **Actions** dropdown next to Edit and Delete. It contains **Generate Documents** and **View Generated Documents** (unapproved calls only), **Generate Remittances** (creates any missing remittances; not on Upload calls), **Approve** (or **Unapprove** once approved, approvers only), **Send Notification** (approved calls), **Allocate Units** (approved calls with unit prices), **Recompute Call**, and **Run Call Notice Check** / **Run Reconciliation**, which show a lock icon until the matching support agent is enabled for your company.

**A call deliberately leaves an investor out. How do I finish its journey?**
On the call's journey, **Create remittances** shows something like "11 of 12 remittances created". Click **Mark reviewed**, type why (for example "Rohan Capital is not in this call") and **Save**. The task is ticked and the journey moves on. A new remittance on the call, or a change to the call's figures, asks for the review again. See [When an investor is left out of a call](#when-an-investor-is-left-out-of-a-call).

**Does Recompute Call create missing remittances?**
No. **Recompute Call** recalculates the amounts and fees of the remittances that already exist. To create missing ones, use **Actions → Generate Remittances**; its confirmation says how many it will create.

**Where do I see and work on the remittances of a call?**
Open the call; its **Remittances** tab (the default tab) lists one row per folio. Click a row to open the remittance, where the **Actions** dropdown offers **Verify / Unverify**, **Allocate Fund Units**, **Generate Documents**, **Send Call Notification / Send Call Reminder** and **Create Arrears Adjustment**, and the **Payments** tab has the **New Payment** button. See [Understanding Remittances](#understanding-remittances).

**Where do I see which investors have been sent the call notice?**
On the call's **Remittances** tab add the **Notification Sent** column to the list; it shows Yes once the notice went out or someone marked it sent. A single remittance's page shows the same field. To list only the investors still waiting, filter the [remittance search page](/capital_remittances) by the call and notification sent.

**Where are a call's documents?**
On the call's **Documents** tab, which shows the files kept on the call itself. Each investor's own notice is on their remittance's **Documents** tab, and **Actions → View Generated Documents** on an unapproved call lists all the generated notices together.

**Where are the bulk actions for remittances?**
On a capital call, the call's **Remittances** tab has **Verify Pending Remittances**. For everything else use the [remittance search page](/capital_remittances) (also the **Remittances** tile on Sidebar → [**Funds → Funds**](/funds)): apply a filter and open **Bulk Actions** for **Toggle Verify**, **Mark Notification Unsent** and **Mark Notification Sent**. See [Bulk Actions on Remittances](#bulk-actions-on-remittances).

**Why don't I see the Bulk Actions button on the remittances list?**
The **Bulk Actions** dropdown only appears on the [remittance search page](/capital_remittances) after you apply a filter; it is never shown on a call's or commitment's **Remittances** tab. On a call's tab the bulk option is the **Verify Pending Remittances** button instead.

**Why don't I see the bulk Verify Pending Remittances button on a call's remittances?**
It shows only when the call is approved, you have update access on the call, and at least one of the call's remittances is still unverified. Approve the call first; once every remittance is verified the button disappears.

**How do I create a new capital call?**
On the fund's **Calls** tab click **New Call** (shown only if you have update access on the fund). Fill in the name, call date, due date, call basis, fund closes and percentage (plus any fees and unit prices), then save; remittances are generated in the background unless the basis is "Upload" (**Generate Remittances** can only be switched off through the call import). See [Creating a Capital Call](#creating-a-capital-call).

**How do I edit a capital call?**
Open the call from the **Calls** tab and click **Edit**; you need update access on the fund. The button stays available after approval, so treat approved calls with care: investors are never re-notified automatically when figures change. Changing the call date re-dates every remittance and recomputes fees in the background. See [Approving the Capital Call](#approving-the-capital-call).

**How do I delete a capital call?**
Open the call and click **Delete** (needs destroy access on the fund), then confirm. The delete fails if any remittance has payments with fund units allocated, so remove those allocations first. You are returned to the fund's **Calls** tab; there is no on-screen undo, so contact support if you deleted the wrong call. See [Allocating Fund Units](#allocating-fund-units).

**How do I bulk upload or download calls, remittances and payments?**
Calls: on the fund's **Calls** tab use **Upload** (an import of type CapitalCall) and **Download** (Excel). Remittances and payments: open the call's **Remittances** tab and use the **Upload / Download** dropdown, which has **Download**, **Upload Remittances** and **Upload Payments**. **Upload Remittances** is disabled unless the call basis is "Upload" or some remittances are missing. See [Importing Calls, Remittances and Payments](#importing-calls-remittances-and-payments).

**Why were my uploaded payments not marked Verified even though the sheet said Verified = Yes?**
Because the capital call was not approved. **Verified** is a flag on the remittance, not on the payment, and verifying requires an approved call — the same rule that greys out **Actions → Verify** on screen, because verification is what releases payment-received emails and makes the money count towards collected totals. The payments themselves are still imported: those rows are marked *Success with warnings* in the Results file, the reason is spelled out next to each one, and the import finishes with a warning listing the calls involved. Approve the call, then click **Verify Pending Remittances** on its **Remittances** tab — do not re-upload the file, or the payments will be rejected as duplicates. See [Verifying a Remittance](#verifying-a-remittance).

**Why does Verified = Yes work on the remittance upload but not on the payment upload?**
The remittance upload creates the remittance, so it can be born verified; the payment upload has to change a remittance that already exists, which is where the approval rule applies. That difference is deliberate — it is what lets you load long-settled historical calls (with **Remittances Verified = Yes** on the call import, or **Verified** on the remittance import) without approving and notifying calls that closed years ago. See [Importing payments](#importing-payments).

**How do I record a payment from an investor?**
Open the remittance (fund → **Cash Flows ▾ → Calls** → the call → **Remittances** tab → the row), stay on its **Payments** tab and click [**New Payment**](/capital_remittance_payments/new). Enter the amount in the folio currency, the payment date, a reference number that is unique within the fund, notes and proof, then save. For many payments at once use **Upload / Download → Upload Payments** on the call's Remittances tab. See [Recording Investor Payments](#recording-investor-payments).

**How do I verify remittances, singly or in bulk?**
Singly: open the remittance and choose **Actions → Verify** (it toggles to **Unverify** afterwards). In bulk: on an approved call's **Remittances** tab click **Verify Pending Remittances**, optionally pick remittances, and click **Verify Remittances**; it verifies unverified remittances with a collected amount above 0 in the background and leaves verified rows alone. The [remittance search page](/capital_remittances) **Bulk Actions → Toggle Verify** flips every filtered row instead. See [Bulk Actions on Remittances](#bulk-actions-on-remittances).

**How do I bulk verify only some of a call's remittances?**
Click **Verify Pending Remittances** on the call's **Remittances** tab and choose the folios in **Select Remittances to Verify**; only eligible remittances (unverified, collected amount above 0) are offered. Leave the box blank to verify all eligible remittances, then click **Verify Remittances**.

**How do I bulk unverify many remittances at once?**
On the [remittance search page](/capital_remittances), filter to the verified remittances you want to reopen (for example one capital call, verified only), then choose **Bulk Actions → Toggle Verify**. Every matching row flips, so make sure the filter excludes unverified remittances or they will be verified.

**How do I bulk mark remittances as notification sent or unsent?**
On the [remittance search page](/capital_remittances), filter to the remittances (for example one capital call), then choose **Bulk Actions → Mark Notification Unsent** so the next **Send Notification** includes them again, or **Mark Notification Sent** so it skips them. Neither sends an email.

**How do I add a capital call notice template?**
A call notice (drawdown notice) template is a Word file on the fund tagged **Call Template**. Open the fund → **Actions → Fund Setup → New Template**, name it (for example "Drawdown Notice"), set **Document For** to **Call Template**, upload the file and save. **Actions → Generate Documents** on a call then builds one notice per remittance from it. See [Document Templates](document_templates_user_guide) for merge fields.

**How do I change the wording of the call notice document?**
Edit the Word file, then open the fund's **Documents** tab, open the **Call Template** document, click **Edit**, upload the new file and save. Keep the same name and **Document For**. Unapproved calls can then be regenerated with **Actions → Generate Documents**. For the email text instead, see [Custom Notification Templates](#custom-notification-templates).

**What permission do I need to create or manage capital calls?**
You need the **Funds** module enabled for your login and an access right on the fund with the relevant permission (**create** to add, **update** to edit, generate, verify and notify, **destroy** to delete); company admins have all of these automatically. A company admin grants access on the fund page's **Manage ▾ → Access** tab with **Grant Access**. **Approve** and **Unapprove** additionally need the **approver** user role, assigned on the user's page (Company menu → [**Users**](/users)). If **New Call** is missing, ask your company admin for update access on the fund.

**Why should I run capital calls through CapHive instead of a spreadsheet?**
Each call splits the drawdown across every folio using the commitment data already in the system, keeps fund-currency and folio-currency figures in step, produces and archives a personalised notice per investor, tracks payments and outstanding balances per remittance, and rolls called and collected totals up to the commitment and fund automatically. Investors see the same figures in their portal, so there is one audit trail rather than several files.

**What can I do with a capital call once it exists?**
Generate remittances and notices, have each notice reviewed and approved, approve and lock the call, email investors and remind the ones still pending, record and verify payments (manually or via upload), allocate fund units against verified payments, run bank-statement reconciliation, and pull call analytics from the **Analytics** button on the Calls tab.

**What happens if I skip the call and record collections directly?**
Nothing else can reconcile the money: called and collected amounts on commitments stay at zero, statements and call notices cannot be generated, unit allocation has no verified remittance to work from, and investors see no drawdown history. Even for historic calls it is better to import them with **Remittances Verified = Yes**. See [Generating Investor Remittances](#generating-investor-remittances).

**Who typically works on capital calls?**
Fund operations or finance staff create calls and record payments, a user with the approver role approves the call, and investor-relations staff send notices and reminders. Investors and their advisors only see the approved call and their own remittance in the portal.

**What happens when I save a new capital call?**
The call appears on the fund's **Calls** tab as unapproved. Unless the basis is "Upload" or **Generate Remittances** is No, a background job creates one Pending remittance per commitment in the selected closes, each with its call amount, fees and folio and fund-currency figures, then refreshes the called totals on the commitments and fund. With **Remittances Verified = Yes** the remittances are created verified and Paid, with a payment dated the due date. No one is notified.

**What happens when I edit a capital call?**
The changes save immediately. If you changed the percentage, total amount or fund closes, generation re-runs for any folio still missing a remittance; existing remittances are not recalculated, so use **Recompute Call** for those. If you changed the call date, a background job re-dates every remittance to the new date and then recomputes fees, sending you in-app progress alerts and an error email if any row fails. Investors are not notified of edits.

**What happens when I click Generate Documents?**
A background job builds one call notice per remittance from the fund's documents tagged **Call Template** (or the commitment's own template), replaces any earlier notice with the same template name, and stores the new notice unapproved on the remittance's **Documents** tab. Remittances whose investor KYC is not verified are skipped, unless the template has **Generate only when KYC is verified** unticked, and the errors are reported to you. Investors receive nothing until you send the notification. See [Generating and Approving Call Notices](#generating-and-approving-call-notices).

**What happens when I approve a capital call?**
Your company's validation rules run first: blockers stop the approval and warnings are added to the success message. If any generated notice is still unapproved, approval is refused. Otherwise the call is marked approved with your name, remittances become eligible for **Verify**, **Send Notification** and **Allocate Units** unlock, **Generate Documents** and **Approve** disappear, and the approved call becomes visible to investors in their portal. No email is sent. See [Approving the Capital Call](#approving-the-capital-call).

**What happens when I click Send Notification?**
A background job takes every remittance whose **Notification Sent** is No and whose commitment does not have `skip_doc_gen` set to Yes, and emails each investor contact subscribed to Capital Call notifications (plus the commitment's CC addresses) the call notice with the approved notice document attached; the message also lands in each recipient's in-app inbox. Each remittance is then flagged Notification Sent. Calls created through the bulk call importer are ignored by this button: use **Send Call Notification** on each remittance instead.

**What happens when I click Capital Call Reminder on the Remittances tab?**
Straight away, the reminder email goes to every subscribed contact of every remittance that is Pending or Overdue, except commitments with `skip_doc_gen` set to Yes. It ignores the call's **Send Call Notice** setting, does not check whether the original notice was ever sent or approved, and does not set Notification Sent. There is no undo once sent. See [Investor Notifications](#investor-notifications).

**What happens when I record a payment?**
The payment is stored on the remittance's **Payments** tab, the remittance's Collected Amount and payment date update automatically, and the fund-currency amount is converted at the exchange rate on the payment date; saving fails with "Exchange rate ... not found" if no rate exists for that date. Any payment change automatically un-verifies the remittance (status back to Pending), so someone must **Verify** again; no email goes to the investor until that re-verification.

**What happens when I verify a remittance?**
Verified flips to Yes, the call amount is re-derived, and the status becomes Paid, Overpaid, Pending or Overdue from the outstanding balance and due date. For each payment not yet confirmed, a payment-received email (and in-app notification) goes to the investor's subscribed contacts if the call is approved and **Send Payment Notification** is on; each payment is then marked so it is confirmed only once. **Unverify** clears the flag and resets the status to Pending but does not recall emails or allocated units.

**What happens when I use Verify Pending Remittances (bulk verify) on a capital call?**
In the background, each chosen remittance that is unverified with a collected amount above 0 is verified as with **Actions → Verify**: the call amount is re-derived, the status becomes Paid, Overpaid, Pending or Overdue, and fees are left unchanged. If the call's **Send Payment Notification** is on, each unconfirmed payment gets a payment-received email to the investor's subscribed contacts. You get in-app alerts and an error email if any fail; use **Unverify** per remittance, or **Toggle Verify** on a filtered set, to reverse.

**What happens when I use Bulk Actions → Toggle Verify on the remittance search page?**
Every remittance matching the filter, on all pages, flips: unverified ones are verified (status recalculated, payment-received emails sent when the call allows) and verified ones are unverified (status back to Pending). It does not check that the call is approved. Rows that fail validation are counted in the final alert and emailed to you; run it again on the same set to flip back, but emails already sent are not recalled.

**What happens when I use Bulk Actions → Mark Notification Unsent on the remittance search page?**
**Notification Sent** is set to No on every matching remittance, including other pages, so the next **Send Notification** on each call emails those investors again. Nothing is sent at the time and statuses are unchanged. The change is not recorded in the remittance's audit trail; **Mark Notification Sent** reverses it.

**What happens when I use Bulk Actions → Mark Notification Sent on the remittance search page?**
**Notification Sent** is set to Yes on every matching remittance, including other pages, so **Send Notification** on the call skips those investors — use it for investors notified outside CapHive. Nothing is emailed and the change is not written to the audit trail; **Mark Notification Unsent** reverses it.

**What happens when I click Allocate Units?**
A background job allocates fund units for every remittance on the call at the call's unit prices - for the full call amount if fully paid, otherwise for the amount collected so far - and alerts you in-app when it finishes. Units appear on each remittance's **Units** tab, on the commitment's **Accounting ▾ → Units** tab and on the fund's **Financials ▾ → Units** tab; from then on the payments behind them cannot be deleted until the allocation is removed. Available only after approval and when unit prices are set. See [Allocating Fund Units](#allocating-fund-units).

**What happens when I click Recompute Call?**
A background job re-reads the charges behind each fee and recalculates fees, call amounts and statuses for every remittance, sending you in-app progress alerts. If any row fails you receive an email listing the errors. Investors are not notified, so if notices have already gone out decide whether to re-send them. See [Refreshing Fees After a Change](#refreshing-fees-after-a-change).

**What happens when I click Unapprove?**
Only the approved flag and approver name are cleared; nothing downstream is undone. Remittances stay verified, allocated units stay allocated and sent notices stay sent (the dialog warns you about the last two), and investors are not told. **Generate Documents** becomes available again, and the call must be approved again before anything further can be verified or sent.

**What happens when I delete a capital call?**
The call is deleted together with its remittances, their payments, allocated units, generated documents and adjustments, and the called and collected totals on the commitments and fund are refreshed. No one is notified. The delete fails if any payment already has units allocated, so remove the allocation first.

**What happens if a folio's investor has no verified KYC?**
Generate Documents skips that remittance with the error "InvestorKyc not verified", so there is no notice to approve or attach. The exception is a template with **Generate only when KYC is verified** unticked, which works for any KYC, verified or not. Approval still succeeds but warns that some investors have no generated notice, and Send Notification would email them without an attachment. Verify the KYC first (Sidebar → **Stakeholders → View Stakeholders**, open the stakeholder, **KYC** tab), then generate documents again.

**What happens automatically each night?**
A daily job re-evaluates every Pending remittance whose call date has passed. Only verified remittances change: one that still owes money after the due date becomes **Overdue**. Unverified remittances stay Pending whatever the due date, so verify partial payments if you want the overdue list to be accurate. See [The Remittance Status Lifecycle](#the-remittance-status-lifecycle).

**Can I add a remittance for an investor who was missed?**
Yes, but there is no button for it: only investors in the call's selected fund closes are generated automatically, so first check the closes on the call. To add one by hand use **Upload Remittances** on the call's Remittances tab (you need create access on the fund); CapHive support can also give you a direct link that creates a single remittance for the call. The amount is worked out from the call basis unless you enter it.

**What if I change the percentage after remittances exist?**
For the percentage-of-commitment basis, the system re-queues generation for missing remittances. Existing remittances are not changed automatically - use **Actions → Recompute Call** to bring them up to date. See [Refreshing Fees After a Change](#refreshing-fees-after-a-change).

**Can one investor have two remittances on the same call?**
No. Each folio appears once per call. An investor with several folios gets one remittance per folio.

**What if an investor overpays?**
The remittance shows **Overpaid** after verification. You can record a negative adjustment or carry the excess forward to a future call (for example via **Create Arrears Adjustment** on the remittance's Actions menu).

**Can I send the notice without approving the call?**
No. The call must be approved first. Approving and sending the notice are two separate actions though - approving does not send anything by itself; you choose **Actions → Send Notification** afterwards when you are ready. See [Sending the Call Notice](#sending-the-call-notice).

**If I click Send Notification twice, will investors get duplicate emails?**
No. It only emails investors who have not been notified yet. To deliberately re-send to investors already notified, use the **Capital Call Reminder** button on the call's **Remittances** tab (all Pending/Overdue remittances) or **Send Call Reminder** on a single remittance's Actions menu.

**What does "Skip Call Notice" (skip_doc_gen) do?**
It is a custom field on the commitment, `skip_doc_gen`, set to Yes: that commitment is left out of notice generation, call notifications and reminders - useful for internal or fund-of-funds investors. It is set on the commitment (edit the commitment, or add the field via Company menu → **Customize Forms**), not on the call. See [Investor Notifications](#investor-notifications).

**Can I edit a call after approval?**
The **Edit** button remains available, but investors who already received notices are not re-notified when figures change. If you must correct an approved call, an approver can choose **Actions → Unapprove** first (so **Generate Documents** is available again), make the change, regenerate and re-approve the notices, approve again, and either use **Mark Notification Unsent** in the remittance search page's Bulk Actions before sending again or send **Send Call Reminder** per remittance.

**Can I generate notices after approval?**
No. **Generate Documents** is hidden once the call is approved. The intended order is: generate notices → approve each notice → approve the call → send the notification. Use **Unapprove** if you must regenerate. See [Generating and Approving Call Notices](#generating-and-approving-call-notices).

**I forgot to approve the notices - what happens?**
Approval is blocked with a message telling you there are unapproved notices. Approve them on each remittance's **Documents** tab (or via **Actions → View Generated Documents** on the call), then try again.

**Approve is greyed out or missing - why?**
Either you lack the approver role (the entry only shows for approvers with update access on the fund), or your company has a review workflow on capital calls and this call has not completed it yet - check the call's **Workflow** tab. See [Approving the Capital Call](#approving-the-capital-call).

**Verify on a remittance is greyed out - why?**
The tooltip tells you: verification requires the call to be approved, and while money is owed at least one payment must be recorded on the remittance. Approve the call and add the payment via **New Payment**, then verify. See [Verifying a Remittance](#verifying-a-remittance).

**A remittance bulk action finished but some remittances did not change — why?**
**Verify Pending Remittances** leaves out remittances with nothing collected (they show as **Not Eligible**) and any already verified. A remittance whose save fails validation, for example a duplicate folio, is not changed; the final alert gives the error count and the list, with folio ids, is emailed to you. Payment-received emails are only sent when the call is approved and **Send Payment Notification** is on.

**Does a bulk action on remittances apply to rows on other pages?**
Yes. **Toggle Verify**, **Mark Notification Unsent** and **Mark Notification Sent** apply to every remittance matching the filter on the remittance search page, including other pages. **Verify Pending Remittances** covers every eligible remittance of the call unless you pick specific ones.

**Bulk Toggle Verify unverified some remittances instead of verifying them — why?**
**Toggle Verify** flips each remittance in the filtered results, so rows that were already verified become unverified even though the confirmation says "verify". Run **Toggle Verify** again on just those rows, and next time filter to unverified remittances first or use **Verify Pending Remittances** on the call, which never unverifies.

**Can I undo a bulk action on remittances?**
There is no undo button. Reverse **Toggle Verify** by running it again on the same filtered set, reverse **Verify Pending Remittances** with **Unverify** per remittance or **Toggle Verify**, and swap **Mark Notification Sent** and **Mark Notification Unsent**. Payment-received emails already sent cannot be recalled.

**Send Call Notification on a remittance is greyed out - why?**
The tooltip lists the reason: the call is not approved, the call is set up not to send notices, the commitment has `skip_doc_gen` set to Yes, the generated notice for this remittance is still awaiting approval, or no contact at the investor is subscribed to Capital Call notifications (a CC address alone does not count). Fix the listed reason and the button becomes active.

**How do I find out why an investor did not get a call notice, a remittance or units?**
Ask in the **Need help? Ask Customer Support** chat on your dashboard, for example "Why didn't Ravi get the call notice for Drawdown 3?". It checks your own records, gives the reason and says what to do. It only explains; it never sends, approves or changes anything. You can also open the investor's remittance and hover over the greyed-out action.

**The investor never received the payment confirmation - can I resend it?**
There is no resend button. Open the payment, edit it and un-tick **Payment notification sent**, then **Unverify** and **Verify** the remittance again; the confirmation for that payment goes out once more (provided **Send Payment Notification** is on for the call). See [Investor Notifications](#investor-notifications).

**Can I delete or correct a payment?**
Open the payment from the remittance's **Payments** tab and use **Edit** or **Delete**. Either change automatically un-verifies the remittance so it must be verified again. Delete is refused with "Units have already been allocated for this payment" if fund units were issued against it - adjust the units first. See [Recording Investor Payments](#recording-investor-payments).

**What's the difference between Call Date and Due Date?**
Call Date is when the call is issued (and the default date for currency conversion). Due Date is the payment deadline - verified remittances that still owe money become Overdue after it.

**What exactly does "Recompute Call" (Refresh Fees) do?**
It re-reads the charges in each fee's date range and recalculates every investor's fees, call amounts and statuses in the background. Use it after correcting or backdating fee figures. The entry stays available on approved calls, so check whether investors need a corrected notice afterwards.

**How do I use my own email wording for call notices?**
Open the fund's **Manage ▾ → Notifications** tab and choose **New Notification → New Call Notification** for a fund-wide default, or open the call's own **Notification** tab and choose **New Notification → New Call Notification** for a call-specific override. See [Custom Notification Templates](#custom-notification-templates).

**How do I customise the call notification email (email template for call notices, reminders or payment confirmations)?**
Fund → **Manage ▾ → Notifications** tab → **New Notification** → **New Call Notification** creates a default for every call in the fund; the call's **Notification** tab → **New Notification** → **New Call Notification** creates one for that call only, which wins over the default. In **For Notification** choose **Notify capital remittance**, **Reminder capital remittance** or **Notify capital remittance payment**, write the subject and body and save. See [Custom Notifications](custom_notifications_user_guide).

**Who gets notified when a call is sent, and can I check before sending?**
Investors with an outstanding remittance who have not yet been notified and whose commitment is not set to `skip_doc_gen`. The Send Notification confirmation dialog includes a **View Who Gets Notified** link so you can check the list first; if Sandbox mode is on for your company the emails go to the sandbox addresses instead.

**How do capital calls interact with commitments and fund units?**
Each remittance is tied to one commitment (folio): the commitment's called and collected amounts are updated from its remittances, and its **Accounting ▾ → Units** tab shows units allocated from those remittances. A call only covers commitments in the closes you selected. See [Allocating Fund Units](#allocating-fund-units).

---

**How do I leave an investor out of one capital call (excused investor)?**
On **New Call**, step **3. Call Basis & Amounts**, pick the stakeholder's folio in **Excluded investors** before you save. They get no remittance, notice or reminder for that call. You can't exclude anyone after the call is created - create the call again with the right exclusions.

**Why can't I change the excluded investors on an existing call?**
Exclusions are fixed when the call is created, like the call basis and closes, because the other investors' amounts were worked out around them. The call page and the **Edit** form show them read-only. Delete the call and create it again if they are wrong.

**What does "Other investors make up any shortfall" do?**
When ticked, investors who still have undrawn commitment cover the share of excluded investors and of investors capped at their commitment, in proportion to their own share, so the call collects its full amount. When not ticked, everyone pays their normal share and the gap is shown as a shortfall.

**Why don't I see the "Other investors make up any shortfall" checkbox?**
It only appears when the preview finds a shortfall - someone is excluded, or someone would be called above their undrawn commitment. It is also hidden for **Upload** calls, which don't use the preview.

**Why is an investor called more than the call percentage?**
They are covering an excluded or capped investor's share because **Other investors make up any shortfall** was ticked. Their remittance's **How this amount was worked out** card shows the extra lines, and the remittance percentage is their own percentage of commitment.

**Why is an investor's call lower than everyone else's percentage?**
On calls created since this feature was released, nobody is called above their undrawn commitment, so an investor who has almost drawn their full commitment is capped. The cut is shown on their remittance's breakdown card and on the call's **Allocation** tab.

**Can a capital call ever ask an investor for more than their commitment?**
Not when CapHive works out the amounts: each investor is capped at their undrawn commitment, which is their commitment less what their other calls have already asked for. **Upload** calls use the amounts in your sheet, so check those yourself. Fees come on top of the capped share, and calls created before the cap was released keep their old amounts.

**Does capping at undrawn commitment change my existing calls?**
No. Calls created before this feature was released keep exactly the amounts they had, even when you click **Recompute Call**. Only calls created since then are capped.

**What happens when I exclude an investor from a call?**
No remittance is created for them, so they get no call notice, reminder or generated document, and the journey's **Create remittances** step does not wait for them. Depending on the checkbox, the others cover their share or it shows as a shortfall. The rest of their commitment and their other calls are unchanged.

**Where can I see how each investor's call amount was worked out?**
Open the call and choose the **Allocation** tab, or open a remittance and read its **How this amount was worked out** card. Before saving, step 3 of the new call form shows an **Allocation preview**. The tab and card appear only when someone was excluded or capped.

**Why is there no Allocation tab on my call?**
The tab appears only on calls created since this feature was released where an investor was excluded or capped. On an ordinary call everyone simply pays their normal share, so there is nothing extra to explain.

**What does the shortfall on the Allocation tab mean?**
It is the money the call did not call: the share of excluded investors when the checkbox was not ticked, amounts cut by the cap, or amounts nobody had room to cover. It is shown so you can decide how to fund it, for example in another call.

**Do excluded investors still pay the call's fees?**
No. Excluding an investor removes their whole remittance, fees included. Fees for the other investors are worked out as usual and are never shared out.

**Can investors see who else was excluded?**
No. An investor's own remittance shows "other investors" in its breakdown instead of names, and investors cannot open the call's **Allocation** tab.

**What happens to an investor who joins the fund after a call with exclusions?**
They get a remittance in the call, including their share of the excluded investors' amount. The other investors' amounts don't change until you click **Recompute Call**, which shares the gap out again across everyone.

## Related Guides

- [Capital Commitments](capital_commitments_user_guide) - commitments are what a call draws down against and where `skip_doc_gen` and folio currency live.
- [Fund Units](fund_units_user_guide) - units allotted when a call's remittances are verified and allocated.
- [Capital Distributions](capital_distributions_user_guide) - the mirror-image flow for returning money to investors.
- [Fund Commitment Notifications](fund_commitment_notifications_user_guide) - ad-hoc emails to commitment holders sent from the same fund **Notifications** tab.
- [Custom Notifications](custom_notifications_user_guide) - call notice, reminder and payment email templates, placeholders and attachments.
- [Tracking Currency](tracking_currency_guide) - the third currency layer used for cross-fund reporting of call and payment amounts.
- [Investor KYC](investor_kyc_user_guide) - notices are only generated for folios with a verified KYC.
- [Call Notice Agent](agents/call_notice_agent_user_guide) - the AI check run from **Actions → Run Call Notice Check**.
- [Remittance Reconciliation Agent](agents/remittance_reconciliation_agent_user_guide) - bank-statement matching run from **Actions → Run Reconciliation**.
- [Workflow Templates](workflow_templates_user_guide) - review workflows that can gate Approve.
- [Document Templates](document_templates_user_guide) - adding the Call Template Word file that call notices are generated from.
