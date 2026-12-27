# Capital Distributions User Guide

A **capital distribution** is money flowing the other way — from the fund back to its investors. When the fund realises a gain (for example a portfolio company is sold) or returns capital, it declares a distribution, works out each investor's share, and pays it out.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Cash Flows ▾ → Distributions**. Create one with **New Distribution** on that tab; open a distribution to reach its **Actions** dropdown (Approve, Mark Payments Completed, Redeem Units, Recompute Fees, Send Payment Notifications, Generate Documents). Needs the **Funds** module plus an access right on the fund with create/update permission (company admins have it automatically).

This guide explains how to declare a distribution, allocate it across investors, apply per-investor adjustments such as tax and reinvestment, understand the difference between gross and net pay-outs, and notify investors. No technical background is needed.

---

## Table of Contents

1. [Where Distributions Fit](#where-distributions-fit)
2. [Key Terms in Plain English](#key-terms-in-plain-english)
3. [The Distribution Journey](#the-distribution-journey)
4. [Tracking a Distribution: the Journey Step Bar](#tracking-a-distribution-the-journey-step-bar)
5. [Creating a Distribution](#creating-a-distribution)
6. [How Each Investor's Share Is Allocated](#how-each-investors-share-is-allocated)
7. [Per-Investor Adjustments (Distribution Fees)](#per-investor-adjustments-distribution-fees)
8. [Generating Distribution Payments](#generating-distribution-payments)
9. [Approving a Distribution](#approving-a-distribution)
10. [Understanding a Distribution Payment](#understanding-a-distribution-payment)
11. [Gross Payable vs Net Payable](#gross-payable-vs-net-payable)
12. [Completing Payments](#completing-payments)
13. [Working Across Currencies](#working-across-currencies)
14. [Investor Notifications](#investor-notifications)
15. [Generating Distribution Notices](#generating-distribution-notices)
16. [Redeeming Fund Units](#redeeming-fund-units)
17. [Refreshing Adjustments After a Change](#refreshing-adjustments-after-a-change)
18. [Linking a Portfolio Company Sale](#linking-a-portfolio-company-sale)
19. [Importing Distributions and Payments](#importing-distributions-and-payments)
20. [Worked Example](#worked-example)
21. [Frequently Asked Questions](#frequently-asked-questions)

---

## Where Distributions Fit

A distribution is the return side of the fund relationship. Capital calls draw money in; distributions send value back out — whether that's profit from an exit, income such as dividends, or a return of the original capital.

```mermaid
flowchart LR
    A[Fund realises gain<br/>or returns capital] --> B[Declare a distribution]
    B --> C[Each investor's share calculated]
    C --> D[Per-investor adjustments applied<br/>tax, expense, reinvestment]
    D --> E[Net and gross pay-out worked out]
    E --> F[Distribution approved]
    F --> G[Payments marked complete]
    G --> H[Investors notified]
```

Each distribution declares how much **income** (gain) and how much **return of capital** is being paid out, then creates one payment per investor showing their individual share.

---

## Key Terms in Plain English

| Term | What it means |
|------|---------------|
| **Distribution** | The fund-wide event — "we are distributing $10M from the sale of Company X." |
| **Distribution Payment** | One investor's slice of that distribution. |
| **Income** | The gain or income component (e.g. profit on an exit). |
| **Face Value for Redemption (Return of Capital)** | The original cost being handed back to investors — repayment of principal. |
| **Reinvestment** | A portion an investor is treated as earning but which is immediately reinvested rather than paid in cash. |
| **Gross Payable** | The full value being distributed, before per-investor deductions. |
| **Net Payable** | What the investor actually receives after tax, expenses, and reinvestment. |
| **Distribution Basis** | The method for splitting the total among investors. |
| **Completed** | The team's confirmation that the money has been sent. |

---

## The Distribution Journey

```mermaid
flowchart TD
    A[1. Create the distribution<br/>income, return of capital, reinvestment, basis, adjustments] --> B[2. Generate payments<br/>one per investor]
    B --> C[3. Approve the distribution]
    C --> D[4. Mark payments complete<br/>confirm money sent]
    D --> E[5. Notify investors]
```

---

## Tracking a Distribution: the Journey Step Bar

Every distribution created after your company's distribution journeys were set up shows a **step bar** at the top of its page, listing every task the distribution goes through, and a **What's needed now** panel with the next thing to do and a button that does it. CapHive works out which task the distribution is on from its own data: generating payments, approving notices, completing payments or sending the emails moves it on by itself, and the page updates without a refresh, even when a colleague does the work. You only click **Mark reviewed** for the two review tasks, which leave no trace in the data. Distributions that existed before the journeys were set up show no step bar.

Once every task is done, the step bar stays on the page for the rest of the day so you can see the journey finish, then folds itself away: a day after the last task passed, the distribution page opens without it. It is never lost — a green route icon appears in the breadcrumb bar at the top of the page, next to the heart and the user guide icon, and clicking it shows the finished journey again (clicking it again puts it away).

Each task in the bar has a mark:

| Mark | Means |
|---|---|
| ✓ | done |
| **●** | **we are here**: the distribution is waiting on this task, it is not done yet |
| ○ | later; not reached yet |
| **↺** | **back here**: this task was done, but something was undone, so it must be done again |
| n/a | this distribution doesn't need the task (hover to see why) |

The panel's button runs the real control on the page: for example it opens the **Actions** menu and clicks **Mark Payments Completed**, which then asks you to confirm as usual. "Approve notices" opens **View Generated Notices To Approve** in a new window, so the distribution page stays where it is.

### The two journeys

Your company has two journeys. **Full: Notify Investors** is used for new distributions; **Light: Record Only** is used for distributions created by the distribution importer, which never email investors. A company admin can add an approval step (for example a CFO sign-off) or remove tasks under the [workflow templates](/workflow_templates).

```mermaid
flowchart LR
    A["Create payments"] --> B["Generate notices"] --> C["Approve notices"] --> D["Review email"]
    D --> E["Check preview"] --> CFO["CFO sign-off"] --> F["Approve distribution"] --> G["Mark payments completed"]
    G --> H["Email investors"] --> I["Redeem units"]
```

Payments are marked completed **before** investors are emailed, because CapHive only emails a completed payment.

| Task (Full) | Done when | Not applicable when | Moves back when |
|---|---|---|---|
| Create payments | every commitment the fund had when the distribution was created has a payment (for an Upload distribution: payments exist and the upload finished without errors) | — | a payment is deleted |
| Generate notices | every investor who is emailed has a notice; an investor with unverified KYC gets none, and the panel says so (unless the template allows it) | the fund has no **Distribution Template**, or investors are not emailed | Recompute Fees, a date change or a payment's figures changed after the notices were made |
| Approve notices | every generated notice is approved on the Documents screen | as above | a notice is unapproved, or notices are regenerated |
| Review email | someone clicked **Mark reviewed** | investors are not emailed, or they already have been | the distribution's or fund's distribution email is edited |
| Check preview | someone clicked **Mark reviewed** | as above | as above |
| CFO sign-off | an approver on the step approves (any one of them) | no approver has been picked on the step yet | earlier work is undone after the sign-off (the sign-off is reset) |
| Approve distribution | the distribution is approved | the distribution is imported | — |
| Mark payments completed | every payment is completed | — | a payment's **Completed** box is unticked |
| Email investors | every investor who should be emailed has been sent the email | investors are not emailed | — |
| Redeem units | every completed payment with a face value for redemption has redeemed units | the distribution has no unit prices | redeemed units are deleted |

"Investors are not emailed" means the distribution was imported, its **Send Notification** setting is off, or every commitment is set to Skip Doc Gen.

```mermaid
flowchart LR
    A["Create payments"] --> G["Mark payments completed"] --> I["Redeem units"]
```

**Light: Record Only** has just these three tasks, with the same rules.

Until investors are emailed, the panel also warns about commitments set to Skip Doc Gen, investors with nobody subscribed to Distribution emails, and KYCs with no bank account number.

### The CFO sign-off

The Full journey includes a **CFO sign-off** approval step before **Approve distribution**, set up with no approver. To use it, a company admin opens the Full journey under the [workflow templates](/workflow_templates), edits the **CFO sign-off** step and picks the approver(s); any one approval passes it, and a rejection sends the distribution back a step. Until someone is picked the step shows as n/a ("No approver set"), so no distribution waits on it. Approvers are fixed when a distribution's journey starts, so picking them affects distributions created afterwards; to drop the step, delete it from the template.

### When work is undone

If someone undoes earlier work (deletes a payment, unticks **Completed**, runs **Recompute Fees**, changes the distribution date, unapproves or regenerates a notice, deletes redeemed units, or edits the distribution email) the journey moves back at once and shows ↺ with the reason. Sign-offs on **later** tasks that were given before the change are reset, because they no longer cover the current figures; approvers whose sign-off was reset get an email.

### Setting it up

A company admin opens the [workflow templates](/workflow_templates) page and chooses **Set up journeys → Set up capital distribution journeys**; once done that menu item shows **✓ Capital distribution journeys set up**. The menu's number badge counts the journey types still to set up. New fund companies get the journeys automatically. Only distributions created afterwards get a journey.

---

## Creating a Distribution

Open a **Fund**, choose **Cash Flows ▾ → Distributions** and click **New Distribution**. The form has four steps:

| Step | What you enter |
|---|---|
| **1. What to Expect** | Nothing; it explains the steps |
| **2. Distribution Details** | Title, distribution date and notes |
| **3. Amounts & Unit Prices** | Distribution basis, sold investments, income, face value for redemption, reinvestment and unit prices |
| **4. Fees & Status** | Distribution fees, **Completed** and **Send Notification** |

Prefer one long page? Click **Classic Form** above the steps. Both save the same distribution.

### Required information

| Field | What to enter |
|-------|---------------|
| **Title** | A unique name within the fund (e.g. "Distribution 1 — Company X exit"). |
| **Distribution Date** | The date of the distribution. Drives payment dates and adjustment look-ups. |
| **Distribution Basis** (form label **Distribution On**) | How the total is split across investors — see [the next section](#how-each-investors-share-is-allocated). |

### The amounts (all at fund level)

| Field | What it represents |
|-------|--------------------|
| **Income** | The total gain/income being distributed. |
| **Face Value for Redemption** | The total return of capital (original cost handed back). |
| **Reinvestment** | The total amount being reinvested rather than paid out in cash. |

> These three are **fund-wide totals**. Each investor's individual share is calculated from them using their distribution percentage.

### Optional settings

| Field | What it does |
|-------|--------------|
| **Notes** | Internal notes. |
| **Send Notification** | Allows payment emails to be sent for this distribution when you use a send action. It does not send anything by itself. |
| **Distribution Fees** | Per-investor adjustments such as tax or reinvestment, added with **Add Account Entries** — see [below](#per-investor-adjustments-distribution-fees). |
| **Sold Investments** | Link the company sale(s) that produced the income — see [Linking a Portfolio Company Sale](#linking-a-portfolio-company-sale). |
| **Unit Prices** | Per-unit-class price, used if you're redeeming units. |

### Rules to keep in mind

- The title must be unique within the fund.
- When you link a portfolio company sale, the income and return-of-capital figures are pre-filled from that sale's gain and cost.
- If the basis is "Upload", payments aren't generated automatically — you upload them.
- Once saved, the basis, sold investments, income, face value for redemption and reinvestment are locked.
- **Generate Payments** and **Payments Paid** are not on the form; they can only be set through the distribution import.

---

## How Each Investor's Share Is Allocated

The **Distribution Basis** sets each investor's percentage of the total.

### Option 1 — Commitment Percentage

Each investor receives their share in proportion to their commitment.

> Investor's income = Total income × Investor's commitment % · (and likewise for return of capital and reinvestment)

This is the standard method for most closed-ended funds.

### Option 2 — Investable Capital Percentage

Each investor's share follows their stored "Investable Capital Percentage" as of the distribution date — useful when investors carry different effective shares (for example after excused or defaulting investors are accounted for). If an investor has no such figure, the system falls back to their commitment percentage.

### Option 3 — Upload

Payment amounts are decided outside the system and loaded from a spreadsheet, exactly as given.

```mermaid
flowchart TD
    A{How should the split work?} -->|By commitment size| B[Commitment Percentage]
    A -->|By a stored investable-capital share| C[Investable Capital Percentage]
    A -->|Decided externally| D[Upload]
```

---

## Per-Investor Adjustments (Distribution Fees)

Despite the name "fees", these are **adjustment rules**, not charges. Each rule looks up amounts already recorded against an investor (such as accrued tax or a management-fee credit) and adjusts that investor's pay-out.

### What each adjustment type does

| Adjustment type | Effect on the investor's pay-out |
|-----------------|----------------------------------|
| **Income** | Adds to income. Increases **both** net and gross payable. |
| **FV For Redemption** | Adds to return of capital. Increases **both** net and gross payable. |
| **Tax** | Subtracts from income. Reduces **net** payable only (not gross). |
| **Expense** | Subtracts from income. Reduces **net** payable only (not gross). |
| **Reinvestment** | Marks part as reinvested. Reduces **net** payable only (not gross). |
| **Display Only** | Appears on the notice for transparency. Changes **nothing**. |

> **The key idea:** tax, expense, and reinvestment reduce what the investor *receives* (net) but not what the fund *distributes* (gross). That distinction is what keeps DPI and TVPI based on the full value handed out.

### Configuring an adjustment

On the distribution form, click **Add Account Entries** and set:

| Field | What to enter |
|-------|---------------|
| **Name** | Must match a line item already recorded on the investor's commitment. |
| **Start Date / End Date** | The window of line items to total up. |
| **Fee Type** | Income, FV For Redemption, Tax, Expense, Reinvestment, or Display Only. |
| **Notes** | Internal notes. |

You can add several adjustments; they're applied in a consistent order. For each investor, the system keeps a full breakdown of which line items fed each adjustment, so any figure can be traced back to its source.

---

## Generating Distribution Payments

Unless the basis is "Upload", saving the distribution creates one payment per investor in the background:

1. Work out each investor's distribution percentage.
2. Split the income, return of capital, and reinvestment by that percentage.
3. Apply the per-investor adjustments.
4. Calculate net and gross payable.
5. If the distribution was imported with **Payments Paid = Yes**, create them already Completed.

If any investor's folio is in another currency and there is no exchange rate for the distribution date, **no payments are created at all**. You are told once which currency and date are missing. Add the rate, and CapHive creates every payment within about an hour (it checks hourly for 7 days).

Each payment keeps the working behind its share, shown on the payment in a **How this share was worked out** card: the basis, the percentage, and that percentage of each fund total.

Generation never creates duplicates — if a payment already exists for an investor, it's skipped, so re-running is safe. For an "Upload" basis distribution (or an import with **Generate Payments = No**) payments are loaded by import; the manual payment form saves only the income, so load face value for redemption and reinvestment through a payment upload.

---

## Approving a Distribution

Approval is a formal confirmation step:

1. Open the distribution.
2. Choose **Actions → Approve**. The system records who approved it.

Approving needs the **Approver** role as well as update access on the fund, as for capital calls; without it **Approve** is not shown.

Investors can only be emailed **after** the distribution is approved. Approval does not control what investors can see: an investor with access to the fund sees their payment as soon as it is generated.

### Maker–checker: a second person approves

If your company has switched on **Require a second person to approve capital calls and distributions** (entity settings → **Approvals**; off by default), whoever prepared a distribution cannot approve it. The distribution page shows **Prepared by** with an ⓘ explaining who counts.

- **Preparers:** whoever created or imported the distribution, changed its figures (income, face value for redemption, reinvestment, distribution date, distribution basis, unit prices), changed a payment's income or amounts, or changed a distribution fee line. Editing the title or notes, or marking payments completed, does not count.
- **A preparer** sees **Approve** greyed out with the reason *"You prepared this distribution, so another approver must approve it (maker–checker is on)."* and uses **Actions → Request approval** to email and bell-alert every approver with access to the fund who did not prepare it (once an hour at most).
- **Changing figures after approval** withdraws the approval in the same save; the person who changed them is told on screen and the approvers and preparers are alerted. **Mark Payments Completed** and **Send Payment Notification** then wait for a new approval.
- **Not affected:** imported distributions (they complete without approval, as today), and open-ended redemption settlements (approved by the system).
- **With it off**, a preparer approves as before and the page labels it *"(also prepared it)"*. See the [Capital Calls guide](capital_calls_user_guide) for the full rules, which are the same for calls.

---

## Understanding a Distribution Payment

A payment is one investor's record. Its main figures:

| Field | What it tells you |
|-------|-------------------|
| **Folio ID** | The investor's account in this fund. Appears once per distribution. |
| **Income** | The investor's share of the fund's income, before adjustments. |
| **Return of Capital** | The investor's share of returned capital, before adjustments. |
| **Reinvestment** | The investor's share of reinvestment, before adjustments. |
| **Income With Adjustments** | Income after adding income-type and subtracting tax/expense adjustments. |
| **Net Payable** | What the investor actually receives. |
| **Gross Payable** | The value distributed before deductions — used for fund totals and DPI/TVPI. |
| **Folio Amount** | Net payable converted to the investor's own currency. |
| **Payment Date** | Defaults to the distribution date. |
| **Percentage** | The investor's distribution percentage. |
| **Completed** | Whether the money has been confirmed sent. |
| **Notification Sent** | Whether the investor has been emailed. |

---

## Gross Payable vs Net Payable

This is the single most important concept in distributions.

```mermaid
flowchart TD
    A[Income share] --> N[Net payable]
    B[Return of capital share] --> N
    A --> G[Gross payable]
    B --> G
    T[− Tax] --> N
    E[− Expense] --> N
    R[− Reinvestment] --> N
    P[+ Income adjustments] --> N
    P --> G
```

- **Net Payable** = income + income adjustments − tax − expense + return of capital − reinvestment. This is the cash the investor gets.
- **Gross Payable** = income + income adjustments + return of capital. This is the full value distributed, before per-investor deductions.

Fund-level distribution totals and performance ratios (DPI, TVPI) use **gross**; the actual cash payment to the investor uses **net**.

### Worked illustration

An investor's share of a distribution is income 1,000, return of capital 500, reinvestment 200, plus two adjustments on their commitment: tax of 100 and a management-fee income credit of 50.

| Step | Calculation | Running result |
|------|-------------|----------------|
| Starting shares | income 1,000, return of capital 500, reinvestment 200 | — |
| Apply tax (−100, net only) | net adjustments = −100 | net −100, gross 0 |
| Apply income credit (+50, both) | net adjustments = −50; gross adjustments = +50 | net −50, gross +50 |
| **Net Payable** | 1,000 − 50 + 500 − 200 | **1,250** |
| **Gross Payable** | 1,000 + 50 + 500 | **1,550** |

The $300 gap between gross (1,550) and net (1,250) is the tax withheld plus the amount reinvested.

---

## Completing Payments

"Completing" a payment confirms the cash has been sent to the investor.

- **One payment:** open the payment and choose **Actions → Mark Payment Completed**.
- **All payments at once:** open the approved distribution and choose **Actions → Mark Payments Completed** — the system completes them in turn and reports how many succeeded. This is refused for a distribution that is not approved yet.

When a payment completes, the distribution's completed total updates. No email is sent: use **Send Payment Notifications** afterwards.

---

## Working Across Currencies

```mermaid
flowchart LR
    A[Fund currency<br/>income, net & gross payable] -->|rate on payment date| B[Folio currency<br/>what the investor receives]
    A -->|rate on payment date| C[Tracking currency<br/>cross-fund reporting]
```

- All distribution amounts are held in the **fund currency**.
- The **folio amount** is the net payable converted to the investor's own currency on the payment date.
- A **tracking currency** version supports cross-fund reporting.

Fund totals roll up the **gross** figures (and the tracking-currency net for completed payments) automatically.

---

## Investor Notifications

A distribution email is sent to an investor when **all** of these are true:

| Condition | Set on |
|-----------|--------|
| The payment is **Completed** | The payment |
| The distribution is **Approved** | The distribution |
| **Send Notification** = Yes | The distribution |
| The distribution was not loaded as a manual/historical import | The distribution |
| The investor is **not** set to skip notices (`skip_doc_gen` not Yes) | The commitment |
| The email hasn't already been sent (unless you force it) | The payment |

**Ways to send:**

- **In bulk** — choose **Actions → Send Payment Notifications** on the distribution to email everyone who hasn't yet been notified; the system reports the totals and emails you any errors.
- **Force-send one** — on a single payment, choose **Actions → Send Notification** (or **Resend Notification**). This only skips the "already sent" check; every other condition above still applies.

Completing a payment never sends an email on its own.

**The email** uses the subject "Capital Distribution: [Fund Name]", attaches the approved distribution notice and any manually added documents, honours a custom template if one applies (see [Custom Notification Templates](#custom-notification-templates) below), and copies the commitment's CC addresses. Investors set to **skip notices** receive nothing (this setting is shared with capital-call notices).

### Custom Notification Templates

By default, the payment notification email uses the system's standard wording. You can replace it with your own, at two levels:

- **A fund-wide default** — open the fund, go to its **Notifications** tab, and choose **New Distribution Notification** from the **New Notification** menu. This becomes the default template used by **every distribution in that fund** that doesn't already have its own override.
- **A distribution-specific override** — open a specific distribution, go to its own **Notification** tab, and create a notification the same way. This applies only to that one distribution.

A distribution's own template, when one exists, always takes priority over the fund's default. If you set up a distribution-specific template when a fund-wide default already exists, the form warns you that saving it will override the fund's default for that distribution.

```mermaid
sequenceDiagram
    participant Dist as Capital Distribution
    participant Fund

    Note over Dist,Fund: A payment notification email is about to be sent
    alt This distribution has its own template
        Dist-->>Dist: Use the distribution's own template
    else No template on the distribution
        Fund-->>Fund: Does the fund have a default template?
        alt Yes
            Fund-->>Dist: Use the fund's default template
        else No
            Dist-->>Dist: Use the standard system wording
        end
    end
```

In the template, **For Notification** is **Send notification** (the distribution payment email). The email always attaches the approved notice and any manually uploaded documents. For placeholders such as `{{net_payable_amount}}`, attachments and the other template fields, see [Custom Notifications](custom_notifications_user_guide).

---

## Generating Distribution Notices

The system can produce a personalised distribution notice document per payment.

- **For all payments:** open the distribution and choose **Actions → Generate Documents** — it uses your fund's **Distribution Template**.
- **For one payment:** open that payment and choose **Actions → Generate Documents**. (Blocked if the investor is set to skip notices.)
- **Per investor (per KYC):** if your fund is set to issue notices per KYC, investors with several folios get one combined notice.

A **Distribution Template** must exist (at fund or commitment level; add one with the fund's **Actions → Fund Setup → New Template**, see [Document Templates](document_templates_user_guide)), the investor must have a verified **KYC record** (unless the template has **Generate only when KYC is verified** unticked), and notices must be approved before they're attached to notification emails.

---

## Redeeming Fund Units

When a distribution represents a partial or full redemption of fund units:

1. Open the distribution.
2. Choose **Actions → Redeem Units** (shown only when unit prices are set).
3. The system records the unit redemptions against each completed payment in the background. A payment whose unit class has no price is skipped, and the error email names it; edit the distribution to add the price and run **Redeem Units** again.

Per-unit-class prices for the redemption are set on the distribution.

---

## Refreshing Adjustments After a Change

If line items behind an adjustment are added or corrected after payments exist, choose **Actions → Recompute Fees** on the distribution. The system re-reads each adjustment's line items and recalculates net and gross payable for every payment, emailing you any errors.

---

## Linking a Portfolio Company Sale

A distribution can be tied to one or more **portfolio company sales**, recording that the income came from those exits.

- **Loan interest (debt funds):** start from the fund's **Loans → Period close → Distribute interest** instead; see [Managing Loans](managing_loans_user_guide).
- **When creating:** pick the relevant sales under **Sold Investments** (locked once saved). The system sets **income** to the total gain and **return of capital** to the total cost of those investments, and tags those sales with this distribution.
- **When deleting:** the linked sales are simply unlinked (not deleted); the distribution and its payments are soft-deleted.

---

## Importing Distributions and Payments

You can bulk-load from spreadsheets, mainly for historical data.

**Distributions** — key columns: Fund, Title (unique per fund), Income, Date, Generate Payments, Payments Paid, Reinvestment, Distribution Basis, Face Value for Redemption, and Send Notification. A duplicate title in the same fund is rejected, exchange rates can be supplied for multi-currency funds, and imported distributions never email investors, whichever send action you use.

**Payments** — key columns: Fund, Capital Distribution (title), Income, Payment Date, Completed, Folio No, Face Value for Redemption, and Reinvestment. Each row is matched to the investor through the Folio No, so a commitment must already exist under the given folio; the investor's percentage is captured at import, and adjustments are applied automatically. Each folio appears once per distribution.

---

## Worked Example

**Setup**

- Fund: *Acme Growth Fund I*, currency **USD**, basis *Commitment Percentage*.
- *Company X* is sold for a **$10,000,000 gain** on **$6,000,000 of original cost** → income $10M, return of capital $6M.
- Three investors:

| Investor | Commitment % | Income share | Return of capital share |
|----------|-------------|--------------|--------------------------|
| Northwind LP | 50% | $5,000,000 | $3,000,000 |
| Briar Capital | 30% | $3,000,000 | $1,800,000 |
| Kestrel Family Office | 20% | $2,000,000 | $1,200,000 |

**Add an adjustment:** a 10% withholding **tax** on income for Kestrel only (a tax line item of $200,000 on Kestrel's commitment).

| Investor | Gross payable | Tax (net only) | Net payable |
|----------|---------------|----------------|-------------|
| Northwind LP | $8,000,000 | — | $8,000,000 |
| Briar Capital | $4,800,000 | — | $4,800,000 |
| Kestrel | $3,200,000 | −$200,000 | $3,000,000 |

**Totals:** the fund records **$16,000,000 gross** distributed (used for DPI/TVPI), while Kestrel's *cash* is $3,000,000 because $200,000 was withheld for tax.

---

## Frequently Asked Questions

### Maker–checker

**Why is Approve greyed out on my distribution?**
Your company has maker–checker switched on and you prepared this distribution: you created or imported it, or changed its figures or a payment's income. Use **Actions → Request approval** to email the approvers who did not prepare it. See [Maker–checker: a second person approves](#maker-checker-a-second-person-approves).

**Why was my distribution's approval withdrawn?**
With maker–checker on, changing a figure of an approved distribution (income, dates, a payment's amounts or a fee line) withdraws the approval in the same save, so approval always covers what investors receive. An approver who did not change them must approve it again.

### Navigation and getting there

**Where do I find distributions in CapHive?**
Sidebar → [**Funds → Funds**](/funds), open the fund, then choose **Cash Flows ▾ → Distributions** on the fund page. The tab lists every distribution with its name, distribution date, gross payable and approval status; click a row to open it. The [list of distributions across all your funds](/capital_distributions) shows them together. See [Where Distributions Fit](#where-distributions-fit).

**What is on a distribution's page?**
A stats strip, a warning if the payments no longer add up to the distribution, and a collapsible details card with the amounts and what was kept back, by fee name. Then **Edit**, **Delete** and **Actions**, and the tabs **Payments** (default), **Portfolio Investments** (when sold investments are linked), **Documents**, **Notification**, **Workflow** (company admins, when workflows are on) and **Payout Files** (US).

**Where are the approve, complete, redeem, notify and recompute actions?**
Open the distribution and click **Actions**, next to Edit and Delete. It holds **Approve** or **Request approval**, **Mark Payments Completed** and **Send Payment Notifications** (once approved), **Download Payout File** (US), **Redeem Units** (when unit prices are set), **Recompute Fees**, **Generate Documents**, **View Generated Notices To Approve**, **Run Readiness Check** (locked until that agent is enabled) and **Replicate Distribution**.

**Where do I see and work on the individual payments?**
Open the distribution; its **Payments** tab lists one row per folio. Click a row to open the payment, which has **Edit**, **Delete** and an **Actions** dropdown with **Mark Payment Completed**, **Preview Notification**, **Send Notification** (shown once the payment is completed; **Resend Notification** after a send) and **Generate Documents**. Its **Documents** tab holds the notice and its **Units** tab any redeemed units. See [Understanding a Distribution Payment](#understanding-a-distribution-payment).

**Where can I see how an investor's distribution share was worked out?**
Open the payment and read the **How this share was worked out** card: the basis, the percentage used, and that percentage of the income, face value for redemption and reinvestment. The working is saved when the payment is created, so editing the distribution later does not change it. Uploaded payments and older ones have no card. Fees are applied after the share.

**Where does an investor see their distributions?**
An investor with access to the fund opens it from **Funds** in their sidebar and expands the **Distributions** section, which lists their own payments with gross payable, net payable, payment date and completed flag. On the fund manager side, the same payments also appear on the commitment's **Cash Flows ▾ → Distributions** tab.

### Creating, updating and managing distributions

**How do I create a new distribution?**
On the fund's **Distributions** tab click [**New Distribution**](/capital_distributions/new). Go through the four steps (or click **Classic Form** for one page): title and date, then basis, any **Sold Investments**, amounts and unit prices, then adjustment rows with **Add Account Entries**, and **Save**. Payments are generated in the background unless the basis is "Upload". See [Creating a Distribution](#creating-a-distribution).

**How do I switch the distribution form back to one page?**
Click **Classic Form** above the steps on the new or edit distribution form. It shows every field on one page instead of the four steps, and saves exactly the same distribution. Click **Guided Wizard** beside it to go back to the steps.

**How do I distribute loan interest from a debt fund?**
Open the fund, choose **Portfolio ▾ → Loans**, open **Period close** and click **Distribute interest**. A new distribution opens with the cash interest received and not yet distributed already filled in as income. Check it, save it, then approve, complete and notify as with any distribution. See [Managing Loans](managing_loans_user_guide).

**How do I pay a whole distribution through my bank in one go?**
In the US, open an approved distribution and choose **Actions → Download Payout File**, then upload that file to your bank's portal. CapHive never sends money itself. Set the format once under the fund's **Actions → Fund Setup → Payout File Format**. See [Payout Files](payout_files_user_guide).

**How do I edit a distribution?**
Open the distribution and click **Edit** (needs update access on the fund). Only the title, distribution date, unit prices, completed flag, **Send Notification** setting, notes, custom fields and adjustment rows can change: the basis, sold investments, income, face value for redemption and reinvestment are locked once the distribution is saved. Changing the date opens a **Change Distribution Date** confirmation first.

**How do I delete a distribution?**
Open the distribution and click **Delete** (needs destroy access on the fund), then confirm. You are returned to the fund page. The distribution and its payments are soft-deleted and any linked sold investments are unlinked. See the delete question under *What happens when I …* below.

**How do I add, edit or delete a single payment?**
To edit or delete, open the payment from the **Payments** tab and use **Edit** or **Delete**; only the payment date and **Completed** can be edited, the amounts are locked. There is no button to add a single payment; the new-payment form can only be opened by address for a specific distribution (create access needed), so ask CapHive support for it, or for an "Upload" basis distribution use **Upload** on the Payments tab.

**How do I bulk upload or download distributions and payments?**
Distributions: on the fund's **Distributions** tab use **Upload** (an import of type CapitalDistribution) and **Download** (Excel). Payments: on the distribution's **Payments** tab use **Upload** (enabled only when the basis is "Upload") and **Download**. Generate Payments and Payments Paid can only be set through the distribution import. See [Importing Distributions and Payments](#importing-distributions-and-payments).

**How do I approve a distribution?**
Open the distribution and choose **Actions → Approve**, then confirm "This will mark the distribution as approved". The entry is shown to users with the **Approver** role and update access on the fund while the distribution is unapproved. See [Approving a Distribution](#approving-a-distribution).

**How do I mark payments as completed?**
All at once: open the approved distribution and choose **Actions → Mark Payments Completed**; the notice tells you how many payments were completed. One at a time: open the payment and choose **Actions → Mark Payment Completed**, or **Edit** it and tick **Completed**. See [Completing Payments](#completing-payments).

**How do I email investors about their distribution?**
After the distribution is approved and its payments are completed, choose **Actions → Send Payment Notifications** on the distribution to email everyone not yet notified. For one investor open the payment and choose **Actions → Send Notification** (or **Resend Notification**). Use **Actions → Preview Notification** on a payment to see the email first. See [Investor Notifications](#investor-notifications).

**How do I generate distribution notices?**
Choose **Actions → Generate Documents** on the distribution for every payment, or on a single payment for just that folio. A document tagged **Distribution Template** must exist on the fund or the commitment, and the folio's KYC must be verified unless that template allows otherwise. A user with the approver role then opens each notice from the payment's **Documents** tab and clicks **Approve**, so it is attached to the email. See [Generating Distribution Notices](#generating-distribution-notices).

**How do I add a distribution notice template?**
A distribution notice template is a Word file on the fund tagged **Distribution Template**. Open the fund → **Actions → Fund Setup → New Template**, set **Document For** to **Distribution Template**, upload the file and save. **Actions → Generate Documents** on a distribution then builds one notice per payment. See [Document Templates](document_templates_user_guide) for merge fields.

**How do I redeem fund units with a distribution?**
Enter a unit price per unit class on the distribution (form fields named "[class] Unit Price"), complete the payments, then choose **Actions → Redeem Units**. The entry only appears when unit prices are set. See [Redeeming Fund Units](#redeeming-fund-units).

**How do I start the next distribution from this one?**
Open the distribution and choose **Actions → Replicate Distribution**. A new, blank distribution opens with only this one's fee rows copied in, and a **Fund** field so you can use it for another fund. Enter the title, date and amounts yourself. Nothing is saved until you click **Save**, and the original is not changed.

**How do I use my own email wording for distribution emails?**
Open the fund's **Manage ▾ → Notifications** tab and choose **New Notification → New Distribution Notification** for a fund-wide default, or open the distribution's own **Notification** tab and choose **New Notification → New Distribution Notification** for a distribution-specific override. See [Custom Notification Templates](#custom-notification-templates).

**How do I customise the distribution notification email (distribution email template)?**
Fund → **Manage ▾ → Notifications** tab → **New Notification** → **New Distribution Notification** creates a default for every distribution in the fund; the distribution's **Notification** tab → **New Notification** → **New Distribution Notification** creates one for that distribution only, which wins over the default. **For Notification** is **Send notification**; write the subject and body and save. See [Custom Notifications](custom_notifications_user_guide).

**What permission do I need to work on distributions?**
The **Funds** module must be enabled for your login, plus an access right on the fund: **create** to add or replicate, **update** to edit, approve, complete, generate, notify, redeem and recompute, **destroy** to delete. Company admins have all of these automatically. A company admin grants access on the fund page's **Manage ▾ → Access** tab; without create access the **New Distribution** button is still shown but the form refuses to open.

### Why use distributions

**Why should I record distributions in CapHive rather than in a spreadsheet?**
The system splits the fund-level amounts across every folio, applies each investor's tax, expense and reinvestment adjustments from line items already on their commitment, keeps gross and net separate so DPI and TVPI stay correct, produces a personalised notice per payment, tracks which payments are complete and which investors were emailed, and shows the same figures to investors in their portal.

**What can I do with a distribution once it exists?**
Generate payments, review each investor's gross and net, approve, mark payments complete (singly or all at once), email investors with the approved notice attached, redeem fund units at the prices set on the distribution, recompute adjustments after corrections, run a readiness check, and copy its fee rows into the next distribution.

**What happens if I don't record distributions here?**
Distributed amounts on commitments and the fund stay at zero, so DPI, TVPI and RVPI are wrong, distribution notices and statements cannot show the pay-out, fund units are never redeemed, and investors see no distribution history in the portal.

**Who typically uses distributions?**
Fund finance or operations staff create and approve them and confirm payments; investor-relations staff generate notices and send the emails. Investors and their advisors see only their own payments in the portal.

**Why does the basis matter?**
It decides each folio's percentage. **Commitment Percentage** uses the commitment's share of the fund; **Investable Capital Percentage** uses the latest account entry of that name on or before the distribution date (falling back to the commitment percentage); **Upload** generates nothing and takes amounts from your spreadsheet. The basis cannot be changed after saving. See [How Each Investor's Share Is Allocated](#how-each-investors-share-is-allocated).

### What happens when I …

**What happens when I save a new distribution?**
The distribution appears unapproved on the fund's **Distributions** tab, and any sold investments you picked are tagged with it. Unless the basis is "Upload", a background job creates one payment per commitment in the fund, skipping folios that already have one, applies the adjustments and updates distributed totals on the distribution, commitments and fund. If an exchange rate is missing, no payment is created and you are told which. You get an in-app alert when it finishes. No investor is notified.

**What happens when I edit a distribution?**
The changes save immediately and no one is notified. Existing payments are not recalculated for new adjustment rows or unit prices; use **Recompute Fees** for adjustments. If you changed the distribution date, a background job re-dates every payment to the new date and then recomputes fees, sending you in-app progress alerts and an error email if any payment fails.

**What happens when I approve a distribution?**
The distribution is marked approved with your name. **Approve** disappears and **Mark Payments Completed** and **Send Payment Notifications** appear in the Actions menu, and payment emails become possible. No email is sent to anyone, and there is no Unapprove action on a distribution.

**What happens when I click Mark Payments Completed?**
Every payment on the distribution is marked completed one by one, with its adjustments, net and gross recomputed on save; the notice reports "N payments out of M marked as completed". The distribution's completed amount and the fund's tracking-currency distributed amount update. As the confirmation dialog says, no notification is sent: use **Send Payment Notifications** afterwards.

**What happens when I mark a single payment completed?**
The payment's **Completed** flag is set, its adjustments, net and gross are recomputed, and the distribution's completed amount updates. No email goes out automatically, even with **Send Notification** on; the **Send Notification** entry now appears on the payment. You can un-tick **Completed** again via **Edit**.

**What happens when I click Send Payment Notifications?**
A background job checks every payment not yet notified. It emails a payment only if the payment is completed, the distribution is approved with **Send Notification** on, the distribution was not imported, and the commitment does not have `skip_doc_gen` set to Yes; each sent payment is flagged Notification Sent. You receive an in-app summary of successes and failures, and an email listing failures. Already-notified investors are not emailed again.

**Who receives the distribution email, and by what channel?**
Every stakeholder (investor) user with approved investor access whose notification tags are blank or include "Distribution" and who can see the fund, plus the commitment's CC addresses. The email has the subject "Capital Distribution: [fund name]", attaches the approved generated notice and any manually added documents, and also lands in each recipient's in-app inbox (**My Inbox**).

**What happens when I click Send Notification or Resend Notification on one payment?**
The email goes straight away to that investor's recipients, even if it was sent before, and Notification Sent is set. The other conditions still apply: if the payment is not completed, the distribution is unapproved, **Send Notification** is off or the distribution was imported, you get a message listing the reason and nothing is sent. With `skip_doc_gen` Yes on the commitment it is refused outright. Sent emails cannot be recalled.

**What happens when I click Generate Documents?**
A background job builds one notice per payment from the **Distribution Template** and stores it on the payment's **Documents** tab as a generated, unapproved document. Payments whose folio KYC is not verified (unless the template allows it), or that already have an approved or signed notice, are skipped and listed in an error email. You get in-app progress alerts; investors receive nothing.

**What happens when I click Redeem Units?**
A background job creates a negative fund unit entry for each completed payment with a positive face value for redemption whose commitment has a unit type and no units yet on this payment: quantity is face value for redemption (with adjustments) divided by that class's unit price. Units show on the payment's **Units** tab, the commitment's and the fund's lists of units. Payments already redeemed, or whose class has no price, are skipped; errors are emailed to you.

**What happens when I click Recompute Fees?**
A background job re-reads the line items behind each adjustment and recalculates income with adjustments, net payable, gross payable and folio amount for every payment, updating the distribution, commitment and fund totals. You get in-app progress alerts and an email listing any failed payments. Investors are not notified, so decide whether completed or notified investors need a corrected notice. See [Refreshing Adjustments After a Change](#refreshing-adjustments-after-a-change).

**What happens when I delete a distribution?**
The distribution and all its payments are soft-deleted, their redeemed fund units are removed, distributed totals on the commitments and fund are reduced, and linked sold investments are unlinked so they can be picked for another distribution. No one is notified and emails already sent stay sent. A deleted distribution can be restored from [deleted distributions](/capital_distributions/show_deleted), but the sold-investment links are not restored.

**What happens when I delete a single payment?**
The payment is soft-deleted together with any fund units redeemed against it, and the distribution, commitment and fund totals drop by its amounts. The investor is not told. It can be restored from [deleted distribution payments](/capital_distribution_payments/show_deleted) (destroy access needed).

**What happens when I upload a distribution through Import?**
Each row creates a distribution marked as imported (a duplicate title in the fund is rejected). Payments are generated only when **Generate Payments** is Yes, and created already completed when **Payments Paid** is Yes. Imported distributions never email investors, whatever the **Send Notification** column says, because every send path skips imported distributions.

**What happens if the folio's KYC is not verified?**
Generate Documents skips that payment with "Investor Kyc not verified", so there is no notice to approve or attach, unless the template has **Generate only when KYC is verified** unticked. The payment itself can still be completed and emailed, just without a generated notice. Verify the KYC first (Sidebar → **Stakeholders → View Stakeholders**, open the stakeholder, **KYC** tab), then generate documents again.

### Troubleshooting and edge cases

**Why does my distribution have no step bar?**
Only distributions created after your company's distribution journeys were set up have one. Distributions created before then keep today's page; nothing is added to them later. If none of your new distributions show a step bar, the journeys were never set up: a company admin can choose **Set up journeys → Set up capital distribution journeys** on the [workflow templates](/workflow_templates) page. See [Tracking a Distribution](#tracking-a-distribution-the-journey-step-bar).

**Why are Generate notices and Approve notices shown as n/a?**
Because the fund has no **Distribution Template**, so no notice is ever made and the email goes without one. Add a template under the fund (**Actions → Fund Setup → New Template**, tag **Distribution Template**) and the two tasks apply from the next check. They are also n/a when investors are not emailed at all: an imported distribution, **Send Notification** off, or every commitment set to Skip Doc Gen.

**Why did the step bar move back to an earlier task?**
Something undid earlier work, and the panel names it, for example "Fees were recomputed after the notices were generated". Recompute Fees, a date change or a payment's figures changing make the notices out of date: unapprove them on the Documents screen, then click **Generate Documents** (approved notices are never replaced). Deleting a payment, unticking **Completed** or deleting redeemed units move back the matching task.

**My distribution was saved but has no payments - why?**
Most often an exchange rate is missing: if any folio is in another currency and there is no rate on or before the distribution date, no payments are created for anyone. The alert and email name the currency and date. Add the rate and the payments appear within about an hour; CapHive checks hourly for 7 days. On an **Upload** distribution you add the payments yourself.

**Why does my distribution say its payments no longer add up?**
The warning at the top of the page compares the distribution's income, face value for redemption and reinvestment with the sum of its payments. They differ when a figure was changed, or a payment deleted, after the payments were created, because payments keep the amounts they were made with. It names who changed the distribution and when, if that was the cause.

**Redeem Units ran but some investors have no units redeemed - why?**
The error email gives the reason per payment: the payment is not completed, it has no face value for redemption, the commitment has no unit type, or the distribution has no price for that unit class. Add a missing price with **Edit** on the distribution and run **Actions → Redeem Units** again; payments already redeemed are skipped.

**Can I move a distribution payment to another investor or distribution?**
No. A payment's commitment and distribution are fixed once it is created. If a payment belongs to the wrong folio, delete it and add it correctly: upload it again on an **Upload** distribution, or ask CapHive support for the payment form on any other.

**Why was my sign-off on the distribution reset?**
Your sign-off was given before an undo that moved the journey back past your step, so it no longer covers the current figures. You get an email naming the change; sign off again once the earlier tasks are done. An admin can tick **Keep sign-off when moved back** on the approval step to opt it out.

**Why does the CFO sign-off show as n/a?**
Nobody has been picked to sign off yet. The step is set up with no approver; a company admin edits the **CFO sign-off** step of the Full journey under the [workflow templates](/workflow_templates) and picks the approver(s). Distributions created after that wait for the sign-off; ones created before keep it as n/a, because a journey's approvers are fixed when it starts.

**Why can't I see Approve on a distribution?**
Approving needs the **Approver** role as well as update access on the fund (the same as capital calls), and the distribution must not be approved already. Ask a company admin to give you the role.

**Do I need to refresh the distribution page to see the journey move on?**
No. When the background work finishes (payments generated, notices generated, emails sent, units redeemed) or a colleague approves, completes or emails, the step bar and panel update by themselves on every open page.

**Where has the step bar gone on an old distribution?**
It is hidden, not removed. A journey hides itself a day after its last task passed, so a settled distribution opens on its figures rather than on a finished checklist. Click the green route icon in the breadcrumb bar at the top of the page (next to the heart and the user guide icon) to show the whole journey again, including when each task was done; click it again to put it away. The icon only appears on records whose journey is complete.

**Mark Payments Completed or Send Payment Notifications is missing from the Actions menu - why?**
Both only appear once the distribution is **approved** and you have update access on the fund (an imported distribution can be completed without approval). A single payment can't be completed before then either. **Redeem Units** only appears when unit prices are set on the distribution, and **Send Notification** on a single payment only appears after that payment is completed.

**I completed the payments but investors got no email - why?**
Completing never sends email on its own. Choose **Actions → Send Payment Notifications** on the distribution. If some investors still receive nothing, check the error summary: the distribution may be imported, **Send Notification** may be off, the commitment may have `skip_doc_gen` Yes, or the investor may have no approved user subscribed to Distribution notifications.

**Can I undo an approval or a completed payment?**
There is no Unapprove action on a distribution; contact support if it was approved by mistake. A completed payment can be reversed by opening it, clicking **Edit** and un-ticking **Completed**, but an email already sent cannot be recalled, so tell the investor directly.

**Why can't I change the income or basis after saving?**
The basis, sold investments, income, face value for redemption and reinvestment fields are disabled on the edit form because payments were already split from them. To correct them, delete the distribution and create it again. **Actions → Replicate Distribution** first gives you a new form with the same fee rows.

**Can I add a payment for an investor who was missed?**
Check first: Commitment Percentage and Investable Capital Percentage generate a payment for every commitment in the fund, so a missed folio usually means the commitment was added later or failed (see the error email). Add the missing payment on the new-payment form for that distribution (there is no button for it; ask CapHive support for the form) and pick the investor, folio, income and payment date; this form only saves the income, so load face value for redemption and reinvestment through a payment upload instead.

**Can two investors get different percentages in one distribution?**
Yes. Under the Investable Capital Percentage basis each folio's share comes from its own stored figure, and under the Upload basis each row carries its own amounts.

**What's the difference between gross and net payable?**
Gross is the full value distributed before per-investor deductions; net is the actual cash the investor receives. Fund totals and DPI/TVPI use gross; the investor payment uses net. See [Gross Payable vs Net Payable](#gross-payable-vs-net-payable).

**Why would gross be higher than net?**
Because tax, expense and reinvestment adjustments reduce net but not gross. The gap is what was withheld from, or reinvested for, the investor.

**What does reinvestment do?**
It is an amount the investor is treated as earning but which is immediately reinvested rather than paid in cash. It reduces net payable and shows as its own line on the notice. The **Create Account Entry** link under Reinvestment on the distribution page pre-fills a fund account entry for it.

**What is "Display Only" for?**
It puts an informational line on the notice (for example a breakdown of accrued fees) without changing any amount. See [Per-Investor Adjustments (Distribution Fees)](#per-investor-adjustments-distribution-fees).

**When is "Payments Paid" useful?**
For loading historical distributions through the import: it creates every generated payment already completed so you don't complete them one by one. It is not on the on-screen form, and imported distributions never email investors.

**Does approving a distribution send notifications?**
No. Approval sends nothing; it only unlocks **Mark Payments Completed** and **Send Payment Notifications**. Emails go out only when you use one of the send actions on completed payments. See [Investor Notifications](#investor-notifications).

**Can investors see a distribution before I approve it?**
Yes. The investor's **Distributions** list on the fund is not filtered by approval or completion, so an investor with access to the fund sees their payment as soon as it is generated. Check figures before generating, or generate payments when you are ready to share them.

**I corrected a tax line item after payments were generated - what now?**
Open the distribution and choose **Actions → Recompute Fees**. Every payment's adjustments, net and gross are recalculated and any errors are emailed to you. See [Refreshing Adjustments After a Change](#refreshing-adjustments-after-a-change).

**Generate Documents on a payment says notice cannot be generated - why?**
The commitment has `skip_doc_gen` set to Yes, which blocks both notice generation and emails for that folio from the payment page. Edit the commitment to clear it if the investor should receive notices.

**The Upload button on the Payments tab is disabled - why?**
Payment upload is only allowed for distributions whose basis is "Upload"; the tooltip says so. For other bases the payments are generated by the system, so fix amounts through adjustments and **Recompute Fees** instead.

---

## Related Guides

- [Capital Commitments](capital_commitments_user_guide) - each payment belongs to a commitment, where `skip_doc_gen`, CC addresses and folio currency live.
- [Capital Calls](capital_calls_user_guide) - the mirror-image flow for drawing money in.
- [Fund Units](fund_units_user_guide) - units redeemed by **Redeem Units** at the distribution's unit prices.
- [Managing Loans](managing_loans_user_guide) - distributing the interest a debt fund has collected.
- [Payout Files](payout_files_user_guide) - one bank file that pays every investor (US).
- [Portfolio Investments](portfolio_investments_user_guide) - the sold investments whose gain and cost pre-fill income and face value for redemption.
- [Fund Commitment Notifications](fund_commitment_notifications_user_guide) - ad-hoc emails to commitment holders sent from the same fund **Notifications** tab.
- [Custom Notifications](custom_notifications_user_guide) - distribution payment email templates, placeholders and attachments.
- [Tracking Currency](tracking_currency_guide) - the reporting currency used for tracking net payable totals.
- [Investor KYC](investor_kyc_user_guide) - notices are only generated for folios with a verified KYC.
- [Distribution Readiness Agent](agents/distribution_readiness_agent_user_guide) - the AI check run from **Actions → Run Readiness Check**.
- [Document Templates](document_templates_user_guide) - adding the Distribution Template Word file that notices are generated from.
