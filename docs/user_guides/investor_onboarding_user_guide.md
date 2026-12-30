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
| 4. KYC | Type (Individual / Non Individual), **KYC Form** (Default, or your other KYC forms such as GIFT or Mauritius) and, optionally, **PAN / Tax ID** and **Investor Signatory Emails** | Always (Tax ID and signatory emails optional) |
| 5. Commitment | Fund, commitment date, amount (0 by default), folio ID, fund close, unit type and, optionally, **Commitment Template** and **Generate this document now** | Switch **Add a commitment** |
| 6. Investor Advisor | Advisor email, first name, last name, advisor firm | Switch **Add an investor advisor**; needs a commitment |
| 7. Send KYC Notification | **KYC required notification** (and which of your KYC required emails) or **Ad-hoc KYC notification** | Switch **Send the KYC email** (off by default) |

### All or nothing

Everything is saved together. If any part cannot be saved (for example the folio ID is already used in the fund), **nothing** is created: no stakeholder, user, KYC, commitment or advisor. The wizard shows what to fix at the top of the form. The KYC email is sent only after everything has been saved.

### What gets created

- **Stakeholder**: the same record as **New Stakeholder** creates, with its investor entity.
- **Stakeholder User**: an approved user for the primary email, with email notifications on.
- **KYC**: a blank Individual or Non Individual KYC in the KYC form you picked, for the stakeholder to complete, with the Tax ID and the investor signatory emails if you entered them.
- **Commitment**: a commitment in the fund, linked to the new KYC, with the same investor signatory emails and the commitment template you picked. The amount defaults to 0; change it later with a Commitment Adjustment.
- **Investor advisor**: the same as **Add Investor Advisor** on a commitment. The advisor gets access to the fund and becomes an approved user of the stakeholder.
- **KYC email**: sent to the new user and the advisor.

## Who signs, and which agreement they get

Two optional fields let you settle, at onboarding, **who signs for the investor** and **which commitment agreement they sign**: **Investor Signatory Emails** (step 4) and **Commitment Template** (step 5). Both are also columns of the Excel import.

### Why

A fund often has more than one commitment agreement, uploaded on the fund as Commitment Templates, for example **Class A Agreement** and **Class B Agreement**, and each investor must sign only one of them. Without a template chosen per investor, picking **Class A Agreement** from the fund's **Generate** menu makes it for *every* folio, so Class B investors get the wrong agreement and someone has to delete it by hand. And unless someone typed in each investor's signatories separately, the generated agreement has no investor signatory to send it to for eSign.

### What happens, step by step

Example: Meridian Family Office must sign **Class B Agreement**, signed by Ravi and the CFO.

1. **Onboarding.** In the wizard (or the import row) enter **Investor Signatory Emails** `ravi@meridian.com, cfo@meridian.com` and pick **Commitment Template** **Class B Agreement**.
2. **Saving.** The signatory emails are saved on Meridian's KYC and copied to the commitment. **Class B Agreement** is saved on the commitment, because commitment templates belong to the fund the commitment is in. A template the fund does not have, or an invalid email, is refused and nothing is saved.
3. **KYC.** Meridian fills in and you verify the KYC, as before. Nothing new happens here.
4. **Generating.** On the fund's **Commitments** tab, **Generate → Class B Agreement** makes the agreement for Meridian. **Generate → Class A Agreement** now *skips* Meridian, because Meridian was given Class B, and the run ends with a warning naming the skipped folios, for example *Skipped Class A Agreement for 1 folio given a different commitment template at onboarding: Meridian Family Office - F-001 (Class B Agreement)*. The skip is intended, so it is not counted as an error and no error email is sent. On Meridian's own commitment page, **Generate All Documents** makes only Class B.
5. **eSign.** The Class B agreement is sent for signature to Ravi and the CFO, because their emails are the commitment's investor signatory emails.

### What changes, and what does not

| | Before | Now |
|---|---|---|
| Commitment with a template chosen at onboarding | Every template run gave it every agreement | Only its chosen template is generated for it; runs of other templates skip it and say so in an end-of-run warning |
| Commitment with no template chosen (all existing commitments) | Every template | Every template. **Nothing changes** |
| **Generate <template name>** picked on that one commitment's page | Generated | Still generated: choosing a template by hand on the commitment wins over the onboarding choice |
| Investor signatory emails | Entered separately on the KYC or commitment | Can be entered at onboarding; saved on both |

The chosen template is not shown on the commitment page unless your company adds a commitment custom field named `commitment_template` via Company menu → [**Customize Forms**](/form_types). With that field, you can see and change the choice, or clear it so the commitment gets every template again.

## Generating the agreement at onboarding

Switch on **Generate this document now** in step 5 (shown under **Commitment Template** when the fund has commitment templates), or put **Yes** in the import's **Generate Document** column, to generate the chosen commitment template for the new commitment straight away instead of waiting for someone to click **Generate**. Only commitment documents are generated this way, never KYC documents.

| The template's **Generate only when KYC is verified** | What happens after **Onboard** (or the row is imported) |
|---|---|
| Off | The document is generated in the background and appears on the commitment's **Documents** tab; you get the usual "Document generated" alert |
| On (the default for every template) | Nothing is generated, because the new KYC is not verified yet. Everything else is still saved. The wizard shows an amber warning; the import marks the row **Success with warnings** and the upload's status lists the stakeholders |

The document is filled from what is known at onboarding: the commitment (amount usually 0) and a blank KYC, so fields such as address, PAN and bank details are empty. Generate it again once the KYC is complete; the new copy replaces the earlier unsigned one. **Generate Document** needs a **Commitment Template**; without one the row (or the form) is refused and nothing is saved.

## Onboarding many stakeholders from Excel

**Import from Excel** (top right of the wizard) does what the wizard does for a whole spreadsheet: **one row onboards one stakeholder**, or adds a KYC and commitment to one you already have, with its user, blank KYC, commitment, investor advisor and KYC email, using the same rules as the form. Download the sample from the upload screen; its columns follow the wizard's steps.

| Columns | Wizard step | Needed? |
|---|---|---|
| Stakeholder Name, Primary Email, Category, Tags, Import Ref | 2. Stakeholder | Name, email and category. **Import Ref** is optional and not in the sample: add the column yourself to give a stakeholder you already have another KYC or commitment |
| Add User, First Name, Last Name, Email, Country Code, Phone, Notification Topics | 3. User | Only for a user |
| Kyc Type, Form Tag, Pan/Tax Id, Investor Signatory Emails | 4. KYC | Optional (Individual, your Default KYC form — or the only one, no Tax ID, no signatories) |
| Add Commitment, Fund, Commitment Date, Committed Amount, Unit Type, Fund Close, Folio Id, Commitment Template, Generate Document | 5. Commitment | Only for a commitment (Commitment Template and Generate Document optional) |
| Add Advisor, Advisor Email, Advisor First Name, Advisor Last Name, Advisor Firm, Advisor Notification Topics | 6. Investor Advisor | Only for an advisor (needs a commitment) |
| Send Kyc Email, Kyc Email Template | 7. Send KYC Notification | Optional |

- A section is switched on by its **Add ...** column, or simply by filling in any of its columns.
- Dates are read in your locale's format, the same as on your screens: `dd/mm/yyyy` for English, `mm/dd/yyyy` for US English. `yyyy-mm-dd` is accepted in any locale.
- **Investor Signatory Emails** are comma separated. **Commitment Template** is the template's name as it appears on the fund (upper or lower case does not matter). To give one investor several agreements, put several names separated by commas, for example `PPM, Consent`: with **Generate Document** = Yes each is generated as its own document, and only the templates whose own setting sends them for eSign (for example the consent) go out for signature. One unknown name refuses the whole row; see [Who signs, and which agreement they get](#who-signs-and-which-agreement-they-get).
- **Pan/Tax Id** has the same heading as the KYC import, so one column of your sheet works for both. Any tax id (PAN, EIN, SSN/TIN) up to 15 characters is accepted; a number-formatted cell such as an SSN without dashes is read as typed. A Tax ID already on another stakeholder's KYC is not refused.
- **Generate Document** = Yes generates the row's **Commitment Template** for the new commitment as soon as the row is imported; see [Generating the agreement at onboarding](#generating-the-agreement-at-onboarding). A **No** in this column does not switch the commitment on.
- **Notification Topics** and **Advisor Notification Topics** say which emails the user and the advisor get, comma separated, for example `Commitment` for only the commitment agreement and commitment notices. Blank means every topic. They are the same **Notification Topics** as on the stakeholder's **Users** tab. An unknown topic, such as a typo, refuses the row. The wizard has the same two boxes, on the User and Investor Advisor steps.
- Funds, KYC forms, advisor firms and KYC emails are entered by **name**, not id. If an advisor firm with the name in **Advisor Firm** is already on CapHive, the advisor joins it, even if another company added it. Otherwise a new firm is created. The spelling must match: `Nair Advisory` and `Nair Advisory LLP` are two firms. An advisor who already has a login stays in their current firm.
- **Several advisors:** put their emails in **Advisor Email**, separated by commas, for example `priya@nair.com, raj@nair.com`. Each must already have a login as an investor advisor; they can be from different firms. The advisor name and firm columns are then ignored, and no login or firm is created. **Advisor Notification Topics** apply to all of them. If any one cannot be added, the whole row is not imported and the message names the email. An advisor firm's own company admin can create its logins in bulk with **Upload** on the **Users** page.
- Each row is all or nothing, like the wizard. A row with a problem is reported in the results file with the wizard's own message, nothing of it is saved, and the other rows still import.
- **Stakeholder Name** and **Primary Email** are only for the stakeholder. The user who gets access is the one in **First Name**, **Last Name** and **Email**. All three are needed for a user, and **Email** can be the same as **Primary Email**.
- **Several KYCs or commitments for one stakeholder:** repeat the same **Stakeholder Name** and **Primary Email** on each row, with a different **Import Ref** (your own reference, for example `SHARMA-2`) and a different **Folio Id**. This also works for a stakeholder you already have:

  | Name | Primary email | Import Ref | What happens |
  |---|---|---|---|
  | Any | Any | Already imported | The row is skipped as a duplicate |
  | New | New | New or blank | The stakeholder is created |
  | Yours | The same stakeholder's | New | A new KYC, and a commitment if given, are added to that stakeholder |
  | Yours | The same stakeholder's | Blank | The row is skipped as a duplicate |
  | Yours | Any other | New or blank | The row is refused |
  | New | Another stakeholder's | New or blank | The row is refused |

  The stakeholder's category and tags are not changed, and a user or advisor who is already on it is kept. Rows that add to a stakeholder show **Success with warnings** in the results file. An outside advisor's sheet cannot add to a stakeholder that already exists.
- **The same sheet can be uploaded again**, for example after fixing the rows that failed. Rows already imported are marked **Skipped** in the results file, with the reason, and nothing is created or changed for them. The upload's **Status** says how many rows were imported, skipped and failed; **Successfully Imported** counts the skipped rows too.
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

**How do I record the investor's Tax ID (PAN, EIN or SSN) when onboarding?**
In step 4 type it in **PAN / Tax ID** (shown as **Tax ID** on US sites), or fill the **Pan/Tax Id** column of the import. It is optional, takes any tax id up to 15 characters, and is saved on the new KYC in upper case with spaces trimmed. Leave it blank and the investor enters it on the KYC instead.

**How do I set who signs for the investor (investor signatory emails) when onboarding?**
In step 4 enter the emails in **Investor Signatory Emails**, comma separated, or fill the **Investor Signatory Emails** column of the import. They are saved on the KYC and copied to the commitment, so the commitment's generated documents go to these people for eSign. The field is optional.

**How do I choose which commitment agreement (commitment template) an investor gets?**
In step 5, after picking the fund, choose one of the fund's templates in **Commitment Template**, or put the template's name in the import's **Commitment Template** column. Leave it on **All of the fund's templates** for the usual behaviour. The field shows only when the fund has commitment templates.

**Can one investor get more than one commitment agreement from the import?**
Yes. In the **Commitment Template** column list the templates separated by commas, for example `PPM, Consent`. Each one is saved on the commitment and, with **Generate Document** = Yes, generated as a separate document; a later fund-wide **Generate** also makes only those templates for that investor. Which of them is sent for eSign is decided by each template's own eSign setting, not by the import. If any name is not a template of the fund the row is refused and nothing is saved; if one of them generates only for verified KYCs, that one is skipped with a warning and the others are still generated.

**How do I generate the commitment agreement as soon as I onboard an investor?**
In step 5 pick the **Commitment Template** and switch on **Generate this document now**, or in the import set **Commitment Template** and put **Yes** in **Generate Document**. The document is generated for the new commitment right after it is saved, as long as the template's **Generate only when KYC is verified** setting is switched off.

**Can I change the stakeholder, KYC or commitment after onboarding?**
Yes. Everything the wizard creates is an ordinary stakeholder, Stakeholder User, KYC, commitment and advisor, so edit each one from its own screen. The wizard itself is only for creating.

**Can I onboard an existing stakeholder with the wizard?**
No. The wizard always creates a new stakeholder, and the stakeholder name must be new. For an existing stakeholder, use the stakeholder's **Investment Details → KYC** tab (**New KYC → Send KYC to Stakeholder**) and the fund's **New Commitment** instead.

### Why use Onboard Stakeholder

**Why use the Onboard Stakeholder wizard instead of the separate screens?**
It replaces five or six screens with one form, and it saves everything together, so a mistake never leaves a half-onboarded investor (for example a stakeholder with no KYC, or a KYC not linked to the commitment). The KYC email goes out only once everything is in place.

**Why does the wizard link the KYC to the commitment?**
A commitment's KYC is what the fund's KYC lists, ad-hoc KYC emails and commitment documents use. Linking it at onboarding means the investor's KYC shows under the fund straight away.

**Why choose a commitment template for each investor at onboarding?**
When a fund has several commitment agreements (for example Class A and Class B), each investor should get only theirs. Choosing it at onboarding means generating the fund's agreements later gives each investor the right one, instead of every investor getting every agreement and the wrong ones being deleted by hand.

**Why enter the investor's Tax ID (PAN) at onboarding?**
It is saved on the KYC straight away, so the investor finds it already filled in, your team can search KYCs by it, and a Tax ID already on another stakeholder's KYC is flagged while you type, which catches an investor who is already in your firm under another name.

**Why generate the commitment document at onboarding?**
For documents the investor should get before their KYC is done, such as a PPM or an agreement that needs no KYC details, it saves someone going to the fund's **Generate** menu after every onboarding. For an agreement filled from the KYC, wait until the KYC is verified instead, so the document has the investor's details.

**Why enter investor signatory emails at onboarding?**
The generated commitment agreement is sent for eSign to the commitment's investor signatory emails. Entering them at onboarding puts them on the KYC and the commitment in one go, so the agreement can go out for signature as soon as it is generated.

### What happens when I …

**How do I onboard many stakeholders at once?**
On the wizard, click **Import from Excel**, download the sample, fill one row per stakeholder and upload it. Each row is onboarded as if you had gone through the wizard, and the upload screen shows how many rows succeeded and failed.

**What is the difference between Email and Primary Email in the onboarding import?**
**Primary Email** belongs to the stakeholder (the investor's organisation). **Email**, with **First Name** and **Last Name**, is the person who gets the login and the emails. They can be the same address. If you fill only **Primary Email**, the stakeholder is created but nobody can log in.

**How do I give one stakeholder several KYCs or commitments in the onboarding import?**
Use one row for each, with the same **Stakeholder Name** and **Primary Email**, a different **Import Ref** such as `SHARMA-1` and `SHARMA-2`, and a different **Folio Id**. The first row creates the stakeholder; the others add a KYC and commitment to it. See [Onboarding many stakeholders from Excel](#onboarding-many-stakeholders-from-excel).

**How do I add several advisors on one row of the onboarding import?**
Put their emails in **Advisor Email**, separated by commas. Each must already have an investor advisor login, and they can be from different firms. If one of them can't be added, the whole row is refused and the message names that email.

**Can an outside advisor onboard investors into my fund?**
Yes, if you give them Onboard on that fund: fund → **Actions → Stakeholders → Onboarding Partners** → **Give Onboard**. They then use the same wizard or sheet from **Onboard LPs** in their own sidebar, and see only the LPs they advise. See the [Investor Advisor guide](investor_advisor_user_guide#letting-an-advisor-onboard-lps-into-your-fund).

**Why did one row of my onboarding import fail while the others worked?**
Every row is saved on its own, all or nothing. The results file shows the reason for the failed row in the wizard's own words (for example "Fund 'X' not found" or "Stakeholder name is already the name of a stakeholder in your firm"). Nothing from that row was saved, so fix it and upload just the failed rows.

**Why does the import reject my file with "Column(s) not recognised"?**
The import has fixed columns and, unlike other imports, no custom-field columns, so a misspelled or extra heading is refused up front rather than ignored. Compare your headings with the sample. The only column not in the sample is the optional `Import Ref`.

**Can I use the import to update or add a commitment to a stakeholder I already have?**
You can add a new KYC and commitment: enter the stakeholder's exact **Stakeholder Name** and **Primary Email** on the row, and an **Import Ref** you have not used before. Without an Import Ref the row is skipped. If only the name or only the email matches, the row is refused. The import never changes the stakeholder's own details; use the Stakeholder import for that. To add a commitment on a KYC they already have, use the Capital Commitment import.

**What happens if I upload the same onboarding sheet twice?**
Nothing is duplicated. A row is skipped when its **Import Ref** was already imported in your company, or when it has none and the stakeholder already exists. A skipped row changes nothing, even if you edited its other cells. An outside advisor's rows without an Import Ref are refused instead of skipped.

**How do I add the Import Ref column?**
Add a column with the heading `Import Ref` anywhere in the first sheet, and type your own reference in each row that needs one. Upper and lower case are the same: `sharma-2` and `SHARMA-2` are one reference. References are shared by everyone who onboards into your company, including outside advisors, so prefer `SHARMA-2` to `2`.

**Why was my onboarding row skipped?**
The results file gives the reason. If the **Import Ref** was already imported, use a new one for a genuinely new row. If the stakeholder already exists, add an **Import Ref** to the row to give them another KYC or commitment.

**Can I use an Import Ref again?**
Yes, once the KYC it was imported on is deleted, on its own or with **Delete Imported Data**. A row that failed never used up its Import Ref, so fix the row and upload it again with the same one.

**What happens when I delete the imported data of an onboarding import?**
Everything that upload created is removed: the stakeholders, their users, KYCs, commitments and investor advisor grants. An advisor who already existed before the upload is not removed, nor is a stakeholder the upload only added to. Deleting the upload that **created** a stakeholder also removes the KYCs and commitments added to it later.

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
Everything is still created, but no email is sent and the KYC stays not sent. Send it later from the KYC's page, with **KYC Actions → Send KYC Required Notification**.

**What happens when I add the primary email as a user?**
An approved Stakeholder User is created for the primary email. If that email has no login yet, a new user is created for it, and that user can sign in to fill in the KYC.

**What happens when I add an investor advisor during onboarding?**
The advisor is given access to the commitment's fund and becomes an approved user of the new stakeholder, just like **Add Investor Advisor** on a commitment. If the email has no login, a user and an advisory firm are created with the name and firm you entered.

**What happens when I generate commitment documents for an investor who was given a commitment template?**
Only that template is generated for them. On the fund's **Commitments** tab, **Generate** with any other template skips this investor and ends with a warning listing the skipped folios and the template each was given; on their commitment page, **Generate All Documents** makes only their template. Picking another template by hand with **Generate <template name>** on their commitment page still generates it, because a choice made on the commitment itself wins.

**What happens to investors onboarded without a commitment template?**
Nothing changes for them: generating any of the fund's templates makes it for them, as before. The same is true of every commitment that existed before this field was added.

**Where do the investor signatory emails go after onboarding?**
They are saved on the stakeholder's new KYC and copied to the new commitment. Later changes to the KYC's emails do not reach the commitment, so edit the commitment's **Investor Signatory Emails** too and regenerate the document if the signatories change.

**What happens when the Tax ID I enter is already on another stakeholder's KYC?**
Step 4 shows a warning under the field, naming that stakeholder with a link to their KYC when you are allowed to open it. It is only a warning: **Next** and **Onboard** still work, because one person can rightly hold through two stakeholders. Check the link first, and if it is the same investor, onboard them from their existing stakeholder instead.

**What happens to PAN verification when I enter a Tax ID at onboarding?**
If your company has PAN verification switched on, the check runs as soon as the KYC is saved, the same as when the Tax ID is typed on the KYC screen. As the investor has not uploaded their PAN card yet, the KYC shows "No PAN card uploaded" and the warning "PAN verification failed". The check runs again when the KYC is saved with a changed Tax ID, name or date of birth.

**What happens when I switch on Generate this document now (or set Generate Document to Yes)?**
After everything is saved, the chosen commitment template is generated for the new commitment in the background, the same as **Generate <template name>** on the commitment page, and you get a "Document generated" alert. If the template generates only for verified KYCs, nothing is generated and a warning says so; the stakeholder, KYC and commitment are still created.

**What happens to a document generated at onboarding when the KYC is completed later?**
Nothing automatically: it keeps the blank KYC details it was generated with. Generate the template again from the commitment page or the fund's **Generate** menu once the KYC is verified; the new copy replaces the earlier one unless that one was already signed.

**What does the investor see after onboarding?**
The stakeholder's user and the advisor receive the KYC email (if sent) and, after signing in, see the blank KYC to complete, with the Tax ID already filled in if you entered one (they can correct it). With a commitment, the advisor also sees the fund.

### Troubleshooting and edge cases

**How do I make only the investor, not the advisor, receive the commitment agreement?**
Set the user's **Notification Topics** to `Commitment` (in the wizard's User step, or the **Notification Topics** column) and give the advisor topics without it, for example `KYC` in **Advisor Notification Topics**. Commitment documents and per-commitment fund notices go only to contacts with no topics or with `Commitment` in their topics, so the advisor is left out. Leaving a box blank means that person gets every email.

**Why was my onboarding row refused with "Unknown notification topic"?**
A **Notification Topics** or **Advisor Notification Topics** cell names a topic CapHive does not have, usually a typo such as `Comitment`. The row is not saved and the message lists the valid topics. **Why it is refused rather than saved:** a person with any topic set gets only those topics, so a misspelt one would stop every email to them without anyone noticing.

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

**Why did generating a commitment agreement skip one of my investors?**
That investor was given a different commitment template at onboarding, so only that template is generated for them. The warning at the end of the run, "Skipped … given a different commitment template at onboarding", lists each skipped folio with its template (the first 10, then a count). Generate their template instead, or use **Generate <template name>** on their commitment page to make this one anyway. A firm with a `commitment_template` commitment custom field can see or clear the choice on the commitment.

**Why does onboarding say the commitment template is not a commitment template of the fund?**
The name doesn't match any template tagged **Commitment Template** on that fund. Check the spelling against the fund's templates (upper or lower case does not matter), or leave it blank to use all of them. Without a commitment the template is ignored, like the other commitment fields.

**Why was the commitment document not generated although I asked for it at onboarding?**
The template has **Generate only when KYC is verified** switched on (the default), and a just-onboarded KYC is never verified. Generate it once the KYC is verified, or, for a document that needs no KYC details, edit the template on the fund's **Documents** tab and switch that setting off before onboarding.

**Why does onboarding say the commitment template is needed to generate the document?**
**Generate this document now** (or **Generate Document** = Yes) generates the chosen **Commitment Template**, so one must be picked. Pick the template, or switch generation off; nothing is saved until you do.

**Why does onboarding say the PAN / Tax ID is too long?**
The KYC holds a Tax ID of at most 15 characters, so a longer one is refused and nothing is saved. Check for an extra character or a value pasted into the wrong field; for an import, fix the row's **Pan/Tax Id** and upload it again.

**Why didn't the wizard warn me about a Tax ID I know is already in the firm?**
The warning compares the Tax ID with every KYC in your company exactly as stored, ignoring upper or lower case and surrounding spaces, so "12-3456789" and "123456789" count as different. The import does not warn at all: a Tax ID already in the firm is simply saved.

**Why does onboarding say the investor signatory emails contain invalid emails?**
One of the comma-separated entries is not an email address, and the message names it. Fix or remove it and click **Onboard** again; for an import, fix the row and upload it again.

## Related Guides

- [Onboarding into a Fund](fund_onboarding_user_guide): the steps from access to a verified KYC, for your team and for advisors.
- [Onboarding Investors](onboarding_user_guide): onboarding into a fund, opportunity, deal or secondary sale, side by side.
- [Stakeholders](investors_user_guide) — the stakeholder record the wizard creates.
- [Investor Access & Permissions](investor_access_tutorial) — Stakeholder Users and notification topics.
- [Investor KYC](investor_kyc_user_guide) — completing, reviewing and verifying the KYC afterwards.
- [Capital Commitments](capital_commitments_user_guide) — the commitment, folio IDs, signatory emails, commitment adjustments and generating agreements.
- [Investor Advisor](investor_advisor_user_guide) — what an advisor can see and do.
- [Custom Notifications](custom_notifications_user_guide) — setting up a fund's ad-hoc KYC email.
