# Investment Opportunity User Guide

**Investment Opportunities** let a fund manager put a deal or fundraise in front of a chosen set of investors, collect their **interests** (expressions of interest, or **EOIs**), and share the raise among them. Each opportunity has an investor-facing page, documents and a private data room, marketing content, a track record, and a list of interests with approval, KYC and allocation.

> **Where to find it:** Sidebar → [**Opportunities**](/investment_opportunities), shown when both your company and your user have the *Investment Opportunities* feature (`enable_inv_opportunities`). Create one with [**New opportunity**](/investment_opportunities/new); open one for its **Allocation** and **Notify investors** menus and the **Interests, Documents, Overview, Manage** tabs. Creating, editing and allocating need create/update rights on the opportunity (company admins have them for every opportunity).

This guide walks through the whole journey — from creating an opportunity to notifying investors of their final allocation.

---

## Table of Contents

1. [The Opportunity Journey](#the-opportunity-journey)
2. [Who Does What (Roles)](#who-does-what-roles)
3. [Creating an Opportunity](#creating-an-opportunity)
4. [Enriching the Opportunity](#enriching-the-opportunity)
5. [Controlling Who Can See It](#controlling-who-can-see-it)
6. [The Investor Preview](#the-investor-preview)
7. [Notifying Investors](#notifying-investors)
8. [The Expression of Interest Workflow](#the-expression-of-interest-workflow)
9. [The Allocation Process](#the-allocation-process)
10. [Worked Allocation Example](#worked-allocation-example)
11. [Tracking Progress](#tracking-progress)
12. [Frequently Asked Questions](#frequently-asked-questions)

---

## The Opportunity Journey

```mermaid
flowchart LR
    A[Create opportunity] --> B[Add content,<br/>documents, track record]
    B --> C[Grant investor access]
    C --> D[Notify investors: Open]
    D --> E[Investors submit EOIs]
    E --> F[Approve EOIs]
    F --> G[Close submissions]
    G --> H[Run allocation]
    H --> I[Review & finalise]
    I --> K[Notify investors: Allocated]
```

---

## Who Does What (Roles)

| Role | What they can do |
|------|------------------|
| **Fund Admin** | Create, edit, and delete opportunities; manage access, documents, content, track record, and notifications. |
| **Approver** | Everything a fund admin can do, plus approve or unapprove individual EOIs. |
| **Relationship Manager (RM)** | Submit EOIs on behalf of their clients and view those EOIs. RMs cannot edit an EOI after submitting it. |
| **Investor** | View opportunities they've been given access to, submit their own EOI, change or withdraw it while it is unapproved, and open the data room if granted. |

> The Investment Opportunities feature must be switched on for your account. If you don't see the menu, ask your administrator to enable it.

---

## Creating an Opportunity

Go to **Opportunities** in the sidebar → **New opportunity**.

### Required information

| Field | What it's for |
|-------|---------------|
| **Company name** | The deal or company name, shown as the title. |
| **Raise** | The total being raised. The progress bar shows how much of it approved EOIs cover. |
| **Min ticket** | The smallest amount an investor may express interest for. EOIs below this are refused. |
| **Currency** | The currency for all amounts. Defaults to your entity's currency. |
| **Last date** | Investors can add an EOI up to and including this day. Defaults to one month out. |

### Optional information

| Field | What it's for |
|-------|---------------|
| **Valuation** | The deal/company valuation. For your firm: shown under **Overview → Details**. |
| **Logo** | The company logo for the card. Initials are shown without one. |
| **Tags** | Labels like `SaaS, Series B, Healthcare`, separated by commas, for filtering the opportunity list. |
| **Thesis** | The investment thesis or deal description, the first thing investors read. The section is hidden when blank. |
| **Show key figures** | Shows the raise, minimum ticket and last date at the top of the investor's page. |
| **Take interest online** | Shows the **Express interest** button (on by default). Switch it off to take EOIs only through your own staff. |
| **Allow a share link** | A private link lets anyone view the investor's page *without logging in*, for 7 days. |
| **Ask for KYC** | On: an investor onboarded into this opportunity gets a blank KYC, which can't be skipped, and you can't approve an interest until you have verified their KYC. You can turn it on later: whoever already moved forward stays there. Off (the default): no KYC is created or needed. Shown only if your firm uses KYCs |
| **KYC form for individuals / non individuals** | Shown with **Ask for KYC** on, if you have more than one KYC form of that type. New KYCs use the form you choose, and a KYC on another form can't be linked. **Any form** accepts all of them |

Click **Save** to create the opportunity and open its detail page.

---

## Enriching the Opportunity

The detail page has four tabs: **Interests**, **Documents**, **Overview** (**Details**, **Widgets**, **Track Record**) and **Manage** (**Tasks**, **Notes**, **Events**, **Access Rights**, **Notifications**).

### Documents and data room

- **Documents** — files shown by default on the preview: offering memoranda, term sheets, pitch decks, and the like.
- **Data Room** — a separate, private folder. Its documents are shown only to investors for whom you chose **Open data room** on their EOI.

### Content sections (Widgets)

**Widgets** are rich content blocks that make up the body of the preview — market opportunity, team bios, product highlights, financial projections, and so on. Each has a title, a short intro, a main body, an optional image or video (positioned left/right/centre, or an embedded YouTube video, pasted as YouTube's embed code), and an optional link. They appear in the order you add them, so arrange them to tell the full story.

### Track record

**Track Record** entries appear as highlight cards on the preview (for example "3.2× Realised MOIC" or "$500M AUM"). Each has a name, an optional prefix and suffix (like `$` or `Cr`), the value, and an optional explanatory note.

---

## Controlling Who Can See It

The **Manage → Access Rights** screen decides which investors can see the opportunity and submit an EOI.

- Add investors or investor groups individually.
- An added investor immediately gains view access and is included in notification recipient lists.

Before sending a notice, use **Notify investors → Who gets notified** to check the list. An investor with access but no approved contact is marked **No contact**.

---

## The Investor Preview

Click **Preview as investor** to see the opportunity as an investor does:

- **Header** — company name, tags, **Open until** the last date or **Closed**, and **Copy link** when a share link is allowed.
- **Key figures** — raise, minimum ticket and last date (when **Show key figures** is on). How much has been approved so far is not shown to investors.
- **Thesis** — hidden when blank.
- **Content sections** — all your widgets, in order.
- **Track record** — the highlight cards.
- **Documents** — everything in the opportunity's documents folder.
- **Express interest** — for an investor with no EOI yet, or with another KYC to take part through, while the opportunity takes interests and **Take interest online** is on. After it closes, the panel says when it stopped and to contact you.
- **Your interest** — for an investor who sent one: **Sent**, **Under review** or **Approved**, then **Allocated**, with the amounts, and **Change** and **Withdraw** until it is approved.
- **Data Room** — shown to investors you opened it for (and always to fund managers).

### The shareable link

With **Allow a share link** on, click **Copy link** on the preview to copy a private, signed link that lets advisors or prospective investors view the page without an account. The link expires after 7 days. They can't submit an EOI from that link — they'd need to log in for that.

---

## Notifying Investors

Send notices from the **Notify investors** menu on the detail page (**Manage → Notifications** holds your custom templates).

| Notice | Use it to |
|--------------|-----------|
| **Tell them it is open** | Announce that investors can now place EOIs. |
| **Tell them it is allocated** | Announce that final allocations are set. |

Both go to all investors with access. Any enabled custom notification template for opportunities (created under **Manage → Notifications**) appears as an extra **Send …** item with its own subject, body and attachments. The popup says how many contacts at how many investors get it before you click **Send**, and **Who gets notified** lists them.

Firms with the SPV feature: investors see their amount only once allocations are locked. If they are not locked yet, the popup of **Tell them it is allocated** warns you.

---

## The Expression of Interest Workflow

```mermaid
flowchart TD
    A[Investor opens the opportunity] --> B[Express interest]
    B --> C[Enter amount + notes]
    C --> D[EOI is Waiting]
    D --> E{Approver reviews}
    E -->|Approve| F[Counts toward the raise]
    D -->|Investor changes it| D
    D -->|Investor withdraws it| X[Withdrawn: your notes and documents stay]
    F --> G[Allocate or set by hand]
```

### How investors submit

1. Open the opportunity (from a notification, a link, or the portal listing).
2. Click **Express interest**.
3. Enter the **amount** (must be at least the minimum ticket and no more than the raise), optionally link a **KYC record**, and add any **notes**.
4. **Save.** The EOI is **Waiting**, and the investor is automatically granted access. Your staff are told of a new EOI by email and in-app: those tagged for opportunities, or every active employee if nobody is tagged.

> Until it is approved, the investor can **Change** the EOI (the amount only while the opportunity takes interests) or **Withdraw** it. After approval, ask the firm to unapprove it first.

### How advisors submit for clients

| The client is | What to do |
|---|---|
| Already your stakeholder | **Access Rights** tab → **Add Investor Advisor**. The advisor switches to the client and submits as the investor does |
| New to you | **Access Rights** tab → **Onboarding Partners** → **Give Onboard**. The advisor adds the prospect and their interest from **Onboard LPs**, and you approve or decline it |

See the [Investor Advisor guide](investor_advisor_user_guide). Relationship managers (RMs) are being replaced by advisors and no new ones can be made. The next paragraph covers RM interests already sent.

Relationship managers can submit on behalf of clients, additionally providing the investor's **name**, **email**, and a **KYC record** (required before approval). When an RM's EOI is approved, the system finds or creates the investor record from that name and email and links the KYC to them; unapproving reverses this.

### Approving EOIs

Users with the *Approver* role approve or unapprove EOIs from the row menu on the **Interests** tab, or on the EOI's own page. The popup says what changes and who is told. Approving adds the EOI's amount to the approved total; unapproving takes it out. For an RM-submitted EOI without a KYC record, **Approve** is greyed out until a KYC is linked.

An approver can also tick **Approve** when changing an EOI's row on the **Allocations** page. It does the same as the **Approve** button.

### KYC, verification and data room

- **Link KYC**, on the EOI's page, links one of that investor's own KYCs. It works before and after approval.
- **Mark as verified** is your firm's own check (for example that KYC, documents and transfer are done). It doesn't affect allocation maths, and investors never see it.
- **Open data room** lets that investor read the data room's documents; **Close data room** stops it. Both work before and after approval, from the row menu or the EOI's page.

### Documents, notes and tasks on an EOI

The EOI's page has three tabs:

| Tab | What it holds | Does the investor see it? |
|-----|---------------|---------------------------|
| **Documents** | Files on this EOI | Yes, except generated documents until they are approved |
| **Notes** | Your firm's own remarks | Never |
| **Tasks** | Follow-ups on this EOI | Only a task raised with them |

Press **Q** on an EOI or an opportunity to open the side panel with its tasks, notes, events and documents, and **Add** to any of them. What you add also shows in the open tab, without reloading. Investors do not have this panel.

### Filtering EOIs

The filter button beside **New interest** and **Download** opens a list with counts: **All, Awaiting approval, Approved, Allocated, Set by hand**. Click an investor's name to open their EOI. Investors and RMs see only the filters that match EOIs of theirs.

---

## The Allocation Process

```mermaid
flowchart LR
    A[Close submissions] --> B[Run automatic allocation]
    B --> C[Review & adjust under View allocations]
    C --> E[Notify investors]
```

### Step 1 — Lock EOIs

After the **Last date**, investors can no longer add an EOI or change its amount, and **New interest** and **Express interest** are not shown to them; your staff with create rights can still record a late one. To close sooner, and to your staff too, use **Allocation** → **Lock interests** (it toggles to **Unlock interests**).

### Step 2 — Run automatic allocation

Click **Allocate**. The system works in the background: it keeps allocations marked **Set by hand**, resets the others to zero, then calculates a proportional allocation for each other approved EOI from what is left of the raise, and if the raise is **over-subscribed** it applies a pro-rata haircut so the total comes back to the target. A message says the allocation has started — refresh after a moment.

> The allocation each approved investor receives = their EOI amount × (target raise ÷ total approved EOIs), capped so a fully- or under-subscribed raise gives everyone their full amount.

### Step 3 — Review and adjust

Click **Allocation** → **View allocations**: every EOI with what was asked, allocated and the share. Search by investor, or use the filter button. **Change** on a row lets you set the **Allocated** amount, **Approve** (approvers, on an unapproved EOI), **Verified** and **Comment**, then **Save**. It works on approved EOIs too, and nobody is told again. The row says how much of the raise is still free. An amount you change is marked **Set by hand** and is kept when **Allocate** is run again; **Use calculated** hands it back to the calculation.

### Step 4 — Lock allocations

Firms with the SPV feature have **Allocation** → **Lock allocations**. While it is on, allocations cannot be run, set by hand or cleared until someone clicks **Unlock allocations**. Locking is also what shows investors of these firms their amount: until then they see **Being worked out**. In other firms, investors see their amount as soon as it is worked out; restrict who has update rights on the opportunity to stop changes.

### Step 5 — Notify investors

Send **Notify investors → Tell them it is allocated** to tell investors their final allocation.

---

## Worked Allocation Example

A deal targets a **$100M** raise. After approvals, EOIs total **$150M** — 150% subscribed, so everyone is scaled back to fit $100M.

> Scale factor = target ÷ total approved = 100 ÷ 150 = **66.67%**

| Investor | EOI amount | Allocation (× 66.67%) |
|----------|-----------|------------------------|
| Northwind LP | $60M | $40.0M |
| Briar Capital | $50M | $33.3M |
| Kestrel Family Office | $40M | $26.7M |
| **Total** | **$150M** | **$100M** |

If the raise had instead come in **under** target — say $80M of EOIs against the $100M raise — no haircut applies and each investor receives their full stated amount.

You can still override a single allocation under **View allocations** (for example to honour a strategic investor's full ask). If Northwind LP is set to $60M by hand, the next **Allocate** keeps it and shares the remaining $40M: Briar Capital $22.2M and Kestrel Family Office $17.8M.

---

## Tracking Progress

The detail page shows four cards: **Raise** (the target), **Asked** (every EOI), **Approved** (approved EOIs, and their share of the raise) and **Left to allocate**. The line under them says what to do next. In the opportunities list, each card shows how much is approved, how many EOIs are **waiting**, and the days left.

Each EOI has its own page (click the investor's name) with what the investor sent, a **For your firm only** card with the KYC, verified mark, data room and comment, and tabs for documents and tasks.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find Investment Opportunities in CapHive?**
Sidebar → [**Opportunities**](/investment_opportunities). The item appears only when the *Investment Opportunities* feature is enabled for both your company and your user; ask your administrator if it is missing. Click a card to open the opportunity.

**Where do investors (LPs) and RMs find an opportunity?**
An investor or RM login with the feature sees the same **Opportunities** sidebar item, listing only opportunities they have access to. They can also follow the link in the "open for interests" email or in-app notification, or use **Investment Opportunities** in the fund's dropdown on the investor [**Investments**](/entities/investor_entities) page.

**Why is Approve greyed out on an interest?**
Hover over it for the reason. With **Ask for KYC** on, the interest is **Waiting for KYC** until its KYC is linked and verified. Link one from the interest's menu, then verify the KYC on its own page.

**What do investors see when an opportunity asks for a KYC?**
They choose one of their KYCs on the interest form. An investor with none chooses individual or non individual, and saving opens a blank KYC to fill in and emails them its link.

**What is on the opportunity detail page?**
For users who can edit it: **Edit**, **Preview as investor**, the **Allocation** menu (**Lock interests**, **Allocate**, **View allocations**, **Investors**), the **Notify investors** menu and **Delete**; then four cards and the next step. Below are the tabs **Interests**, **Documents**, **Overview** (**Details**, **Widgets**, **Track Record**) and **Manage** (**Tasks**, **Notes**, **Events**, **Access Rights**, **Notifications**). See [Enriching the Opportunity](#enriching-the-opportunity).

**How do I see the page the way an investor sees it?**
Click **Preview as investor** on the detail page. Users without edit rights (investors, RMs) always get this page. See [The Investor Preview](#the-investor-preview).

**Where is the Allocations page (Finalize Allocations)?**
Open the opportunity → **Allocation** → **View allocations**. It lists every EOI, with a search and a filter button. See [Step 3 — Review and adjust](#step-3--review-and-adjust).

**How do I filter or search opportunities?**
Use the filter button beside **New opportunity**: **All**, **Open**, **Closed**, **Allocations locked** and, for firms with the SPV feature, **Converted to SPV**; choose a **Tag**; or search by name or tag. They work together. Switch between cards and a table with the buttons on the right. Tags come from the **Tags** field on the opportunity form.

### Creating, updating and managing opportunities

**How do I create an investment opportunity?**
Sidebar → **Opportunities** → [**New opportunity**](/investment_opportunities/new). Enter **Company name**, **Raise**, **Min ticket**, **Currency** and **Last date** (defaults to one month out), optionally a logo, tags, thesis and valuation, choose what investors see with **Show key figures**, **Take interest online** and **Allow a share link**, then **Save**. See [Creating an Opportunity](#creating-an-opportunity).

**How do I edit an opportunity?**
Open it and click **Edit**. Every field on the create form stays editable, even after EOIs have arrived; changing the raise amount or minimum ticket does not re-check existing EOIs until they are next saved.

**How do I delete an opportunity?**
Open it, click **Delete** and confirm. Only users with destroy rights on the opportunity (or company admins) see the button.

**How do I add documents and a data room?**
Open the opportunity → **Documents** tab. Files in the opportunity's folder show on the investor's page; the **Data Room** sub-folder (created automatically) is shown only to investors you chose **Open data room** for. See [Documents and data room](#documents-and-data-room).

**How do I add content sections and track-record cards?**
Open the opportunity → **Overview → Widgets** → **New Widget** for rich content blocks, or **Overview → Track Record** → **New Track Record** for highlight cards such as "3.2× MOIC". Both appear on the preview in the order added. See [Content sections (Widgets)](#content-sections-widgets).

**How do I add a YouTube video to an opportunity?**
On YouTube choose **Share → Embed** and copy the code. In CapHive open the opportunity → **Overview → Widgets**, edit the widget, paste the code into **Embed YouTube Videos** and save. A plain video link, code from another site, or extra text around the code is refused.

**How do I give investors access to an opportunity?**
Open the opportunity → **Manage → Access Rights** and add Stakeholders (investors) or investor categories. Tick **Send Notification** on the access-right form if you want them emailed that they have been granted access. See [Controlling Who Can See It](#controlling-who-can-see-it).

**How do I submit an EOI for an investor myself?**
Open the opportunity → **Interests** tab → **New interest**. Select the investor, enter the amount (at least the minimum ticket, at most the raise), optionally a KYC, and switch on the data room for them if you wish, then save.

**How does an investor or RM submit an EOI?**
From the opportunity they click **Express interest** (shown while the opportunity takes interests and **Take interest online** is on), enter the amount, optional KYC and notes, and save. An RM also enters the **Client name** and **Client email**. See [How investors submit](#how-investors-submit).

**How do I approve or unapprove an EOI?**
Open the opportunity → **Interests** tab → the row's **Actions** menu → **Approve** or **Unapprove**, and confirm. The same buttons are on the EOI's page. Only users holding the *Approver* role (with update rights on the opportunity) see them. See [Approving EOIs](#approving-eois).

**How do I edit or delete an EOI?**
Click the investor's name and use **Edit** or **Delete**. Both work only while the EOI is unapproved; unapprove it first to change or remove an approved EOI. Investors can change or withdraw their own unapproved EOI; deleting one needs employee destroy rights.

**How does an investor withdraw an EOI?**
They open the opportunity and click **Withdraw** under **Your interest**, while the EOI is unapproved and the opportunity still takes interests. Nobody is notified, and they can send a new one. After approval, unapprove it first.

**What happens to our notes and documents when an investor withdraws an EOI?**
They are kept. The EOI no longer counts towards the raise, cannot be approved or allocated, and its data room access is closed. To see it, choose **Withdrawn** in the quick filter of the **Interests** tab (offered once there is one) and click the investor's name. **Delete** removes it with its notes and documents.

**Can an investor send more than one EOI for the same opportunity?**
Yes, one for each of their KYCs, for example themselves and their family trust. Once their first EOI has a KYC and they have another one, **Express interest** shows again and lists only the KYCs not used yet. The same KYC cannot be used twice, and an investor can only choose their own KYCs. Your staff can add any number from **New interest**.

**How do I link a KYC to an EOI that is already approved?**
Click the investor's name on the **Interests** tab, then **Link KYC** in the **For your firm only** card and choose one of that investor's KYCs. If they have none, **New KYC** creates one. Approval and amounts do not change.

**How do I run and adjust the allocation?**
**Allocation** → **Allocate** calculates allocations in the background; then **Allocation** → **View allocations** and click **Change** on a row to set the amount, **Verified** and **Comment**, then **Save**. **Set allocation** in a row's menu on the **Interests** tab opens that row for you. See [The Allocation Process](#the-allocation-process).

**How do I send the "open" or "allocated" email to investors?**
Open the opportunity → **Notify investors** → **Tell them it is open** or **Tell them it is allocated**, check how many people get it, and click **Send**. Enabled custom templates for opportunities appear as extra **Send <subject>** items. See [Notifying Investors](#notifying-investors).

**How do I create a custom notification template for opportunities?**
Open any opportunity → **Manage → Notifications** → **New Notification**. Templates created here are saved for your company with type *Investment Opportunity* and appear in the **Notify investors** menu of every opportunity once enabled.

**How do I customise the "open" or "allocated" email (email template) for investment opportunities?**
Open any opportunity → **Manage → Notifications** → **New Notification** → **New Custom Notification**, choose **Notify open for interests** or **Notify allocation** in **For Notification**, write the subject and body and save (Company Admin role). While enabled it replaces the wording of **Tell them it is open** or **Tell them it is allocated** for every opportunity. See [Custom Notifications](custom_notifications_user_guide).

**How do I export the EOIs?**
Open the opportunity → **Interests** tab → **Download** for an Excel sheet of the EOIs you can see.

**Who can create, edit or approve opportunities and EOIs?**
Anyone with the feature can list opportunities; creating needs create rights and editing, allocating and sending notifications need update rights on the opportunity (company admins have all). Approving needs the *Approver* role as well. Investors and RMs can submit EOIs on opportunities they have access to.

### Why use investment opportunities

**Why should I run a raise through Investment Opportunities instead of email and a spreadsheet?**
Every investor sees the same polished preview, documents and data room, submits EOIs into one tracked pipeline, and the approved total and progress bar update automatically. Pro-rata allocation is calculated for you and the open and allocated emails go to exactly the investors with access.

**What can I do with an opportunity?**
Market a deal to a chosen set of investors, share a no-login preview link, collect and approve EOIs (including RM-submitted ones), control data-room access per EOI, calculate and override allocations, and notify investors of the outcome. See [The Opportunity Journey](#the-opportunity-journey).

**Who typically uses Investment Opportunities?**
Fund managers and IR teams create and allocate opportunities, approvers sign off EOIs, relationship managers submit interest for their clients, and investors review the preview and express interest. See [Who Does What (Roles)](#who-does-what-roles).

**What happens if I don't grant access rights?**
No investor can see the opportunity, notices reach nobody (they go only to investors with access), and **Who gets notified** shows an empty list. Only people who already submitted an EOI get access automatically.

### What happens when I…

**What happens when I create an opportunity?**
The opportunity is saved with a document folder and an empty **Data Room** sub-folder, and you land on its detail page. No one is notified; investors see nothing until you grant access rights.

**What happens when I edit an opportunity?**
The changes show immediately on the detail page and preview, and cached investor dashboards are refreshed. No one is notified. Existing EOIs are not re-validated, so an EOI can end up below a raised minimum ticket until it is next saved.

**What happens when I delete an opportunity?**
The opportunity is permanently removed together with all its EOIs, access rights, widgets, track records, documents and data room. No one is notified and it cannot be undone.

**What happens when I grant an investor access?**
An access right is created, the investor's users can open the opportunity and submit an EOI, the same access is copied to the data-room folder, and the investor joins the notification recipient list. They are emailed only if **Send Notification** was ticked on the access right.

**What happens when an investor or RM submits an EOI?**
The EOI is created unapproved (**Waiting**) and appears on the **Interests** tab, and the submitter's investor record is automatically given access to the opportunity. It does not count toward the approved total yet. Your staff tagged for opportunities (or every active employee, if nobody is tagged) get an email and an in-app notification.

**What happens when I approve an EOI?**
Its amount is added to the approved total and progress bar, and the investor's users receive an email ("Expression Of Interest received for: <company>") plus an in-app notification. For an RM-submitted EOI the system also finds or creates a Stakeholder from the client's name and email and moves the attached KYC to that Stakeholder.

**What happens when I unapprove an EOI?**
Its amount is removed from the approved total, and for an RM EOI the KYC is moved back to the RM's investor record (the Stakeholder created on approval stays). No one is notified. The EOI becomes editable again, but its existing allocation amount is not cleared until you re-run **Allocate**.

**What happens when an investor changes the amount on their EOI?**
The new amount is saved and the EOI stays **Waiting** for approval. Investors cannot change an approved EOI, or the amount once the opportunity is closed or locked.

**What happens when I click Allocate?**
A background job gives each approved EOI its amount scaled by target ÷ total approved (no haircut if the raise is not over-subscribed). Allocations marked **Set by hand** are kept, and the rest of the raise is shared among the other approved EOIs in proportion. Other unapproved EOIs end with zero. No one is notified; refresh after a few minutes. See [Worked Allocation Example](#worked-allocation-example).

**What happens when I save a row on the Allocations page?**
The allocated amount, comment and **Verified** are saved and the share is recomputed. An amount you changed is marked **Set by hand**. If you ticked **Approve**, the EOI is approved exactly as with the **Approve** button: the approved total changes, the investor is emailed, and an RM's client becomes an investor. Saving an EOI that was already approved emails nobody.

**What happens when I send the "open" or "allocated" notification?**
Every user with an approved access to each investor on the opportunity (users tagged for investment opportunities) gets an email and an in-app notification linking to the opportunity. Sending is immediate, cannot be recalled, and nothing checks whether you already sent it.

**What happens when I click Lock interests?**
No one can add a new EOI while it is on (the menu item becomes **Unlock interests**), and investors cannot change the amount of theirs or withdraw it. Your own staff can still edit an unapproved EOI's amount, approve and allocate.

**What happens when I choose Open data room on an EOI?**
The investor behind that EOI sees the **Data Room** section on the opportunity straight away; **Close data room** removes it. No one is notified. You can do either before or after approval.

**Can an investor turn on data room access for themselves?**
No. Opening the data room is your firm's decision, so only your users with update rights on the opportunity can do it. Investors cannot approve or verify their own EOI, or set its allocation, either.

**When does an investor see their allocation?**
Firms with the SPV feature: once you click **Lock allocations**. Until then the investor reads **Being worked out**. Other firms: as soon as **Allocate** has run or an amount is set by hand on an approved EOI. Investors never see that an amount was set by hand, your comment or the verified mark.

### Troubleshooting and edge cases

**An investor can't see the opportunity. Why?**
Check that the Stakeholder is listed under **Manage → Access Rights**, that the user has an approved investor access for that Stakeholder, and that the *Investment Opportunities* feature is on for their login. Use **Notify investors → Who gets notified** to see which users qualify.

**Why is the Approve option greyed out on an RM-submitted EOI?**
An RM EOI cannot be approved until a KYC record is linked. Click the investor's name, use **Link KYC** to choose or create one, then approve.

**Why don't I see Approve or Unapprove at all?**
Those items appear only for users who hold the *Approver* role in addition to update rights on the opportunity. Ask your company admin to add the role to your user.

**Can I set the allocation of an approved EOI?**
Yes. Open **Allocation** → **View allocations**, click **Change** on its row, enter the amount and **Save**. The EOI stays approved and nobody is emailed again. **Change** is not shown while allocations are locked or the opportunity has an SPV.

**Will re-running Allocate overwrite my manual overrides?**
No. An allocation amount you change under **View allocations** is marked **Set by hand**, and **Allocate** keeps it and works out the others around it, never passing the raise. It also stays reserved while its EOI is unapproved. To let the system calculate it again, click **Use calculated** on its row, then run **Allocate**.

**Why does it say my allocation must be at most a certain amount?**
Allocations set by hand cannot add up to more than the raise. The message gives what the others leave. Enter less, or click **Use calculated** on another hand-set row first.

**How do I stop further allocation changes?**
While allocations are locked, they cannot be run, set by hand or cleared; **Allocation** → **Unlock allocations** releases them. **Lock allocations** is offered only to firms with the SPV feature. Otherwise, restrict update rights on the opportunity (under its **Manage → Access Rights**).

**What if I unapprove an EOI after allocating?**
Its amount drops out of the approved total but its allocation amount stays until you re-run **Allocate**, which recalculates everyone except allocations marked **Set by hand**.

**Can an investor edit their EOI after submitting?**
Yes, while it is still unapproved, with **Change** under **Your interest**. Once approved, it cannot be edited or deleted by anyone until it is unapproved.

**Why was an EOI rejected with an amount error?**
The amount must be at least the opportunity's **Min ticket** and no more than its **Raise**. Enter an amount inside that range, or edit the opportunity if the limits are wrong.

**What's the Verified flag for?**
It is a manual marker for your firm's own process (KYC, documents, transfer complete). It has no effect on allocation maths, investors never see it, and it notifies no one.

**Can I share the opportunity with someone without a portal account?**
Yes. Switch on **Allow a share link** on the opportunity, open the preview and click **Copy link**. The link opens the page without login, expires after 7 days, and the viewer must log in to submit an EOI. See [The shareable link](#the-shareable-link).

**Why doesn't the Express interest button appear?**
It shows only while **Take interest online** is on, the last date has not passed, and interests are not locked. An investor who already sent an EOI sees **Your interest** instead; to send another, that EOI needs a KYC and they need a second KYC. Visitors on the share link must log in before they can submit.

**How is allocation calculated when oversubscribed?**
Each approved investor gets their EOI amount × (target ÷ total approved EOIs). Under-subscribed raises get their full amount. See the [Worked Allocation Example](#worked-allocation-example).

**Who receives the opportunity notifications?**
Only users of investors that have access to the opportunity and approved investor access; choose **Notify investors → Who gets notified** to see the exact list before sending.

## Related Guides

- [Onboarding into an Opportunity](investment_opportunity_onboarding_user_guide): the steps from access to a verified KYC, for your team and for advisors.
- [Onboarding Investors](onboarding_user_guide): onboarding into a fund, opportunity, deal or secondary sale, side by side.
- [Investors (Stakeholders)](investors_user_guide) — the Stakeholder records you grant access and allocate to.
- [Investor Access Tutorial](investor_access_tutorial) — approving the investor logins that receive opportunity emails.
- [Investor KYC](investor_kyc_user_guide) — the KYC records attached to EOIs, required for RM submissions.
- [Data Rooms](data_rooms_gp_user_guide) — how data-room folders and their access work.
- [Document Management](document_management_user_guide) — uploading and organising the opportunity's documents.
- [Deals Management](deals_management_user_guide) — tracking a fundraise pipeline before opening it to EOIs.
- [Custom Fields](custom_fields_user_guide) — adding your own fields to opportunities and EOIs.
- [Custom Notifications](custom_notifications_user_guide) — the company-wide email templates behind the opportunity **Notify investors** menu.
