# User and Role Management User Guide

Users are the login accounts — staff and investors — who access CapHive and act within it. Every user belongs to an entity, and their **role** decides what they can do. This guide covers creating users, the role system, advisor dual-access, and impersonation for support.

> **Where to find it:** Company menu (the **house icon** at the top right, tooltip "Company menu") → [**User / Company Employees**](/users) → **New User** creates a staff login; **Edit** on a user sets **Roles**, feature toggles and extended permissions. To give an employee access to several funds at once, open the user (**Show**) → **Fund Access**. Needs the company admin role; your own account is under your avatar → **My Profile**.

It's written for administrators.

---

## Table of Contents

1. [Key Concepts](#key-concepts)
2. [The Roles at a Glance](#the-roles-at-a-glance)
3. [Which Role a New User Gets](#which-role-a-new-user-gets)
4. [Creating a User](#creating-a-user)
5. [Importing Employees from Excel](#importing-employees-from-excel)
6. [Staff (Employee) Roles](#staff-employee-roles)
7. [The Investor Role](#the-investor-role)
8. [The Investor Advisor Role (Dual Access)](#the-investor-advisor-role-dual-access)
9. [The Relationship Manager (RM) Role](#the-relationship-manager-rm-role)
10. [Support and Super Roles](#support-and-super-roles)
11. [Per-User Feature Access](#per-user-feature-access)
12. [Giving an Employee Access to Funds](#giving-an-employee-access-to-funds)
13. [Joining and Password Setup](#joining-and-password-setup)
14. [Impersonation (Support)](#impersonation-support)
15. [Active and Inactive Users](#active-and-inactive-users)
16. [WhatsApp Notifications](#whatsapp-notifications)
17. [Worked Example](#worked-example)
18. [Frequently Asked Questions](#frequently-asked-questions)
19. [Related Guides](#related-guides)

---

## Key Concepts

| Term | Meaning |
|------|---------|
| **User** | A login account belonging to an entity. |
| **Role** | A permission label that defines what the user can do. |
| **Active role** | The role the user is currently operating under (matters mainly for advisors). |
| **Advisor entity** | The second entity an investor advisor can act as. |
| **Impersonation** | Support staff temporarily acting as another user to help them. |

---

## The Roles at a Glance

A user can hold several roles but operates under one at a time.

```mermaid
graph TD
    User --> employee
    User --> investor
    User --> investor_advisor[investor advisor]
    User --> rm[relationship manager]
    User --> company_admin[company admin]
    User --> approver
    User --> signatory
    User --> support
    User --> super
```

| Role | Who has it | What it allows |
|------|------------|----------------|
| **Employee** | Staff of Company, Investment Fund or Angel Fund entities | Full back-office access for their entity. |
| **Investor** | Users of Investor, Investment Advisor, Family Office entities | Investor portal access. |
| **Investor Advisor** | Users of Investor Advisor entities | Switch between advisor and investor views. |
| **Relationship Manager (RM)** | Investor users with access on a stakeholder whose category is RM | A relationship-manager view of their assigned investors. |
| **Company Admin** | Designated admins within a company | Administrative operations. |
| **Approver** | Staff trusted to sign off | Approve capital calls, distributions, documents, NAVs, loan terms and more — see [What an approver can approve](#what-an-approver-can-approve). |
| **Signatory** | Users who sign documents | E-signing (not assignable from the user **Edit** page). |
| **Support** | CapHive support staff | Can log in as a client user through an enabled support mapping. |
| **Super** | CapHive super admins | Full system access. |

---

## Which Role a New User Gets

When you create a user, a role is assigned automatically based on the entity type:

```mermaid
flowchart TD
    A[User created] --> B{Entity type}
    B -->|Company / Investment Fund / Angel Fund| C[Employee]
    B -->|Investor Advisor| D[Investor Advisor<br/>advisor entity set]
    B -->|Investor / Investment Advisor / Family Office| E[Investor]
    B -->|Holding / Group Company| G[No role<br/>admin adds employee]
    E -->|access on an RM-category stakeholder| F[also Relationship Manager]
```

---

## Creating a User

Go to Company menu → [**User / Company Employees**](/users) → **New User**. The user is always created in your own entity; there is no entity field.

**Required:**

| Field | Notes |
|-------|-------|
| **First / Last Name** | For display and emails. |
| **Email** | The login identifier. |
| **Password / Password Confirmation** | The user's initial password. |

**Optional:**

| Field | Notes |
|-------|-------|
| **Mobile Phone / Country Code** | For WhatsApp notifications. |
| **Department** | Team or division label. |
| **Tags** | Labels that help group users for sending notifications. |

On creation, the system assigns the right role, activates the account, and links any Stakeholder User (Investor Access) records already added for that email. No invitation email is sent — share the password, or ask the user to use **Log in with an email link instead** or **Reset Password** on the login page.

---

## Importing Employees from Excel

Company admins can create logins for a whole team from one sheet: Company menu → [**User / Company Employees**](/users) → **Upload** (beside **New User**).

| Column | Needed | What to enter |
|---|---|---|
| **First Name**, **Last Name**, **Email** | Yes | One person per row. The email must not belong to an existing CapHive login |
| **Country Code**, **Phone** | No | The code as `91`, `+91` or `IN` |
| **Department**, **Tags** | No | As on the user form |
| **Roles** | No | `company_admin`, `approver` or `employee`, separated by commas. Every new user is an employee anyway |
| **WhatsApp Enabled** | No | `Yes` to send WhatsApp messages too |

- New users are given the modules **you** have switched on, not every module of the firm.
- No invitation email is sent and no password is shown. Each person signs in with **Log in with an email link instead** or **Reset Password**.
- A row for an email that already has a login fails, and that login is not changed. The other rows are still created.

---

## Staff (Employee) Roles

Employees are staff of a Company, Fund, or Holding entity, with back-office access to the entity's investors, calls, commitments, distributions, documents, tasks, reports, and approvals. Company admins see every fund; other employees see only the funds they have been given access to — see [Giving an Employee Access to Funds](#giving-an-employee-access-to-funds).

Within the employee role, a company admin can add or remove these roles in the **Roles** box on an existing user's **Edit** page (these three are the only roles editable there):

- **Company Admin** — administrative operations (managing settings, creating users).
- **Approver** — can approve calls, distributions, documents, loan terms and other records (see [below](#what-an-approver-can-approve)).
- **Employee** — the base back-office role.

The **Signatory** role cannot be assigned from this page.

### What an approver can approve

The role is needed on top of access to the record itself: an approver who can't open a fund can't approve anything in it.

| Area | What needs the Approver role |
|---|---|
| Funds | Capital calls, distributions, fund ledger journals (never one's own) |
| Open-ended funds | NAVs, late fees and dealing orders |
| Debt funds | Loan terms, credit decisions (such as a write-off, restructure or waiver) and period closes |
| Deals and secondaries | Expressions of interest, offers and secondary sales |
| Documents and others | Documents marked for approval, approvals, shareholder positions. KPI reports can be approved by an approver or a company admin |

Verifying a KYC is different: it needs the **Investor Kyc Approve** permission (or company admin), not this role.

---

## The Investor Role

Investor users see the investor portal, scoped to:

- Funds and items their investor entity has been granted access to.
- Their own commitments, capital calls, and distributions.
- Documents shared with them.

Investor users are usually created through the **Investor Access** workflow — see the [Investor Access guide](investor_access_tutorial).

---

## The Investor Advisor Role (Dual Access)

An investor advisor belongs to an **Investor Advisor** entity and can operate in two contexts, switching between them:

```mermaid
flowchart LR
    IA[Investor Advisor user] -->|as their own firm| AdvisorEntity[Advisor firm<br/>back office]
    IA -->|on a client's behalf| InvestorPortal[Client entity<br/>portal access]
```

The advisor's home entity is fixed when their account is created, and the set of roles they can switch between is configured at the same time. When acting on a client's behalf, they see only what's been explicitly shared with them. See the [Investor Advisor guide](investor_advisor_user_guide).

---

## The Relationship Manager (RM) Role

A user is given the RM role when their account is created, if they already have a Stakeholder User (Investor Access) record on a stakeholder whose **Category** is **RM**. RM users can:

- See the investors assigned to them.
- Receive notifications routed through their RM assignments.
- Use an RM-specific view of investor portfolios.

---

## Support and Super Roles

| Role | Access |
|------|--------|
| **Support** | Can log in as a client user to help troubleshoot, when an enabled support mapping allows it (see below). |
| **Super** | Full system access, across all entities. |

---

## Per-User Feature Access

Beyond the entity-wide feature toggles, each user has their own feature access, granted in full by default. For example, giving a user **Deals** access also enables **kanban boards** for them. This lets you fine-tune what an individual can use within an entity that has a feature switched on.

### KYC toggles on a user

A company admin sees these toggles on a user's **Edit** page. Together they decide which KYCs the user sees on the KYCs list and pages, and which KYC emails they get:

| Toggle | What it gives |
|---|---|
| **Enable Kycs** | Required for everything below; with it off an employee sees no KYCs and gets no KYC emails |
| **Investor Kyc Read** | Every KYC in your organisation, whatever the fund, plus their **KYC Submitted** and **KYC Updated** emails |
| **Investor Kyc Update** | The same as **Investor Kyc Read**, plus editing those KYCs |
| **Investor Kyc Create** / **Delete** / **Approve** | Creating KYCs, and deleting or verifying the KYCs the user can see |

Without **Investor Kyc Read** or **Investor Kyc Update**, an employee sees only KYCs committed to funds they have access to (the fund's **Access** tab) — never a KYC with no commitment yet, since it has no fund to check. Company admins see every KYC regardless. The full rule and matrix are in [Who Can See a KYC and Get Its Emails](investor_kyc_user_guide#who-can-see-a-kyc-and-get-its-emails).

---

## Giving an Employee Access to Funds

An employee who is not a company admin sees a fund only after they are given access to it. There are two ways to do that:

- **One fund, many people:** the fund's **Access** tab → **Grant Access** → **Employee**, then pick the employees.
- **One person, many funds:** Company menu → [**User / Company Employees**](/users) → **Show** on the employee → **Fund Access**.

The **Fund Access** screen lists every fund in your entity with a checkbox:

1. **Choose funds.** Tick the funds to add. Use the filter box to narrow the list by name, and **Select all shown** to tick every fund the filter is showing. Each row shows the fund's status, when and by whom access was granted, and its permissions. Funds the employee already has are ticked and locked, with a **Manage on fund** button in the **Actions** column. Funds you can't edit are greyed out.
2. **Permissions for the funds you add.** **Read** is always included. Add **Create**, **Update** or **Delete** as needed. These apply only to the funds you are adding now.
3. **Notify.** Turn on the **Email … about each fund added** toggle to send one "you have been granted access" email per fund. It is off by default.
4. Click **Grant access**. A popup lists what will happen: the funds, the permissions (with a warning if **Delete** is included), whether an email goes out, and that existing funds are left alone. Click **Grant access** in the popup to grant them.

> **This screen only adds access.** It never removes a fund and never changes the permissions of a fund the employee already has. To do either, use **Manage on fund**, which opens that fund's **Access** tab.

The access granted here is exactly the same as granting the employee on the fund's **Access** tab, so it also covers the fund's data room. The button appears only for company admins, only on employees of your own entity (not advisors), and only when funds are enabled for you. Company admins don't need it: the screen just notes that they already see every fund.

---

## Joining and Password Setup

- **New users** receive no confirmation or invitation email, and there is no account-confirmation step; they can log in as soon as they are created.
- **Staff users created on New User** log in with the password the admin set, or use **Reset Password** / **Log in with an email link instead** on the login page.
- **System-created users** (for example, created behind a Stakeholder User record) are prompted to set their own password on their first login.
- Password-reset and email-link emails are sent in the background.

---

## Impersonation (Support)

Support staff can log in **as** a user without knowing their password, to see exactly what that user sees and help resolve issues.

```mermaid
flowchart LR
    S[Support user] -->|Click To Login| T[Target user's view]
    T -->|audit trail records| S
```

> **Audit:** actions taken during a logged-in-as session are recorded in the audit trail against the real support user, not the user being viewed. Only CapHive **Support** and **Super** users can do this, from **Click To Login** on the user in the Admin panel, and only when the client has an enabled support mapping whose login-as whitelist includes that support user's email. There is no "view as" feature for fund users.

Who support can never log in as, whatever the mapping says:

- **Another CapHive support or super user**, even one switched into your firm.
- **A user who has switched off Enable support** on their own profile (**Edit** on their user page). Only that user can switch it back on; a company admin or support cannot.
- **Themselves.**

The same rules apply when a signed-in support or super user opens one of your users' emailed sign-in links: it is refused, or recorded as a support log-in, never treated as that user signing in.

While logged in as one of your users, support has only that user's own rights — for example, logged in as an employee it cannot open or edit other users' profiles or reset their two-factor method.

---

## Active and Inactive Users

A user's **active** flag controls whether they can log in. It's turned off when an entity is deactivated (all its staff are deactivated at once) or when a CapHive super user sets a user inactive in the Admin panel (CapHive support staff see the Admin panel's user pages read-only). Company admins have no active switch on the user form, and users cannot be deleted from CapHive screens. To reactivate, support turns the flag back on — but note that if the entity itself is still disabled, the user remains blocked.

---

## WhatsApp Notifications

A user receives WhatsApp notifications when WhatsApp is enabled on their account, a phone number and call code are set, and WhatsApp credentials are configured (at the entity or platform level). WhatsApp is in addition to email, not a replacement.

---

## Worked Example

Onboarding a new analyst to a fund, and giving them approval rights:

1. **Company menu → User / Company Employees → New User.** Enter the analyst's name, email and an initial password. They're created in the fund's entity as an **Employee**; no invitation email is sent.
2. Share the password, or ask the analyst to use **Reset Password** on the login page to choose their own.
3. To let them act in approval workflows, open the user → **Edit** and add `approver` in **Roles**.
4. Later, the analyst needs to manage the deal pipeline — switch on **Enable Deals** for them, which also enables kanban boards.
5. When they leave, ask CapHive support to set their account to **inactive** — their history is preserved, but they can no longer log in.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I manage my entity's users?**
Click the **house icon** at the top right (tooltip "Company menu") to open the Company menu, then [**User / Company Employees**](/users). The list shows every login account in your entity with **Show** and **Edit** buttons; company admins also see **New User**.

**Where do I see or edit my own account?**
Click your avatar in the top bar → **My Profile / Account Settings**, then **Edit**. You can edit your own name, department, WhatsApp and two-factor settings there, and change your mobile number with **Change phone** on the page itself. Your email can't be changed, and roles and feature toggles are shown only to company admins.

**Where are a user's roles and permissions set?**
Company menu → [**User / Company Employees**](/users) → **Edit** on the user. Company admins see a **Roles** box (on existing users only), the feature toggles and, for users who are not company admins, the extended permission toggles such as *Investor Kyc Approve*.

**Where do I add investor logins and advisors?**
Investor logins are added as Stakeholder Users on the stakeholder's **Users** tab (see the [Investor Access guide](investor_access_tutorial)). Advisors are managed from Company menu → [**Advisors / External Company Advisors**](/investor_advisors) (see the [Investor Advisor guide](investor_advisor_user_guide)).

**Where do I give an employee access to several funds at once?**
Company menu → [**User / Company Employees**](/users) → **Show** on the employee → **Fund Access**. Tick the funds, choose the permissions and click **Grant access**. You must be a company admin, and funds must be enabled for you.

**Why don't I see the Fund Access button on a user?**
It shows only to company admins with funds enabled, and only on employees of your own entity. Investor advisors don't get it: their fund access is set up from the fund's **Access** tab or the commitment's **Add Investor Advisor**.

**Where do I add many employees from a spreadsheet?**
Company menu → [**User / Company Employees**](/users) → **Upload**, beside **New User**. Only company admins see it. It opens the import form with a sample sheet to download. See [Importing Employees from Excel](#importing-employees-from-excel).

**Where are my API tokens and passkeys?**
Click your avatar → **My Profile / Account Settings**. On your own page only, buttons at the bottom open **API tokens** and **Passkeys**, and **Mobile Devices** once a phone has signed in to the CapHive app. Nobody else sees these buttons on your page, not even a company admin.

**Where do I switch between my company view and my investments?**
If your account holds both the employee and investor roles, a persona dropdown in the top bar offers **My Company** and **My Investments**. Investor advisors get their own persona dropdown listing the investors they act for.

### Creating, updating and managing users

**How do I give an employee access to multiple funds in one go?**
Open the employee (Company menu → **User / Company Employees** → **Show**) and click **Fund Access**. Tick every fund they need, add **Create**, **Update** or **Delete** if required (**Read** is always included), then **Grant access**, check the summary popup and click **Grant access** again. Each fund gets the same access the fund's **Access** tab would give.

**How do I remove an employee's access to a fund, or change its permissions?**
Use the fund's **Access** tab; the **Fund Access** screen only adds access. On **Fund Access**, the **Manage on fund** button next to an already-granted fund takes you straight there.

**How do I let a user see KYCs in every fund?**
Company menu → [**User / Company Employees**](/users) → the user → **Edit**, then switch on **Enable Kycs** and **Investor Kyc Read** (or **Investor Kyc Update** if they should also edit). They then see every KYC in your organisation and get its emails. Only company admins see these toggles. See [KYC toggles on a user](#kyc-toggles-on-a-user).

**How do I create a staff user?**
Company menu → [**User / Company Employees**](/users) → **New User**. Enter **First Name**, **Last Name**, **Email**, optionally country code, **Mobile Phone** and **Department**, set a **Password** and **Password Confirmation**, and click **Save**. The user is always created in your own entity. See [Creating a User](#creating-a-user).

**How do I bulk import employees (create many user logins at once)?**
Company menu → [**User / Company Employees**](/users) → **Upload**, fill the sample sheet and upload it. **First Name**, **Last Name** and **Email** are required; **Country Code**, **Phone**, **Department**, **Roles**, **Tags** and **WhatsApp Enabled** are optional. You must be a company admin. See [Importing Employees from Excel](#importing-employees-from-excel).

**How do I change a user's mobile number?**
Open the user (or your own profile) and click **Change phone** next to **Mobile Phone**, enter the new number and click **Send Code**. A 6-digit code is emailed to that user, who must give it to you if you are changing it for them. The number changes only when the code is entered, within 10 minutes. A user with no number yet can have the first one added on **Edit**.

**How do I create an API token for a script or integration?**
Avatar → **My Profile / Account Settings** → **API tokens**. Type a name, click **New token** and copy it straight away, because it is shown only once. The token acts as you, with exactly your access, and lasts 90 days. You can hold up to 10 live tokens and revoke any of them on the same page.

**How do I make someone a company admin or approver?**
Open the user → **Edit**, and in **Roles** add `company_admin`, `approver` or `employee` (or remove them), then **Save**. The Roles box appears only on existing users and only to company admins; other roles such as investor, investor advisor, RM, support and super cannot be changed here.

**How do I limit which modules a user can use?**
On the user's **Edit** page, switch off the feature toggles (for example **Enable Funds**, **Enable Deals**, **Enable Kycs**). Only features enabled for the entity are listed. See [Per-User Feature Access](#per-user-feature-access).

**How do I give an employee rights over stakeholders and KYCs without making them admin?**
On the user's **Edit** page turn on the extended permissions they need: **Investor Create/Read/Update/Destroy** and **Investor Kyc Create/Read/Update/Delete/Approve** (and **Investor Kyc Onboarding**). These toggles are hidden for company admins, who already have every right.

**How do I edit a user?**
Company menu → **User / Company Employees** → **Edit** on the row, change the fields and **Save**. The email can't be changed, and an existing mobile number is changed with **Change phone** on the user's page. Company admins can edit anyone in their entity; everyone else can edit only their own account.

**How do I deactivate or delete a user?**
Users cannot be deleted from CapHive screens, to preserve their history. Company admins have no deactivate switch on the user form; ask CapHive support to set the user inactive in the Admin panel. Deactivating the whole entity also deactivates every user in it. See [Active and Inactive Users](#active-and-inactive-users).

**How do I reset a user's two-factor authentication?**
Open the user's page and click **Reset 2FA Method** next to the two-factor row (users see **Change 2FA Method** on their own page). It is available to the user, a company admin of the same entity, or CapHive support with an enabled mapping to your entity, once a method has been chosen. A CapHive support or super user's own method can be reset only by them or a super user. See the [Two-Factor Authentication guide](two_factor_authentication_user_guide).

**Which permission do I need to manage users?**
Creating users and changing roles, features or extended permissions needs the company admin role. Investor advisors cannot open the user list at all.

### Why roles and permissions matter

**Why use roles and feature toggles instead of giving everyone admin?**
Company admins can see every stakeholder, KYC and access list and change entity settings. Employees with narrower toggles and extended permissions see only the funds and stakeholders they need, which limits mistakes and keeps sensitive investor data on a need-to-know basis.

**What does the approver role let someone do?**
Approvers can approve capital calls, distributions, documents, NAVs, offers, expressions of interest and, on debt funds, loan terms, credit decisions and period closes. They also need access to the fund or record itself. Without the role the approve buttons are missing or greyed out, even for staff who can edit the record. Full list: [What an approver can approve](#what-an-approver-can-approve).

**Does approving a loan's terms, a credit decision or a period close need the approver role?**
Yes, on a debt fund all three do, together with edit access to the fund. Anyone with edit access can prepare them and send them for approval. The person who prepared them may also approve them if they hold the role; the page shows both names. See [Managing Loans](managing_loans_user_guide).

**Does an approver automatically get to verify KYCs?**
No. Verifying a KYC needs the **Investor Kyc Approve** permission on the user's **Edit** page, or the company admin role. Give both if one person should do both jobs.

**Why import employees instead of adding them one by one?**
One sheet creates the whole team with their roles and departments, and every row that fails is listed with its reason. It suits a new firm setting up CapHive or a team joining together. For one or two people **New User** is quicker.

**What happens if I don't set extended permissions for an employee?**
They can open stakeholder and KYC screens they have been given access to, but cannot create, edit, delete, verify or approve those records, and buttons such as **New Stakeholder**, **Edit** and **Verify** are missing for them.

**Who typically manages users?**
A company admin at the fund or company (often operations or compliance) creates staff accounts and sets their roles. CapHive support handles deactivation, impersonation and entity-level feature switches.

### What happens when I …

**What happens when I grant fund access from the Fund Access screen?**
One access entry is created per ticked fund, recorded as granted by you, with **Read** plus any permissions you ticked. The employee sees those funds, and their data rooms, at once. They get an email per fund only if you turned on the email toggle. Nothing changes for funds they already had.

**What happens to funds the employee already has when I use Fund Access?**
Nothing. They are shown ticked and locked, and their permissions are left as they are, even if you pick different permissions for the new funds. Change them on the fund's **Access** tab.

**What happens when I turn on Investor Kyc Read for a user?**
They see every KYC in your organisation on the KYCs list and can open each one, whatever the fund and even without fund access. They also start getting the **KYC Submitted** and **KYC Updated** emails for all of them. It does not let them change a KYC; that needs **Investor Kyc Update**.

**What happens when I create a user?**
The account is created in your entity, marked active, given a role from the entity type (employee for companies and funds, investor for investor entities, investor advisor for advisor entities) and all features switched on. Any Stakeholder User records already added for that email are linked to the new account. No invitation email is sent, so share the password or ask them to use **Log in with an email link instead** on the login page.

**What happens when I change a user's roles?**
The selected roles among `company_admin`, `approver` and `employee` are added and any unselected ones removed as soon as you save. The change applies on the user's next page load. Company admins are emailed when someone gains or loses the company admin or approver role, and the change is listed in [Security Events](security_events_user_guide).

**What happens when I turn off a feature for a user?**
The matching sidebar menu and screens disappear for that user only; the entity's data is untouched and other users are unaffected. Turning **Enable Deals** on also turns on kanban boards for the user.

**What happens when I change a user's email or phone?**
The email can't be changed once the user is created; create a new user for a new address. A mobile number changes only after the 6-digit code emailed to the user is entered. The user then gets an email saying who changed it, and their Stakeholder User records take the new number too.

**What happens when I import a sheet of employees?**
One login is created per row, in your own firm, as an employee plus any **Roles** on the row, with the modules you have yourself. No invitation email is sent. A row whose email already has a CapHive login fails and that login is left as it is. Deleting the import's data later does not remove the logins.

**What happens to my API tokens when I change my password or leave?**
A password change leaves them working, so revoke them yourself if you think one has leaked. They stop working when your account is made inactive, and each one ends 90 days after it was created.

**What happens when a user is deactivated?**
They can no longer sign in; their records, notes, tasks and audit history are kept. If the entity is later re-activated, the user stays inactive until support switches them back on.

**What happens when support logs in as a user?**
The support user sees exactly what that user sees. It is only possible when the client has an enabled support mapping that whitelists that support user, and never for a user who switched off **Enable support**. The audit trail records the real support user behind every action. See [Impersonation (Support)](#impersonation-support).

**How do I stop CapHive support from logging in as me?**
Open your user page → **Edit**, switch off **Enable support** and **Save**. Click To Login and your emailed sign-in links then refuse any support user. Only you can switch it back on; it is also switched on again for everyone in your firm whenever support access to the firm is re-enabled.

### Troubleshooting and edge cases

**Why is a fund greyed out on the Fund Access screen?**
Either the employee already has it (ticked, with **Has access** and their permissions shown) or you can't edit that fund yourself (**You can't edit this fund**). You can only grant funds you have update access to; ask a company admin to grant the rest.

**Why did Fund Access say "Nothing was granted"?**
If any selected fund can't be granted, nothing is granted, so you never end up with half the list. The message names the fund and the reason. Refresh the screen, untick that fund and try again.

**Why does a user see only some KYCs?**
They have neither **Investor Kyc Read** nor **Investor Kyc Update**, so they see only KYCs committed to funds they have access to — not KYCs with no commitment yet (common during onboarding). Turn one of those toggles on from their **Edit** page, or add them on the fund's **Access** tab. If they see no KYCs at all, check **Enable Kycs**.

**Why did rows of my employee import fail?**
The usual reasons are an email that already has a CapHive login ("A user with the email … already exists"), a missing name or email, or a role that isn't `company_admin`, `approver` or `employee`. Fix those rows and upload only them; the rows that worked are already logins.

**An imported employee doesn't know their password. How do they sign in?**
Imports never show or email a password. The person opens the login page, enters their email and uses **Log in with an email link instead** or **Reset Password**, and is then offered to set a password of their own.

**An imported employee can't see a menu that the rest of the team has.**
Imported users start with only the modules the person who uploaded the sheet had. A company admin can switch more on from the user's **Edit** page. For funds, also give them access with **Fund Access**.

**Why is the email field greyed out on a user's Edit page?**
An email can't be changed after the user is created, because it is the login and is linked to the person's records. Create a new user with the new address and ask CapHive support to make the old one inactive.

**CapHive says I already have 10 live tokens. What do I do?**
Ten is the most you can hold at once. Open **API tokens** on your profile, revoke one you no longer use and create the new one.

**My fund's outside advisor behaves like one of our staff. Is that right?**
Yes, for an advisor your firm added under **Advisors** who is working in your company: they see your funds with the permissions you gave them, as an employee would. Change what they can do on their advisor record, not on the user list. See the [Investor Advisor guide](investor_advisor_user_guide).

**Can a user belong to multiple entities?**
Not directly — a user has one home entity. Investor advisors can act for several investors through their advisor persona. For genuine multi-entity staff, create a separate account per entity.

**How do I give an employee admin access?**
Open the user → **Edit** and add `company_admin` in the **Roles** box, then **Save**. You must be a company admin yourself.

**Why isn't my new user receiving an invitation email?**
CapHive does not send one when a user is created. Give them the password you set, or ask them to open the login page and use **Log in with an email link instead** or **Reset Password**; those emails come from the CapHive notification address, so check spam if they do not arrive.

**What happens when I change a user's password?**
The new password works at their next login. Accounts created automatically through Stakeholder User records are asked to set their own password the first time they log in.

**Can one account be both an investor and a fund employee?**
Usually no: an investor login must belong to the stakeholder's own investor entity, so a fund employee cannot be added as a Stakeholder User of another firm. Create a separate account for the person's investor role; accounts that do hold both roles get a **My Company / My Investments** switch in the top bar.

**How do I deactivate a user without deleting them?**
Ask CapHive support to set the account inactive. Their data and history stay; they just can't log in.

**What's the difference between Company Admin and Employee?**
Every company admin is also an employee. Company Admin adds administrative powers (creating users, changing roles and permissions, editing the entity profile, seeing all notes and access lists) on top of normal operational access.

**I cannot see the Roles box or the permission toggles on the Edit page.**
They are shown only to company admins. The **Roles** box also appears only when editing an existing user, not on **New User**, and the feature toggles are hidden when editing an investor login.

**A user has a feature toggled on but still cannot see the menu.**
The feature must also be enabled for the entity, which only CapHive support can switch on; the user toggle cannot grant a feature the entity does not have. See the [Entities guide](entities_user_guide).

**Why does a new user have no role?**
Roles are assigned automatically only for Company, Investment Fund, Angel Fund, Investor Advisor, Investor, Investment Advisor and Family Office entities. Users of other entity types (for example Holding or Group Company) are created without a role, so a company admin must add `employee` from **Edit**.

## Related Guides

- [Entities](entities_user_guide) — the entity every user belongs to and its feature switches.
- [Investor Access & Permissions](investor_access_tutorial) — how investor logins are created and approved.
- [Investor Advisor](investor_advisor_user_guide) — the dual-access advisor role and persona switching.
- [Investors (Stakeholders)](investors_user_guide) — what the Investor Create/Read/Update/Destroy permissions control.
- [Investor KYC](investor_kyc_user_guide) — what the KYC extended permissions control.
- [Two-Factor Authentication](two_factor_authentication_user_guide) — enabling and resetting 2FA for a user.
- [Approvals](approvals_user_guide) — approvals an approver sends out and closes.
- [Managing Loans](managing_loans_user_guide) — the loan terms, credit decisions and period closes an approver signs off.
- [Security Events](security_events_user_guide) — the log of every role granted or removed, and the admin alerts for admin and approver changes.
