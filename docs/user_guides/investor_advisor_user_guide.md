# Investor Advisor User Guide

An **Investor Advisor** is a trusted outside professional — from an advisory firm, family office, or wealth manager — who is given controlled access to part of your data so they can view or manage funds, deals, and KYC on behalf of their clients, without becoming a full member of your organisation.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Commitments** tab → open the investor's commitment → **Actions → Add Investor Advisor**. Bulk-load from the fund page with **Import → Import Investor Advisors**; advisor records in your own entity are under Company menu → [**Advisors**](/investor_advisors). Adding from a commitment needs the company admin role; the Advisors page also needs the *Investor Advisors* feature on your user.

This guide explains what an advisor is, how to set one up, and exactly what they can and cannot do. It's written for the team granting the access.

---

## Table of Contents

1. [What an Investor Advisor Is](#what-an-investor-advisor-is)
2. [How Advisor Access Works](#how-advisor-access-works)
3. [Setting Up an Advisor](#setting-up-an-advisor)
4. [What an Advisor Can Do](#what-an-advisor-can-do)
5. [Notifications for Advisors](#notifications-for-advisors)
6. [KYCs and KYC Emails for Advisors](#kycs-and-kyc-emails-for-advisors)
7. [Letting an Advisor Onboard LPs into Your Fund](#letting-an-advisor-onboard-lps-into-your-fund)
8. [What an Advisor Cannot Do](#what-an-advisor-cannot-do)
9. [Frequently Asked Questions](#frequently-asked-questions)
10. [Related Guides](#related-guides)

---

## What an Investor Advisor Is

When an investor uses an outside advisor to manage their relationship with your fund, you can grant that advisor permissioned access rather than sharing logins or sending data by email. The advisor keeps their own identity (tied to their advisory firm) but can **switch into the investor's (client's) view** to see only the funds you've shared with them for that investor.

Think of it as handing a guest a key card that opens just a few named rooms — and only while they're switched into their client's persona.

There are two kinds of advisor record, and one person can hold both:

| Kind | Set up from | Belongs to | When switched in, the advisor… |
|---|---|---|---|
| **Advisor for an investor** | the investor's commitment → **Actions → Add Investor Advisor**, or the fund's advisor import | the investor's (client's) entity | acts as that investor, for the funds shared with them |
| **Advisor for your organisation** | Company menu → **Advisors** → **New Fund Advisor** | your own entity | works as a member of your team, with the record's **Allowed Roles** and permissions |

**Giving each kind access to funds is different.** An *advisor for your organisation* needs only your company's say-so: grant them a fund on its **Access** tab (**Grant Access → Fund Advisor**), or many funds at once from the advisor's page → **Fund Access**. An *advisor for an investor* needs two things: the advisor record on the investor's entity (the investor lets them act for it) **and** access to each fund recorded for that investor, plus a Stakeholder User link to the investor. The commitment's **Add Investor Advisor** sets up all three, one fund at a time; **Fund Access** does not apply to them.

An advisor's own firm can also be one of your investors — a family office that invests, for example. For that investment they are simply one of the investor's users, like their colleagues; see [When the advisor's own firm is also your investor](#when-the-advisors-own-firm-is-also-your-investor).

---

## How Advisor Access Works

The advisor has two "hats" and switches between them:

```mermaid
flowchart LR
    A[Advisor's own firm<br/>their home view] -->|Choose Persona| B[Client investor's entity<br/>restricted view]
    B -->|Choose Self| A
    B --> C[Sees only the funds<br/>explicitly granted to them]
```

- In their **home view**, they operate as a member of their own advisory firm.
- When they pick a client from the persona dropdown in the top bar, their account temporarily moves into that **investor's entity** (the advisor record added from a commitment belongs to the investor's entity) and takes on that record's **Allowed Roles** (`investor` when added from a commitment). They can see only the funds you've explicitly granted.
- When they choose **Self**, their normal identity and permissions return. An advisor whose own firm is an entity of type **Investor Advisor** is switched into their first client automatically whenever a page loads, so they normally see a client view rather than **Self**.

Access is always **explicit**: an advisor sees a fund or investor only if you've specifically shared that item with them. Nothing is visible by default.

### When the advisor's own firm is also your investor

If the advisor's firm is itself one of your stakeholders, the advisor can be one of that stakeholder's users, just like their colleagues — add them from the stakeholder's **Users** tab. In their own firm's view (**Self**) they then see that investment's funds, commitments, calls and documents, exactly as any other user of that stakeholder does. They never see a client's records in that view; those open only once they switch to the client.

### When an advisor opens a page they can't see in their current persona

A link in an email, or a page bookmarked in another persona, can belong to a different persona from the one the advisor is in. Instead of a plain "Access Denied", CapHive tells them which persona would show it:

| Where the advisor is | What they open | Message |
|---|---|---|
| Switched into a client | their own firm's record | "Access Denied: you are currently switched into *client*. Switch your persona to Self to view this." |
| Their own firm, or another client | a record of a client (or organisation) they advise | "Access Denied: You can view this as an advisor for *client*. Switch your persona to *client* to view it." with a **Switch to *client*** button that switches and reopens the page |
| Anywhere | a record no persona of theirs can see | "Access Denied" |

---

## Setting Up an Advisor

### Before you start

- You need to be a **Company Admin** of the fund's entity. The Company menu → **Advisors** page also needs the *Investor Advisors* feature on your user.
- You'll need the advisor's email address.
- The advisor's own firm must be an entity of type **Investor Advisor**. When the email is new to CapHive the steps below create that firm for you. If the person already has a login, they must already sit in such a firm — otherwise the save is refused, because an advisor set up outside one can never switch into your client.

### Steps

```mermaid
flowchart TD
    A[Open the investor's capital commitment] --> B[Actions → Add Investor Advisor]
    B --> C[Enter advisor email, name, firm]
    C --> D[System creates the advisor & grants fund access]
    D --> E[Investor's company admins are notified<br/>no email to the advisor]
```

1. Open the fund (Sidebar → **Funds → Funds**), click the **Commitments** tab and open the investor's commitment.
2. Click **Actions → Add Investor Advisor**.
3. Provide the **Advisor email**, **Advisor entity** (their advisory firm), **Advisor First name** and **Advisor Last name**, and click **Save**.
4. On save, the system creates the advisor's account and firm entity (if they're new), creates the advisor record under the investor's entity, and grants access to that specific fund for that investor.
5. The active company admins of the investor's entity get an in-app notification and email. The advisor is not sent an invitation; they sign in from the login page with **Log in with an email link instead** or **Reset Password**.

You can repeat this on other funds' commitments to widen what a given advisor can see. To load many advisors at once, use **Import → Import Investor Advisors** on the fund page. The Company menu → **Advisors** page (**New Fund Advisor**) only links a user who already holds the Investor Advisor role to your own entity; it cannot create a new advisor login.

---

## What an Advisor Can Do

Once switched into the client investor's persona, an advisor can — for the funds you've granted:

- **View permissioned funds** — dashboards, reports, and documents.
- **Manage KYC** — view, and where permitted, update KYC details for their clients.
- **Track investments** — follow commitments, capital calls, and distributions for their clients.
- **Follow opportunities, secondary sales and deals** — those you added them to for that client.
- **See all clients together** — on **My Clients**, without switching first.
- **Receive notifications** — get alerts about fund activity relevant to their clients, and your KYC emails as described in [KYCs and KYC Emails for Advisors](#kycs-and-kyc-emails-for-advisors).

---

## Notifications for Advisors

An advisor's notifications do not depend on which persona they are in when you press **Send**. They follow the access you have given them:

| The notice is about | Advisor in their own firm | Advisor switched into a client | Advisor switched into your organisation |
|---|---|---|---|
| Their own firm's investment (they are one of its users) | ✅ | ✅ | ✅ |
| A client's fund that was shared with them | ✅ | ✅ | ✅ |
| A client's fund that was **not** shared with them | ❌ | ❌ | ❌ |

- **Topics:** their **Notification Topics** on the stakeholder user row still apply. A row tagged only *KYC* does not get capital call notices.
- **Email:** sent unless that row has **Email enabled** turned off. An opt-out on their own firm's row is respected, even when they also advise your organisation.
- **KYC email links:** opening a client's KYC from its email link switches the advisor into that client by itself, with the message "You are now working as the advisor for <client>." The link to a KYC of their own firm switches them to **Self**.
- **Other links:** a link in any other notice opens the page in whatever persona they are in. If that persona can't see it, they get the message with a **Switch to …** button described in [How Advisor Access Works](#how-advisor-access-works).

**Advisors for your organisation are part of your team for internal emails.** An advisor whose record under Company menu → **Advisors** has the *employee*, *approver* or *company admin* role is offered with your employees as a task assignee and a workflow actor or owner, and gets your internal emails wherever they are working:

| Internal email | Who gets it |
|---|---|
| Task assigned or updated | The assignee |
| Workflow step active, reminder, review needed, sign-off reset | The step's actors and owner |
| Approval requested, approval withdrawn (maker–checker) | Advisors whose record has *approver* and who can edit the fund, unless they prepared the record |
| Maker–checker turned off | Advisors with *approver* or *company admin* |
| Weekly task digest | Advisors tagged "Tasks" — one digest per company, listing that company's tasks |

- Their roles in your organisation are the ones on **their record with you**. Being *approver* at another client does not make them one here.
- They get the same internal emails as your employees; opening the record still needs the switch into your organisation.
- An advisor with only the *investor* role, a deleted advisor record, or a deactivated user gets none of these.

---

## KYCs and KYC Emails for Advisors

An advisor sees your KYCs, and gets your **KYC Submitted** and **KYC Updated** emails, under the same rule as your employees (**KYC Change Requested** goes only to those who can re-open the KYC) — but judged by their **advisor grant** on your organisation (Company menu → **Advisors** → the advisor → **Edit**), not by their own login. It does not matter which company they are switched into at the time: an advisor working in another client's account, or back in their own firm, still gets your KYC emails.

An advisor sees a KYC, and gets its emails, when the grant has **Enable Kycs** on, its **Allowed Roles** include *employee* or *company_admin*, and at least one of these is true: the roles include *company_admin*; the grant has **Investor Kyc Read** or **Investor Kyc Update**; the advisor has access to a fund the KYC is committed to (the fund's **Access** tab → **Grant Access** → **Select Fund Advisor**). A KYC with no commitment yet has no fund to check, so fund access alone never reveals it — the grant needs *company_admin*, **Investor Kyc Read** or **Investor Kyc Update**.

| Advisor grant set up with | KYC on a fund they can access | KYC on another fund | KYC with no commitment yet |
|---|---|---|---|
| **Allowed Roles** includes *company_admin*, **Enable Kycs** on | ✅ | ✅ | ✅ |
| **Investor Kyc Read** or **Investor Kyc Update** on | ✅ | ✅ | ✅ |
| Fund access only | ✅ | ❌ | ❌ |
| **Enable Kycs** off on the grant | ❌ | ❌ | ❌ |
| **Allowed Roles** without *employee* or *company_admin* | Only what the client relationship allows, as an investor would | | |

✅ means the advisor sees the KYC on the list and its page, and gets its emails. The full rule, with the matching matrix for employees, is in [Who Can See a KYC and Get Its Emails](investor_kyc_user_guide#who-can-see-a-kyc-and-get-its-emails).

```mermaid
flowchart LR
    G["Advisor grant on your organisation<br/>Enable Kycs · Allowed Roles · Investor Kyc toggles · fund Access"] --> R{"Same rule as<br/>your employees"}
    S["Company the advisor is<br/>switched into right now"] -. ignored .-> R
    R -- passes --> Y["Sees the KYC<br/>Gets the KYC emails"]
    R -- fails --> N["No access, no KYC emails"]
```

---

## Letting an Advisor Onboard LPs into Your Fund

An advisor from another firm, such as a distributor, can onboard their own clients into one of your funds and see nothing else of it.

| Step | Who | What to do |
|---|---|---|
| 1 | Your team (anyone who can edit the fund) | Open the fund → **Actions → Stakeholders → Onboarding Partners** |
| 2 | Your team | Enter the **Advisor's email** and click **Give Onboard**. They must already have an advisor login in their own firm |
| 3 | The advisor | Open **Onboard LPs** in their sidebar. Your fund is listed there |
| 4 | The advisor | Click **Onboard one LP** for the wizard, or **Upload a sheet** for many. The sheet goes into that fund only |

- The advisor becomes the investor advisor of each LP they onboard, and sees only the LPs they advise.
- They can't add to a stakeholder you already have, and every row of their sheet needs an **Import Ref**.
- **Remove Onboard** on the same page stops them at once. The LPs they already onboarded stay as they are.
- Giving and removing are both recorded in [Security Events](security_events_user_guide).

### A prospect for an investment opportunity, deal or secondary sale

The same works for an opportunity, a deal or a secondary sale: open it → **Access Rights** tab → **Onboarding Partners** → **Give Onboard**. In **Onboard LPs** the advisor clicks **Onboard one prospect** and enters the prospect and what they are interested in.

| On a | The advisor enters | What you get | You then |
|---|---|---|---|
| Opportunity | An amount | An unapproved interest | Approve or decline it on the **Interests** tab |
| Deal | An amount | A deal investor, status **Pending** | Change its status |
| Secondary sale | Shares and price, always as a buyer | An interest waiting to be short-listed | Short-list or reject it |

- **Ask for KYC**, a switch on the opportunity's, deal's or sale's New and Edit forms, decides whether the prospect also gets a blank KYC. It is off to start with. The advisor can neither skip the KYC when it is on nor add one when it is off. A fund always creates a KYC.
- Give Onboard on each record separately. Onboard on one never counts for another, and **Add Investor Advisor** or **Grant Access** never gives it.
- The prospect's email must be the investor's own. An email that belongs to another kind of company, such as a fund company, is refused.
- Your staff are told by email and in-app each time an advisor sends a prospect. Tag the employees who should hear of it (their user page → **Tags**). If no active employee has the tag, every active employee is told.

| On a | Tag |
|---|---|
| Opportunity | **IO** |
| Deal | **Deal** |
| Secondary sale | **Secondary** |

For an opportunity:

| What is created when the advisor submits | What happens next |
|---|---|
| The stakeholder, their expression of interest and, if **Ask for KYC** is on, a blank KYC | You approve or decline the interest on the opportunity's **Interests** tab |
| The advisor's access to that stakeholder and opportunity | They follow it by switching to the prospect, or in **My Clients** |

- Either everything is created or nothing. An amount outside the opportunity's limits creates nothing.
- The prospect must be new to you. For a stakeholder you already have, add the advisor yourself: see [the question below](#creating-updating-and-managing-advisors).
- If the opportunity becomes an SPV, the advisor also gets access to the SPV's fund for that client.

---

## What an Advisor Cannot Do

To protect your data and keep clients separate, an advisor **cannot**:

- **See anything not shared with them** — funds, investors, or deals you haven't explicitly granted are invisible.
- **Change your settings** — they can't manage your organisation's configuration, adjust employee permissions, or add other advisors.
- **Act as an administrator** — they operate under the advisor record's **Allowed Roles** (`investor` when added from a commitment), not as a Company Admin unless a company admin explicitly grants that role.
- **Open another client's records** — while switched into one client's persona, they can't open records of any other client they advise. Two lists cover all their clients, **My Clients** and **Advisor KYC Status**, and both show only what switching to each client would show.

---

## Frequently Asked Questions

### Navigation and getting there

**What is the difference between a Fund Advisor and an Investor Advisor on screen?**
Both are people from another firm, and both are added as advisor records. A **Fund Advisor** works inside your company: their record has the *employee*, *approver* or *company admin* role, and the Advisors list, the fund **Access** tab (**Grant Access → Fund Advisor**) and task and workflow pickers show them as Fund Advisors. An **Investor Advisor** acts for one of your investors with the *investor* role, and appears on that investor's **Users** tab as Investor Advisor. A record with both kinds of role shows **Fund Advisor + Investor**, and its Health Check warns about it.

**Where do I add an advisor for one of my investors?**
Sidebar → [**Funds → Funds**](/funds), open the fund, click the **Commitments** tab and open the investor's commitment. Then **Actions → Add Investor Advisor**, which opens the **Investor Advisor** form for that investor and fund. See [Setting Up an Advisor](#setting-up-an-advisor).

**Where do I see the advisors set up in my entity?**
Company menu (the **house icon** at the top right, tooltip "Company menu") → [**Advisors / External Company Advisors**](/investor_advisors) lists advisor records that belong to your own entity, each with **Show**, **Edit** and **Delete**. Advisors added from a commitment belong to the investor's entity, so a fund manager finds them on the stakeholder's **Users** tab instead. Needs the *Investor Advisors* feature on your user.

**Where do I bulk-load advisors for a fund?**
Open the fund and use **Import → Import Investor Advisors**, which opens the import form (import type **InvestorAdvisor**) with a sample sheet. The **Import** button shows only if you can edit the fund.

**Where does an advisor onboard their own clients (LPs) into our fund?**
In their own sidebar, under **Onboard LPs**. It lists each fund that has given them the Onboard permission, with **Onboard one LP** and **Upload a sheet**. If the menu is missing, no fund has given it to them yet.

**Where can I see which funds an advisor can access for an investor?**
Open the stakeholder → **Users** tab; advisors are marked **Investor Advisor** in the type column. A company admin can click the advisor's name to open their contact page, whose **Fund Access** tab lists the funds granted to them as an investor advisor.

**Where does an advisor see everything their clients have going on?**
On **My Clients**: the **My Clients** list on their dashboard, or **Open My Clients** under it for the full page with an Excel download. It has five sections: interests, open opportunities, bids and offers, deals, and payments. Only advisors see it, and only while switched into a client.

**Why is a client or record missing from My Clients?**
It shows only what the advisor would see by switching to each client in turn. A record is left out if you have not added the advisor to it for that client, if their contact is no longer approved, or if that feature is off for the client. In a secondary sale, an advisor added as **Buyer** sees bids only, and one added as **Seller** sees offers only.

**Which payments does My Clients show?**
Every capital call and distribution still open, and the last 12 months of those already paid. Older ones are on the client's own pages after switching.

**How does an advisor work on a record in My Clients?**
**Open** at the end of the row opens it. For another client the button is **Switch & Open**: it switches to that client first.

**Where do I see how far each advisor has got with their KYCs?**
Open the fund → **Reports → Advisor KYC Status** (for an evergreen fund, **Actions → Advisor KYC Status**). It has one row per advisor and folio: advisor entity and name, stakeholder, investing entity, folio, commitment amount, **KYC Status** and **KYC Agent Check Status**. Scroll the table sideways for the rest, such as the KYC's sent, submitted and expiry dates. Filter by advisor entity, KYC status or agent check; **Download** gives the same rows in Excel.

**What does Document Extraction mean in Advisor KYC Status?**
It is the worst result the KYC document extractor found on that KYC: **Invalid Doc**, **Mismatch** (two documents disagree), **Partial Match**, **Stale Doc** (older than allowed), **No Issues**, or **Not Run**. **Extraction To Review** lists the fields to check. Fund staff can click the badge to open the KYC's **Extraction Report** tab. Running the extraction again replaces the earlier result, so each KYC has one. Advisors see the result and the field names, but not the values read from the documents or that tab.

**Why is there no Document Extraction column in Advisor KYC Status?**
The extractor has not run on any KYC in the report. The column, its filter and its card appear once it has run on at least one.

**Where does an advisor see the status of their clients' KYCs?**
On their dashboard, in the **Advisor KYC Status** list at the top, above **Funds**. They can filter it by fund, stakeholder, KYC status, agent check or document extraction. Only advisors see the list, and only while switched into a client.

**What can an advisor do from the Advisor KYC Status list?**
The **Action** button at the end of a row is **Complete KYC** when the KYC is not yet sent to the fund, or **Updates Required** when it is sent and its agent check failed or expired. A dash means there is nothing to do. For another client the button switches to that client first.

**Which KYCs does the Advisor KYC Status list on the advisor's dashboard show?**
Those of the fund company and the client picked in the top bar. Choose **Every stakeholder** and click **Filter** to see all their clients in that company. Picking another company or client changes the list. If no fund company is picked, it shows every company and client.

**Why does an advisor not see the Advisor KYC Status list on their dashboard?**
They may not be switched into a client. Otherwise, your company has its own **LP Landing Page** layout, which shows only the widgets you added: add **Advisor KYC Status** on the [**Dashboard Widgets**](/dashboard_widgets) page. Without a layout of your own, the list is there already.

**Why is a client missing from the advisor's Advisor KYC Status?**
It shows only what the advisor would see by switching to each client in turn. A client is left out if the fund has not approved the advisor for it, or if the advisor has no access to that fund for that client.

**Why can't the advisor open a KYC listed in Advisor KYC Status?**
The KYC belongs to a client other than the one they are switched into. The "Access Denied" message has a button that switches them to that client and opens the KYC.

**How does an advisor switch into a client's view?**
After logging in, the advisor picks the client from the persona dropdown in the top bar (tooltip "Choose Persona"); choosing **Self** switches back to their own firm. The dropdown only lists active entities that have set them up as an advisor.

**Where does an advisor see everything their clients have going on?**
On **My Clients**: the **My Clients** list on their dashboard, or **Open My Clients** under it for the full page with an Excel download. It has five sections: interests, open opportunities, bids and offers, deals, and payments. Only advisors see it, and only while switched into a client.

**Why is a client or record missing from My Clients?**
It shows only what the advisor would see by switching to each client in turn. A record is left out if you have not added the advisor to it for that client, if their contact is no longer approved, or if that feature is off for the client. In a secondary sale, an advisor added as **Buyer** sees bids only, and one added as **Seller** sees offers only.

**Which payments does My Clients show?**
Every capital call and distribution still open, and the last 12 months of those already paid. Older ones are on the client's own pages after switching.

**How does an advisor work on a record in My Clients?**
**Open** at the end of the row opens it. For another client the button is **Switch & Open**: it switches to that client first.

**Where do I give an advisor of my organisation access to several funds at once?**
Company menu → [**Advisors**](/investor_advisors) → **Show** on the advisor → **Fund Access**. Tick the funds, pick the permissions and click **Grant access**. It works like the employee screen: it only adds access, and funds the advisor already has are left as they are. You need the company admin role and funds enabled.

**Why don't I see Fund Access on an advisor?**
It shows only for advisors of your own organisation whose **Allowed Roles** include *employee* or *company_admin*, and only to company admins with funds enabled. Advisors added for an investor from a commitment don't get it, because their access also has to be recorded for that investor; use **Add Investor Advisor** on each commitment instead.

### Creating, updating and managing advisors

**How do I add an advisor for an investor's fund commitment?**
On the commitment page, **Actions → Add Investor Advisor**, enter **Advisor email**, **Advisor entity** (their firm), **Advisor First name** and **Advisor Last name**, and click **Save**. You must be a company admin of the fund's entity.

**How do I add an advisor for an investor on an opportunity, secondary sale or deal?**
Open it → **Access Rights** tab → **Add Investor Advisor**. Choose the **Stakeholder**, enter the **Advisor Email** and, for a new advisor, their firm and name. For a secondary sale also choose whether they act as **Buyer** or **Seller**. You must be a company admin. The advisor sees it only while switched into that stakeholder.

**Can an advisor act as both buyer and seller for the same investor in one sale?**
No, one side per sale and investor. To change the side, delete the advisor's access on the sale's **Access Rights** tab and add them again.

**What happens to an advisor's access when I delete their contact on a stakeholder?**
They lose the funds, opportunities, sales and deals you gave them for that stakeholder. What other companies gave them stays.

**How do I give an existing advisor access to another fund for the same investor?**
Repeat **Actions → Add Investor Advisor** from that fund's commitment with the same email. CapHive reuses the advisor's account and advisor record and adds access to the new fund.

**How do I add an advisor to my own entity from the Advisors page?**
Company menu → [**Advisors**](/investor_advisors) → **New Fund Advisor**, enter the **Email** of a user who already has the Investor Advisor role, choose their **Permissions**, **Extended Permissions** and **Allowed Roles**, and **Save**. This form cannot create a new advisor login; use the commitment flow or the import for new people.

**How do I let an outside advisor or distributor onboard LPs into my fund?**
Open the fund → **Actions → Stakeholders → Onboarding Partners**, enter the **Advisor's email** and click **Give Onboard**. You need permission to edit the fund. It covers that fund only, so repeat it for each fund. See [Letting an Advisor Onboard LPs into Your Fund](#letting-an-advisor-onboard-lps-into-your-fund).

**How do I stop an outside advisor from onboarding LPs?**
On the fund's **Actions → Stakeholders → Onboarding Partners** page, click **Remove Onboard** on their row. It takes effect at once. LPs they already onboarded, with their KYCs and commitments, stay, and the advisor keeps advising them until you remove that access separately.

**How do I change what an advisor can do?**
For advisor records in your own entity: Company menu → **Advisors** → **Show** on the advisor → **Edit**. Adjust **Permissions**, **Extended Permissions** (for example *Investor Kyc Read*) and **Allowed Roles** (the roles they take on when switched in), then **Save**. The **Email** can't be changed on an existing record. Only company admins can grant the `company_admin` role to an advisor.

**How do I remove an advisor?**
As the fund manager, open the stakeholder → **Users** tab and use **Actions → Delete** on the row marked **Advisor**. If the advisor record belongs to your own entity (for example you are the investor firm), you can also delete it from Company menu → **Advisors** → **Show** → **Delete**.

**What columns does the advisor import need?**
**Email**, **Add To** (`Fund` or `Secondary Sale`), **Name** (the fund or sale name), **Stakeholder** and **Allowed Roles**. For advisors who have no CapHive login yet, also fill **First Name**, **Last Name** and **Advisor Entity**. A blank **Allowed Roles** gives `employee,investor`, wider than the `investor` role the commitment flow gives, so fill in `investor` unless you mean more. **Notification Topics** is optional; see the next question.

**How do I choose which emails an imported advisor gets?**
Fill **Notification Topics** with the topics separated by commas, for example `Commitment` so the advisor gets only the commitment agreement and commitment notices. It is saved on the advisor's user row on the stakeholder (the same **Notification Topics** you see on the **Users** tab), so it needs **Add To** and **Name**: that is when the import gives the advisor access to the stakeholder. A row with topics but no **Add To** fails with *Notification Topics need 'Add To' and 'Name'*, and an unknown topic fails the row too; the other rows still import. A blank cell leaves an existing advisor's topics unchanged.

**Which permission do I need?**
Adding an advisor from a commitment needs the company admin role of the fund's entity. The Company menu → **Advisors** page (list, add, edit, delete) also needs the *Investor Advisors* feature on your user. Users who are themselves switched in as an advisor cannot open the Advisors page.

### Why use investor advisors

**Why use an investor advisor instead of sharing the investor's login?**
Each advisor has their own login and audit trail, sees only the funds you grant, and can be removed without touching the investor's own users. Shared logins cannot be traced to a person and are impossible to revoke cleanly.

**How do I add an advisor for an investor on an opportunity, secondary sale or deal?**
Open it → **Access Rights** tab → **Add Investor Advisor**. Choose the **Stakeholder**, enter the **Advisor Email** and, for a new advisor, their firm and name. For a secondary sale also choose whether they act as **Buyer** or **Seller**. You must be a company admin. The advisor sees it only while switched into that stakeholder.

**Can an advisor act as both buyer and seller for the same investor in one sale?**
No, one side per sale and investor. To change the side, delete the advisor's access on the sale's **Access Rights** tab and add them again.

**What happens to an advisor's access when I delete their contact on a stakeholder?**
They lose the funds, opportunities, sales and deals you gave them for that stakeholder. What other companies gave them stays.

**What does an advisor let an investor do?**
A wealth manager, family office or consultant can follow the investor's commitments, calls, distributions, documents and KYC in the portal, and receive the same notifications for the funds they are granted, while working across several clients from one login.

**Why give an advisor Onboard instead of making them an advisor of our company?**
Onboard lets them bring in their own clients and see only those clients. An advisor of your company works like one of your team and can see whatever you give them access to, including other investors. Use Onboard for distributors and wealth managers who should not see your other LPs.

**Who typically uses this?**
Fund operations or IR teams add advisors when an LP asks for their wealth manager or family office to be given access. The advisor then uses the persona dropdown to move between their clients.

**What happens if I don't set up an advisor and just add the person as a Stakeholder User?**
The **New Users** form on a stakeholder refuses anyone who holds the Investor Advisor role, unless that stakeholder is the advisor's own firm, and a regular investor login can belong to only one investor firm. People acting for several investors must be set up as advisors from the commitment, which also shares the fund with them.

### What happens when I …

**What happens when I grant an advisor funds from Fund Access?**
One access entry per ticked fund is created in your company, naming the advisor, with **Read** plus the permissions you ticked. When the advisor next switches into your company they see those funds, like an employee would. An email per fund goes out only if the email toggle is on.

**Can an advisor for an investor be given funds from Fund Access?**
No. Their access has to be recorded for the investor they act for, not for your company, and they also need to be a Stakeholder User of that investor. **Actions → Add Investor Advisor** on the investor's commitment in each fund does all of that.

**Does an advisor get our KYC emails while switched into another company?**
Yes. The **KYC Submitted**, **KYC Updated** and **KYC Change Requested** emails follow the advisor's grant on your organisation, not the company they are in. If the grant can see the KYC, the email reaches them whether they are in your organisation, another client's or their own firm. See [KYCs and KYC Emails for Advisors](#kycs-and-kyc-emails-for-advisors).

**What happens when I turn on Investor Kyc Read on an advisor's grant?**
The advisor sees every KYC in your organisation and gets the KYC emails for all of them, whatever the fund and wherever they are switched in. **Investor Kyc Update** does the same and also lets them edit those KYCs while switched into your organisation. Turn the toggle off to limit them to the funds on their **Access** tabs again.

**What happens when I save a new advisor from a commitment?**
If the email is new, CapHive creates a user with the Investor Advisor role in their firm's Investor Advisor entity. If an advisor firm with that name is already on CapHive, it is used, even if another company added it; otherwise a new one is created. It then creates the advisor record under the investor's entity (with investor-level role and *Investor Read* / *Investor Kyc Read*), a fund access right for that user, and an approved Stakeholder User on the investor with email enabled.

**Who is notified when an advisor is added?**
When a new advisor record is created, the active company admins currently working in the investor's entity get an in-app notification and email. Adding the same advisor to another fund for that investor reuses the record and sends nothing. The advisor is not sent an invitation; they sign in from the login page with **Log in with an email link instead** or **Reset Password**.

**What does the advisor see after being added?**
Once switched into the investor, they see that investor's commitments, calls, distributions, documents and KYC for the funds granted to them, and they receive the investor's notifications for those funds (filtered by their Notification Topics). They see nothing for funds they have not been granted.

**What happens when an advisor switches persona?**
Their account temporarily moves to the chosen client's entity and their roles are replaced by that advisor record's **Allowed Roles**. Choosing **Self** restores their own firm and the roles set on their advisor account. They return to the page they were on, which the new persona may not be able to show.

**What happens when an advisor with several clients clicks a KYC email link?**
CapHive switches them into the client the KYC belongs to and opens it, with the message "You are now working as the advisor for <client>." They don't have to pick the client first. If the KYC is their own firm's, they are switched to **Self**. If they no longer advise that client, nothing is switched and the page is refused.

**What happens when an outside advisor onboards an LP into our fund?**
The stakeholder, KYC and commitment are created in your company, as if your team had used the wizard, and the advisor is added as that LP's investor advisor. You see the LP on your lists as usual. The advisor sees that LP, not your other investors. Your team gets no email about it.

**Who in our team is told when an advisor brings a prospect to an opportunity, deal or secondary sale?**
Your active employees tagged **IO** (opportunities), **Deal** (deals) or **Secondary** (secondary sales) get one email and an in-app notification for each prospect. If nobody has that tag, every active employee gets it. On a secondary sale, people chosen under **Notify Employees** already get the sale's own interest email, so they are not sent a second one. Nothing is sent when your own team adds the investor, or when an advisor onboards an LP into a fund.

**What happens when an advisor record is deleted from the Advisors page?**
If the advisor is switched into that client at the time, they are moved back to their own firm first. Every access right they hold in that entity is then removed and their Stakeholder User rows on its investors are deleted, so they lose the client from their persona list and its notifications. Their login and own firm are untouched, and no one is notified.

**What happens when I delete the advisor's row on the stakeholder's Users tab?**
The row is soft-deleted and the advisor's fund access is revoked for any fund where no other approved advisor access still links them to an investor in that fund. The advisor record itself stays, so they can still be re-added to a fund later.

**Does an advisor still get notices for their own firm's investment while switched into a client?**
Yes. If their firm is one of your stakeholders and they are one of its users, they get its capital calls, reminders, payments, distributions and documents wherever they are switched, unless that user row has the topic excluded or email turned off. See [Notifications for Advisors](#notifications-for-advisors).

**Does an advisor get a client's notices while working in their own firm?**
Yes, for funds you have shared with them for that client. Notices follow what has been shared, not the persona they are in. Funds the client holds but you have not shared with the advisor send them nothing.

**Can I add an advisor as a Stakeholder User of their own firm's stakeholder?**
Yes. On the stakeholder that is the advisor's own firm, **Users** → **New** accepts them like any colleague, and the row is labelled **Advisor**. For any other stakeholder the form refuses them; use **Actions → Add Investor Advisor** on the commitment instead, which also shares the fund.

**What happens when an advisor clicks Switch to … on the Access Denied message?**
CapHive switches them into that persona and reopens the page they were trying to see, with the message "You have now been switched to the advisor role for …". The button appears only when that persona can actually show the page.

### Troubleshooting and edge cases

**Why can't an advisor open a link from our email?**
A link to a client's KYC switches the advisor into that client by itself. Any other link opens in the persona they are in. If it is the wrong one, they see Access Denied with the persona to use, and a **Switch to …** button when the page belongs to someone they advise.

**Why can't an advisor stay on Self?**
Advisors whose own firm is an entity of type **Investor Advisor** are switched into their first client automatically whenever a page loads, so choosing **Self** lasts only until the next full page load. Report it to CapHive support if an advisor needs to work in their own firm's view.

**Why can't a switched advisor open All Notifications?**
The notifications page is not available to an advisor while they are switched into a client, even though the bell shows a count. They choose **Self** in the persona dropdown to open it.

**Adding an advisor again says "Email has already been taken".**
The advisor was set up for this investor before and that record was deleted; the old record still blocks a new one with the same email. Ask CapHive support to restore the advisor record rather than creating a new one.

**Why does an advisor not get our KYC emails?**
Open Company menu → **Advisors** → the advisor and check the grant: **Enable Kycs** must be on, **Allowed Roles** must include *employee* or *company_admin*, and the grant needs **Investor Kyc Read**, **Investor Kyc Update** or access on the KYC's fund (the fund's **Access** tab → **Select Fund Advisor**). The advisor's own login settings and the company they are switched into make no difference.

**Why does an advisor get KYC emails for funds they do not cover?**
Their grant has **Investor Kyc Read** or **Investor Kyc Update**, or *company_admin* in **Allowed Roles**, each of which covers every KYC in your organisation. Turn those off on the grant and give access on the right funds' **Access** tabs instead.

**Can one advisor work with several of my funds?**
Yes. Add them from a commitment in each fund you want to share; their access expands to exactly those funds.

**Does the advisor need a separate login for each client?**
No. They keep one identity and switch personas to move between their own firm and each client organisation that has granted them access.

**Why is an advisor listed on a folio they don't handle in Advisor KYC Status?**
Advisor access is given per stakeholder and fund, not per folio. If the stakeholder has several folios in the fund, every one of their advisors is listed on every folio.

**Why does Advisor KYC Status say Access Approved: No?**
The advisor's row on the stakeholder's **Users** tab is not approved, so the advisor cannot open that stakeholder's KYC and their own report is empty. Approve them there.

**Why is someone missing from Advisor KYC Status?**
The report lists Investor Advisors, who act for a stakeholder. Fund Advisors, who work inside your company, are left out, and so is an advisor who was never given access to this fund.

**Can an advisor see my other investors?**
No — only the specific investors and funds explicitly shared with them.

**How do I revoke access?**
Delete the advisor's row on the stakeholder's **Users** tab; their fund access is revoked wherever no other approved advisor access still links them. The investor firm's admin can also delete the advisor record under Company menu → **Advisors**, which removes all of its grants.

**What happens when the advisor switches back to their own firm?**
Their normal identity and permissions are restored, and your organisation's data is no longer visible to them.

**Saving says "No existing user found in the system. Advisor has not been setup."**
The **New Fund Advisor** form on the Advisors page only links an existing advisor login. Add the person through **Actions → Add Investor Advisor** on a commitment, or the fund import, which create the login for you.

**Saving says "User has not been setup as an investor advisor."**
That email belongs to a regular CapHive user (for example an investor or fund employee), who cannot be made an advisor. Use a different email for the advisor role, or ask CapHive support.

**The Add Investor Advisor item gives "not authorised".**
Only company admins of the fund's entity can add advisors. Ask a company admin to add them, or to give you the role.

**The advisor cannot find the client in their persona dropdown.**
The dropdown lists only active entities with an advisor record for that user, and it can take until their next sign-in or persona switch to show a newly added client. Check the advisor's row is still on the stakeholder's **Users** tab and that the investor's entity has not been deactivated; if the advisor record was deleted, add them again from the commitment.

**Give Onboard says "No advisor found with that email". What do I do?**
The person needs an investor advisor login in their own firm first. An advisor firm's company admin can create one, or ask CapHive support. Check the spelling of the email too, then try **Give Onboard** again.

**Why were an outside advisor's rows refused in their onboarding sheet?**
Rows from an outside advisor need an **Import Ref**, and they can't add to a stakeholder your company already has. The results file gives the reason for each row. If the LP already exists, your own team should add the new KYC or commitment. See [Onboard Stakeholder](investor_onboarding_user_guide).

**The advisor has no persona dropdown in the top bar at all.**
This is different from the dropdown being empty: the whole control is missing. It appears only once the advisor's own advisory firm is recorded on their account, which happens automatically when their login is created inside a firm whose entity type is **Investor Advisor**. If it never got recorded they will see no dropdown however many clients have added them. Ask CapHive support to check the advisor's user page, which shows exactly what is missing.

**We turned an existing user into an advisor and the dropdown never appeared.**
That is the usual cause of a missing dropdown. Adding an advisor from a commitment creates the login and the firm together, but when the email already belongs to someone in your system — for example an existing stakeholder user — that step is skipped and their advisory firm is never recorded on their account. Support can repair the account in seconds; the advisor then signs out and back in.

**Adding an advisor is refused with "… is not an advisory firm".**
The email belongs to a user who sits inside an ordinary company — a fund, a company or a stakeholder entity — rather than an advisory one. Create their firm as an entity of type **Investor Advisor**, move that user into it, then add them as an advisor. This check exists so the advisor is not created in a state where they could never switch to your client.

**The advisor signs in, switches to our client and the app looks empty.**
Once switched in, the advisor's menus come from the advisor record at that client, not from their own account, so a record with no modules ticked shows an advisor almost nothing and can make funds look inaccessible even where access has been granted. Advisors added with **Actions → Add Investor Advisor** inherit the investor's modules automatically; ones added from Company menu → [**Advisors**](/investor_advisors) need the boxes ticked on that form. Edit the advisor and enable the modules they need.

**The advisor can switch to our client but every screen is empty.**
Switching in grants no access by itself — it only puts the advisor into the client's view. They see a fund, deal or document only where it has been shared with them explicitly. Open the fund and grant them access, or add them again from the relevant commitment, which does both in one step.

**How do we check an advisor's setup is complete?**
Ask CapHive support to open the advisor's user page. For advisor accounts it shows an **Investor Advisor Health Check** listing whether the dropdown will appear, which companies they can switch to, and anything blocking them — each with what to do about it. It is visible to support only, so send them the advisor's email address.

## Related Guides

- [Investor Access & Permissions](investor_access_tutorial) — the Stakeholder User record an advisor gets on the investor.
- [Investors (Stakeholders)](investors_user_guide) — the investor an advisor acts for.
- [Capital Commitments](capital_commitments_user_guide) — the commitment page where **Add Investor Advisor** lives.
- [User and Role Management](user_role_management_user_guide) — the Investor Advisor role and allowed roles.
- [Entities](entities_user_guide) — the Investor Advisor entity created for the advisor's firm.
- [Investor KYC](investor_kyc_user_guide) — the KYC records advisors can read for their clients.
- [Onboard Stakeholder](investor_onboarding_user_guide) — the wizard and sheet an onboarding partner uses.
