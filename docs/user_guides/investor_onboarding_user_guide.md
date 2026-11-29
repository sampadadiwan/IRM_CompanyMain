# Onboard Stakeholder

Onboard Stakeholder is a step-by-step wizard that sets up a new investor (stakeholder) and gets them a KYC to fill in, in one go: it creates the stakeholder, a user for its primary email, a blank KYC, a commitment in a fund, an investor advisor on that commitment, and sends the KYC email.

> **Where to find it:** Sidebar → [**Funds → Onboard Stakeholder**](/investor_onboardings/new), just below **KYCs**. It is also on Sidebar → [**Stakeholders → View Stakeholders**](/investors) as **Onboard** (next to **New**), and on a fund's **Commitments** tab as **Onboard Stakeholder**, which starts with that fund's commitment switched on. To onboard many stakeholders at once, use **Import from Excel** at the top of the wizard (see [Onboarding many stakeholders from Excel](#onboarding-many-stakeholders-from-excel)). Needs the *Investor Create* permission (or the company admin role); adding a commitment needs update access on the fund, and adding an advisor needs the company admin role.

## What the wizard does

Without the wizard, onboarding an LP takes several screens: create the stakeholder, add a Stakeholder User, create a KYC, add a commitment, add an investor advisor, then send the KYC. The wizard collects all of it and saves it with one click of **Onboard** on the last step.

| Step | What you enter | Required? |
|---|---|---|
| 1. What to Expect | Nothing; an overview | — |
| 2. Stakeholder | Stakeholder name, primary email, category, tags | Always |
| 3. User | First name, last name, country code, mobile number for the primary email | Switch **Add the primary email as a user** (off by default) |
| 4. KYC | Type (Individual / Non Individual) and **KYC Form** (Default, or your other KYC forms such as GIFT or Mauritius) | Always |
| 5. Commitment | Fund, commitment date, amount (0 by default), folio ID, fund close, unit type | Switch **Add a commitment** |
| 6. Investor Advisor | Advisor email, first name, last name, advisor firm | Switch **Add an investor advisor**; needs a commitment |
| 7. Send KYC Notification | **KYC required notification** (and which of your KYC required emails) or **Ad-hoc KYC notification** | Switch **Send the KYC email** (off by default) |

### All or nothing

Everything is saved together. If any part cannot be saved (for example the folio ID is already used in the fund), **nothing** is created: no stakeholder, user, KYC, commitment or advisor. The wizard shows what to fix at the top of the form. The KYC email is sent only after everything has been saved.

### What gets created

- **Stakeholder**: the same record as **New Stakeholder** creates, with its investor entity.
- **Stakeholder User**: an approved user for the primary email, with email notifications on.
- **KYC**: a blank Individual or Non Individual KYC in the KYC form you picked, for the stakeholder to complete.
- **Commitment**: a commitment in the fund, linked to the new KYC. The amount defaults to 0; change it later with a Commitment Adjustment.
- **Investor advisor**: the same as **Add Investor Advisor** on a commitment. The advisor gets access to the fund and becomes an approved user of the stakeholder.
- **KYC email**: sent to the new user and the advisor.

## Onboarding many stakeholders from Excel

**Import from Excel** (top right of the wizard) does what the wizard does for a whole spreadsheet: **one row onboards one stakeholder**, with its user, blank KYC, commitment, investor advisor and KYC email, using the same rules as the form. Download the sample from the upload screen; its columns follow the wizard's steps.

| Columns | Wizard step | Needed? |
|---|---|---|
| Stakeholder Name, Primary Email, Category, Tags | 2. Stakeholder | Name, email and category |
| Add User, First Name, Last Name, Country Code, Phone | 3. User | Only for a user |
| Kyc Type, Form Tag | 4. KYC | Optional (Individual, your latest KYC form) |
| Add Commitment, Fund, Commitment Date, Committed Amount, Unit Type, Fund Close, Folio Id | 5. Commitment | Only for a commitment |
| Add Advisor, Advisor Email, Advisor First Name, Advisor Last Name, Advisor Firm | 6. Investor Advisor | Only for an advisor (needs a commitment) |
| Send Kyc Email, Kyc Email Template | 7. Send KYC Notification | Optional |

- A section is switched on by its **Add ...** column, or simply by filling in any of its columns.
- Dates are read in your locale's format, the same as on your screens: `dd/mm/yyyy` for English, `mm/dd/yyyy` for US English. `yyyy-mm-dd` is accepted in any locale.
- Funds, KYC forms, advisor firms and KYC emails are entered by **name**, not id. An **Advisor Firm** that is not one you already work with creates a new firm.
- Each row is all or nothing, like the wizard. A row with a problem is reported in the results file with the wizard's own message, nothing of it is saved, and the other rows still import.
- The import only creates stakeholders. To change existing ones, use the Stakeholder, KYC and Commitment imports.
- The ad-hoc fund KYC email is not available in the import; **Send Kyc Email = Yes** sends the standard KYC required email (or the one named in **Kyc Email Template**).
- **Delete Imported Data** on the upload removes the stakeholders, users, KYCs, commitments and advisor grants that upload created.

## Frequently Asked Questions

### Navigation and getting there

**Where is the Onboard Stakeholder wizard?**
Open Sidebar → [**Funds → Onboard Stakeholder**](/investor_onboardings/new), just below **KYCs**. It is also the **Onboard** button on [**Stakeholders → View Stakeholders**](/investors), and **Onboard Stakeholder** on a fund's **Commitments** tab, which starts with that fund's commitment switched on.

**Why don't I see Onboard Stakeholder in the Funds menu or the Onboard button on the Stakeholders page?**
Both show only to users who can create stakeholders, that is with the *Investor Create* permission or the company admin role. Ask your company admin to grant it.

**Why don't I see Onboard Stakeholder on the fund's Commitments tab?**
It shows only when you have update access on the fund and can create stakeholders. Without either, use **Onboard** on the Stakeholders page, or ask your company admin for access.

**Why can't I pick a fund in the Commitment step?**
The fund list shows only the funds you have update access on. Ask your company admin for access to the fund, or onboard without a commitment and add the commitment later from the fund.

### Creating, updating and managing onboardings

**How do I onboard a new investor and send them a KYC in one go?**
Use **Onboard** on the Stakeholders page. Enter the stakeholder's name and primary email, switch on **Add the primary email as a user** and enter their name, choose the KYC type and form, optionally add a commitment and an advisor, switch on **Send the KYC email**, and click **Onboard** on the last step.

**How do I choose between Individual and Non Individual KYC?**
In step 4 pick **Individual** for a person and **Non Individual** for a company, trust, fund or other entity. The **KYC Form** list then shows the KYC forms set up for that type.

**How do I use a GIFT, Mauritius or other custom KYC form when onboarding?**
In step 4 choose the KYC type, then pick the form from **KYC Form**. The list shows each KYC form your company has for that type by its tag, with **Default** for the untagged one. The list is hidden when there is only one form for the type.

**What amount should I enter for the commitment?**
Usually 0, which is the default: at onboarding the commitment exists so the folio and KYC are linked to the fund. Change the amount later through a Commitment Adjustment on the commitment.

**Do I have to enter a folio ID?**
Only when the fund does not assign folio IDs automatically. If it does, the field shows the next ID as a placeholder and you can leave it blank, or type your own. Folio IDs must be unique within a fund.

**How do I pick the fund close for the commitment?**
Step 5 lists the closes already used by the fund's commitments; choose one, or choose **Other** and type a new one. For a fund with no commitments yet, type the close, for example First Close.

**How do I add an investor advisor while onboarding?**
Switch on **Add a commitment** in step 5, then in step 6 switch on **Add an investor advisor** and enter the advisor's email, first name, last name and firm. If the advisor already works with your company, their name and firm are filled in when you leave the email field.

**Can I change the stakeholder, KYC or commitment after onboarding?**
Yes. Everything the wizard creates is an ordinary stakeholder, Stakeholder User, KYC, commitment and advisor, so edit each one from its own screen. The wizard itself is only for creating.

**Can I onboard an existing stakeholder with the wizard?**
No. The wizard always creates a new stakeholder, and the stakeholder name must be new. For an existing stakeholder, use the stakeholder's **KYC** tab (**New KYC → Send KYC to Stakeholder**) and the fund's **New Commitment** instead.

### Why use Onboard Stakeholder

**Why use the Onboard Stakeholder wizard instead of the separate screens?**
It replaces five or six screens with one form, and it saves everything together, so a mistake never leaves a half-onboarded investor (for example a stakeholder with no KYC, or a KYC not linked to the commitment). The KYC email goes out only once everything is in place.

**Why does the wizard link the KYC to the commitment?**
A commitment's KYC is what the fund's KYC lists, ad-hoc KYC emails and commitment documents use. Linking it at onboarding means the investor's KYC shows under the fund straight away.

### What happens when I …

**How do I onboard many stakeholders at once?**
On the wizard, click **Import from Excel**, download the sample, fill one row per stakeholder and upload it. Each row is onboarded as if you had gone through the wizard, and the upload screen shows how many rows succeeded and failed.

**Why did one row of my onboarding import fail while the others worked?**
Every row is saved on its own, all or nothing. The results file shows the reason for the failed row in the wizard's own words (for example "Fund 'X' not found" or "Stakeholder name is already the name of a stakeholder in your firm"). Nothing from that row was saved, so fix it and upload just the failed rows.

**Why does the import reject my file with "Column(s) not recognised"?**
The import has fixed columns and, unlike other imports, no custom-field columns, so a misspelled or extra heading is refused up front rather than ignored. Compare your headings with the sample.

**Can I use the import to update or add a commitment to a stakeholder I already have?**
No. Onboarding only creates, and a name or primary email you already have is rejected. Use the Stakeholder, KYC or Capital Commitment imports for existing stakeholders.

**What happens when I delete the imported data of an onboarding import?**
Everything that upload created is removed: the stakeholders, their users, KYCs, commitments and investor advisor grants. An advisor who already existed before the upload is not removed.

**What happens when I click Onboard?**
The stakeholder, the user (if switched on), the blank KYC, the commitment and the advisor (if switched on) are created together, then the KYC email is sent if you chose to send it. You are taken to the new stakeholder's page with a message listing what was created.

**What happens when one part of the onboarding fails?**
Nothing is saved. The wizard stays open with your entries and lists the problems at the top, for example a folio ID already used in the fund. Fix them and click **Onboard** again.

**What happens when I send the KYC required notification?**
The KYC is marked as sent and the KYC required email, with a link to the KYC, goes to the stakeholder's new user and to the advisor. Users tagged for other topics only are skipped, as for **Send KYC to Stakeholder**.

**How do I choose which KYC required email is sent?**
In step 7, with **KYC required notification** selected, pick it from **Which KYC required email**. The list shows your company's enabled KYC required custom notifications by subject (and tag), with the most recently added one preselected, the same one **Send KYC Required Notification** sends when you don't pick. If your company has none, the list is replaced by a note and CapHive's standard "Request to add KYC" email is sent. Add one in your company's custom notifications with email method `notify_kyc_required`.

**What happens when I send the ad-hoc KYC notification?**
The fund's ad-hoc KYC email you picked is sent for the new KYC, to the stakeholder's user and advisor. It needs a commitment, because ad-hoc KYC emails belong to a fund.

**Why are Add the primary email as a user and Send the KYC email off when I open the wizard?**
Both are off by default so that nothing reaches the investor until you choose it. Switch them on in steps 3 and 7 when you want the investor to get a login and the KYC email now.

**What happens when I switch off Send the KYC email?**
Everything is still created, but no email is sent and the KYC stays not sent. Send it later from the stakeholder's **KYC** tab.

**What happens when I add the primary email as a user?**
An approved Stakeholder User is created for the primary email. If that email has no login yet, a new user is created for it, and that user can sign in to fill in the KYC.

**What happens when I add an investor advisor during onboarding?**
The advisor is given access to the commitment's fund and becomes an approved user of the new stakeholder, just like **Add Investor Advisor** on a commitment. If the email has no login, a user and an advisory firm are created with the name and firm you entered.

**What does the investor see after onboarding?**
The stakeholder's user and the advisor receive the KYC email (if sent) and, after signing in, see the blank KYC to complete. With a commitment, the advisor also sees the fund.

### Troubleshooting and edge cases

**Why does onboarding say the KYC email needs someone to send it to?**
A new stakeholder has no users yet, so the email can only go to people the wizard adds. Switch on **Add the primary email as a user** in step 3 or add an advisor in step 6, or switch off **Send the KYC email**.

**Why is the Ad-hoc KYC notification option missing?**
It is shown only when **Add a commitment** is on, because ad-hoc KYC emails belong to a fund. Switch on the commitment in step 5 to see it.

**Why does the wizard say the fund has no ad-hoc KYC notifications?**
The fund has no enabled custom notification for ad-hoc KYC emails. Create one in the fund's custom notifications, or send the KYC required notification instead.

**Why can't I add an investor advisor in the wizard?**
Adding advisors needs the company admin role, and the advisor needs a commitment because they are given access to its fund. Switch on **Add a commitment** in step 5, or ask a company admin to onboard the investor.

**Why didn't the advisor's name fill in when I typed their email?**
Names are filled in only for advisors your company already works with. For anyone else, enter their first name, last name and firm yourself. An advisor who already has a login keeps their existing name.

**Why does onboarding fail with "User has not been setup as an investor advisor"?**
The advisor email belongs to an existing login that is not an investor advisor, for example someone's employee login. Use a different email for the advisor, or onboard without the advisor and fix the user first.

**Why does onboarding fail with "Folio has already been taken"?**
Another commitment in the fund already uses that folio ID. Enter a different folio ID, or leave it blank if the fund assigns folio IDs automatically.

**Why does onboarding fail with a stakeholder name or email already taken?**
Stakeholder names and primary emails must be unique within your company. If the investor already exists, onboard them from their existing stakeholder page instead of the wizard.

## Related Guides

- [Stakeholders](investors_user_guide) — the stakeholder record the wizard creates.
- [Investor Access & Permissions](investor_access_tutorial) — Stakeholder Users and notification topics.
- [Investor KYC](investor_kyc_user_guide) — completing, reviewing and verifying the KYC afterwards.
- [Capital Commitments](capital_commitments_user_guide) — the commitment, folio IDs and commitment adjustments.
- [Investor Advisor](investor_advisor_user_guide) — what an advisor can see and do.
- [Custom Notifications](custom_notifications_user_guide) — setting up a fund's ad-hoc KYC email.
