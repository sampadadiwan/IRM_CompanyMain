# CRM Integrations User Guide (Salesforce, HubSpot, Dynamics 365)

Connect CapHive to your firm's CRM (Salesforce, HubSpot or Dynamics 365) so that each LP's commitment figures appear in the CRM automatically, and so that deals your team marks as won there come back into CapHive for you to review and turn into commitments.

> **Where to find it:** Company menu (house icon, top right) → [**Integrations**](/integration_connections) → **Available systems** tab → **Connect** on the Salesforce, HubSpot or Dynamics 365 card (Dynamics 365 asks for your org URL first). Open a connection from the **Connections** tab to use its **Matches**, **Review**, **Fields**, **Instant sync** and **Activity** tabs. Needs the company admin role, with Integrations and that CRM enabled for your firm.

---

## Table of Contents

1. [What a CRM connection does](#what-a-crm-connection-does)
2. [Before you connect: what your CRM admin sets up](#before-you-connect-what-your-crm-admin-sets-up)
3. [Connecting](#connecting)
4. [Matches: pairing investors with CRM accounts](#matches-pairing-investors-with-crm-accounts)
5. [Figures sent to the CRM](#figures-sent-to-the-crm)
6. [Two-way: edits and deletions made in the CRM](#two-way-edits-and-deletions-made-in-the-crm)
7. [Review: won deals coming into CapHive](#review-won-deals-coming-into-caphive)
8. [Fields: using your own object, match keys and won rule](#fields-using-your-own-object-match-keys-and-won-rule)
9. [Instant sync](#instant-sync)
10. [Emails CapHive sends](#emails-caphive-sends)
11. [Frequently Asked Questions](#frequently-asked-questions)
12. [Related Guides](#related-guides)

---

## What a CRM connection does

| Direction | What happens | When |
|---|---|---|
| CapHive → CRM | For every **matched** investor, one CapHive commitment record per commitment: Fund, Folio, Currency, Committed, Called, Paid, Unfunded (committed minus called), Distributed and a link back to the commitment in CapHive | When a capital call is approved, an investor's payment is received in full, or a distribution is approved; and whenever you click **Send all figures** |
| CRM → CapHive | Won opportunities (HubSpot: won deals) are fetched into the connection's **Review** tab | Every hour, on **Sync now**, and within a minute when **Instant sync** is on |
| CRM → CapHive (check) | The figures CapHive sent are read back; any edited or deleted in the CRM are sent again, and matched accounts deleted or merged in the CRM are unmatched | On every hourly fetch |

CapHive never creates, edits or deletes the CRM's own Accounts, Companies, Contacts, Opportunities or Deals. It only writes the CapHive commitment records (or the object you choose on the **Fields** tab), and nothing is created in CapHive from the CRM until an admin accepts it on the **Review** tab.

The three CRMs work the same way. The words follow each CRM: Salesforce and Dynamics 365 have **Accounts** and **opportunities**; HubSpot has **Companies** and **deals**.

## Before you connect: what your CRM admin sets up

Figures go to a CapHive commitment object that your CRM administrator creates once. Until it exists, CapHive can still match investors and fetch won deals, but sending figures waits, and the **Matches** tab shows **Not installed** next to "CapHive commitment object".

| CRM | What to create | Default names CapHive writes to |
|---|---|---|
| Salesforce | A custom object **CapHive Commitment** with an external id text field marked unique | Object `CapHive_Commitment__c`; CapHive id in `CapHive_Id__c`; `Account__c` (lookup to Account), `Fund__c`, `Folio__c`, `Currency__c`, `Committed__c`, `Called__c`, `Paid__c`, `Unfunded__c`, `Distributed__c`, `CapHive_URL__c` |
| HubSpot | A custom object (needs a HubSpot Enterprise portal) associated with Companies | Object `caphive_commitment`; CapHive id in `caphive_id` (unique values); `fund`, `folio`, `currency`, `committed`, `called`, `paid`, `unfunded`, `distributed`, `caphive_url`. HubSpot links each record to the LP's company by association |
| Dynamics 365 | A custom table with an alternate key on the CapHive id column | Table `cap_commitment`; CapHive id in `cap_caphiveid`; `cap_accountid` (lookup to Account), `cap_fund`, `cap_folio`, `cap_currency`, `cap_committed`, `cap_called`, `cap_paid`, `cap_unfunded`, `cap_distributed`, `cap_caphiveurl` |

If your firm already keeps LP figures in its own object, you don't need these: map your own object on the **Fields** tab instead (see [Fields](#fields-using-your-own-object-match-keys-and-won-rule)).

The person who clicks **Connect** signs in as themselves, so their CRM user needs permission to read Accounts (or Companies) and opportunities (or deals), and to create and edit the CapHive commitment records.

## Connecting

1. Open the Company menu (house icon) → **Integrations**. The **Available systems** tab lists every system.
2. On the CRM's card click **Connect**. For Dynamics 365, first type your org URL, for example `https://yourorg.crm.dynamics.com`, then click **Connect**.
3. Sign in to the CRM and allow access. You come back to the connection's page with "Salesforce connected to …" (or HubSpot / Dynamics 365).
4. On the **Matches** tab, click **Check again** to confirm the CapHive commitment object is **Installed**, then match your investors.

A card showing **Not enabled for your firm** has an **Ask to enable** button, which emails CapHive support. A card showing **Not set up in this region** means CapHive hasn't registered its app with that CRM for your region yet. Connecting is refused while CapHive support is signed in as you: "Connections can't be made while CapHive support is signed in as you."

## Matches: pairing investors with CRM accounts

Only matched investors get figures. Each investor can be matched to one CRM account per connection, and each account to one investor.

- **Suggest matches** looks for one account per unmatched investor, using the match keys on the **Fields** tab (exact name unless you set others). Suggestions show with a tick and the key that found them, for example "18 suggested (16 by tax id, 2 by name)". Nothing is saved until you click **Confirm selected**.
- **Pick Account** (HubSpot: **Pick Company**) on an unmatched row searches the CRM by the name in the box; click the right result to match it.
- **Unmatch** on a matched row stops figures for that investor. Records already sent stay in the CRM.
- **Check again** asks the CRM whether the CapHive commitment object is installed.
- The filter at the top shows **All**, **Matched** or **Unmatched** investors, and the search box finds an investor by name.

## Figures sent to the CRM

Figures are sent for the commitments an event touches: all commitments of the fund when a capital call or distribution is approved, and the investor's commitment when their payment is received in full. Only records whose figures changed since they were last sent are written; the rest are counted as skipped in **Activity**. Amounts are written as plain numbers in the fund's currency, and the currency code goes in its own field.

On the connection page:

| Button | What it does |
|---|---|
| **Send all figures** | Sends every matched investor's commitments now, skipping records whose figures haven't changed |
| **Resend all figures** | After a confirmation, sends every matched record again, even unchanged ones, overwriting anything edited by hand in the CRM. Use it after bulk-editing in the CRM or restoring a CRM sandbox |
| **Sync now** | Fetches won deals now and runs the read-back check, instead of waiting for the hourly fetch |

Which events send figures is set on the connection's **Events** tab: **Capital call approved**, **Investor payment received in full** and **Distribution approved**, all on by default.

## Two-way: edits and deletions made in the CRM

CapHive is the record for the figures it sends; the CRM is the record for its own accounts. On every hourly fetch:

- A CapHive figure someone **edited** in the CRM, or a CapHive record someone **deleted**, is sent again. Activity says how many and which fields, for example "2 edited, 1 deleted in Salesforce, put right (Paid__c)".
- The **Put right edits made in …** switch in the connection's **Attributes** card turns the correction off. Edits are then only counted in Activity.
- A matched account **deleted or merged** in the CRM is unmatched, and the firm's company admins get one email. Match the investor again on the **Matches** tab.

## Review: won deals coming into CapHive

Opportunities marked won in Salesforce or Dynamics 365, and HubSpot deals in the won stage, are fetched into the **Review** tab under **To review**. Each row shows the deal's name, account, amount, close date and owner.

- **Accept** opens a short form: pick an **Existing investor** or leave it on "— New investor —" and enter a **New investor name** and **New investor's email**; choose the **Fund**, check the **Committed amount** and enter a **Folio id**. **Save** creates the investor (if new) and the commitment, using CapHive's usual rules. The commitment is dated today, starts in the first close, and its onboarding is not completed.
- **Dismiss** removes the deal from **To review**. It comes back if its amount or stage changes in the CRM.
- A deal that changes in the CRM after you accepted it shows "Changed in … since you accepted it". CapHive doesn't change the commitment; update it yourself if needed.
- The **Accepted** and **Dismissed** cards list past decisions with who made them and when.

## Fields: using your own object, match keys and won rule

The **Fields** tab has three cards. Changes need a company admin; each **Save** checks every field against the CRM first and lists what's wrong, for example "Paid__c can't be written by CapHive" or "Choose the field CapHive writes its id into (an external id field)".

- **Figures sent to …** — enter your object's API name and click **Load fields**. Pick the field CapHive writes its id into (it must be an external id / unique field), then a field for each figure, or "Not sent". You can also send **Investor name**, **Commitment date**, and up to two **Fixed value** fields. **Save mapping** stores it; **Reset to defaults** goes back to the CapHive commitment object. Records already sent to the old object stay there.
- **Won deals fetched from …** — the object, what marks a deal as won (**Won when this field…** / **…has this value**; Salesforce default `IsWon = true`, HubSpot `dealstage = closedwon`, Dynamics 365 `statecode = 1`) and which fields fill the draft commitment. **Save won deals** stores it.
- **How investors are matched to …** — up to four keys tried in order: **CapHive investor id** (in an account field), **Tax id: PAN, EIN or SSN/TIN** (in an account field; the investor's latest verified KYC is used, written any common way), **Primary email** (a Contact on the account), **Exact name**. **Save match keys** stores them.

## Instant sync

With **Instant sync** on, the CRM tells CapHive when a deal is won and CapHive fetches within a minute instead of waiting for the hourly fetch.

1. On the connection's **Instant sync** tab, click **Turn on**. CapHive shows a **Push address** and a header `X-CapHive-Token: …`. The token is shown once; copy it now.
2. Your CRM admin adds an automation that calls the push address with that header, following the steps listed on the tab (a Salesforce Flow with an HTTP callout, a HubSpot workflow with **Send a webhook**, or a Power Automate flow for Dynamics 365).
3. **New token** replaces the token at once (the old one stops working); **Turn off** removes it.

The tab shows when it was turned on, by whom, how many pushes arrived and the last one. The hourly fetch keeps running either way. Only your firm's own company admin can turn it on, not CapHive support signed in as you.

## Emails CapHive sends

All go to the firm's active company admins, with a link to the connection.

| Email | When |
|---|---|
| "N won deals (or opportunities) to review in …" | A fetch adds deals to **To review** |
| "N … Accounts (HubSpot: Companies) to match again" | Matched accounts were deleted or merged in the CRM |
| "Action required: reconnect …'s … connection" | The CRM refused CapHive's access (for example the signed-in user was deactivated or the app removed) |
| "…'s … connection is failing" | Nothing has worked for 24 hours |

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I connect Salesforce, HubSpot or Dynamics 365 to CapHive?**
Open the Company menu (house icon, top right) → [**Integrations**](/integration_connections), stay on the **Available systems** tab and click **Connect** on the CRM's card. For Dynamics 365, type your org URL (like `https://yourorg.crm.dynamics.com`) in the box on the card first. You sign in to the CRM and come back to the new connection's page.

**Why don't I see Integrations in the Company menu?**
The menu item shows only to company admins of a firm that has Integrations (or market data feeds) switched on by CapHive. If you are a company admin and still don't see it, ask CapHive support to enable Integrations for your firm. Other roles never see it.

**Why does the CRM card say "Not enabled for your firm"?**
CapHive switches each integration on per firm. Click **Ask to enable** on the card and CapHive support gets an email from you; the card then shows who asked and when. Until it is enabled you can't make a real connection.

**Why does the CRM card say "Not set up in this region" or "Coming soon"?**
"Not set up in this region" means CapHive hasn't registered its app with that CRM for the region your firm's CapHive runs in, so a real sign-in isn't possible yet; contact CapHive support. "Coming soon" means the connector isn't available yet.

**Where are the Matches, Review and Fields tabs?**
Open the connection from Company menu → **Integrations** → **Connections** tab → **Actions** → **Open** (or click its name). The CRM tabs are **Events**, **Matches**, **Review**, **Fields**, **Instant sync** and **Activity**.

**Who can use a CRM connection in CapHive?**
Only company admins of your firm, with Integrations and that CRM enabled. Everyone with that role can view and change the connection, matches, field mapping and review list. Investors and other employees never see it.

### Creating, updating and managing CRM connections

**How do I match investors (stakeholders) to Salesforce Accounts or HubSpot Companies in bulk?**
On the connection's **Matches** tab click **Suggest matches**. CapHive proposes one account per unmatched investor using your match keys and shows each with a tick and the key that found it. Untick any that are wrong and click **Confirm selected**; nothing is saved before that.

**How do I match one investor to a CRM account by hand?**
On the **Matches** tab, find the investor (filter **Unmatched** or search by name), edit the name in the box on its row if needed and click **Pick Account** (HubSpot: **Pick Company**). Click the right result from the CRM to match it.

**How do I unmatch an investor from their CRM account?**
On the **Matches** tab, click **Unmatch** on the investor's row. No further figures are sent for them; the records already in the CRM stay there. Match them again any time.

**How do I send all LP figures to the CRM now?**
Click **Send all figures** on the connection page. Every matched investor's commitments are checked and only records whose figures changed are written; Activity shows how many were written, skipped and not matched.

**How do I resend every record, even unchanged ones?**
Click **Resend all figures** on the connection page and confirm with **Resend all**. Every matched record is written again, overwriting hand edits in the CRM. It uses more CRM API calls, so use it only after bulk edits or a sandbox restore.

**How do I accept a won deal or opportunity into CapHive as a commitment?**
On the **Review** tab click **Accept** on the deal. Pick an existing investor or enter a new investor's name and email, choose the fund, check the committed amount, enter a folio id and click **Save**. The investor (if new) and the commitment are created together.

**How do I dismiss a won deal I don't want in CapHive?**
Click **Dismiss** on its row on the **Review** tab. It moves to **Dismissed** with your name and the date. It returns to **To review** only if its amount or stage changes in the CRM.

**How do I send figures to our own Salesforce object instead of the CapHive commitment object?**
On the **Fields** tab, type your object's API name and click **Load fields**. Choose the external id field CapHive writes its id into and a field for each figure, then **Save mapping**. CapHive checks the fields first and lists anything wrong.

**How do I change how investors are matched, for example by PAN or tax id?**
On the **Fields** tab, under **How investors are matched to …**, choose up to four keys in order, such as **Tax id: PAN, EIN or SSN/TIN** with the account field that holds it, then **Exact name**. Click **Save match keys**. **Suggest matches** then uses them.

**How do I change what counts as a won deal?**
On the **Fields** tab, in **Won deals fetched from …**, set the object, the field in **Won when this field…** and its value in **…has this value** (for example `StageName` = `Signed`), and the fields that fill the draft commitment. Click **Save won deals**.

**How do I go back to CapHive's default fields?**
Click **Reset to defaults** on the **Fields** tab (there is one for figures sent and one for won deals). Records already sent to your own object stay there; new sends go to the CapHive commitment object.

**How do I turn on Instant sync?**
On the **Instant sync** tab click **Turn on**, copy the push address and the `X-CapHive-Token` header (the token is shown once), and give them to your CRM admin, who adds the automation described on the tab. Click **New token** if the token is lost.

**How do I stop CapHive correcting edits made in the CRM?**
Switch off **Put right edits made in …** in the connection's **Attributes** card. Edited or deleted CapHive records are then only counted in Activity, not sent again.

**How do I pause or disconnect a CRM connection?**
Use the **Actions** menu on the connection page → **Pause** (and later **Resume**), or click **Disconnect** and confirm. See [Integrations](integrations_user_guide) for what each does.

### Why use CRM integrations

**Why connect our CRM to CapHive?**
Your relationship team sees each LP's committed, called, paid, unfunded and distributed amounts on the account they already use, without exports or re-keying, and the figures stay current after every call, payment and distribution. Won deals also come back to CapHive so commitments don't have to be typed twice.

**Why match investors to accounts instead of matching automatically?**
Names and emails are often ambiguous, and a wrong match would put one LP's figures on another's account. CapHive suggests matches only when exactly one account answers, and you confirm each one.

**Why use the tax id (PAN) as a match key?**
Investor names differ between systems ("ABC Pvt Ltd" vs "ABC Private Limited"), but a tax id doesn't. CapHive reads the PAN (or EIN, SSN/TIN) from the investor's latest verified KYC and finds it in the account field you name, however it is written there.

**Why does CapHive overwrite a figure someone changed in the CRM?**
CapHive is the record for the figures it sends, so a hand edit in the CRM would leave the CRM wrong. Change the figure in CapHive instead, or switch off **Put right edits made in …** on the connection.

**Why use Instant sync?**
Without it, a deal won in the CRM reaches **Review** within the hour. With it, the CRM tells CapHive at once and the deal arrives within a minute, useful at a close when the team is waiting.

### What happens when I …

**What happens when a capital call is approved and we have a CRM connection?**
CapHive works out the figures for every commitment in that fund and writes the ones that changed to the CRM, for matched investors only. The result is an entry in the connection's **Activity** with counts written, skipped and not matched. No one is notified.

**What happens when I accept a won deal?**
CapHive creates the investor (if you chose a new one) and a commitment to the chosen fund in one step, dated today, in the first close, with onboarding not completed and a note "Accepted from …". The deal is linked to the commitment and the account to the investor. If anything is refused, nothing is created.

**What happens when a deal I accepted changes in the CRM?**
The row shows "Changed in … since you accepted it". CapHive doesn't change the commitment it created; update it yourself if the change matters.

**What happens when someone deletes or merges a matched account in the CRM?**
On the next hourly fetch the investor is unmatched so their figures stop failing, and the firm's company admins get one email "N … to match again". Match them again on the **Matches** tab and click **Send all figures**.

**What happens when someone deletes a CapHive commitment record in the CRM?**
On the next hourly fetch CapHive sends it again as a new record, unless **Put right edits made in …** is switched off; then the deletion is only counted in Activity.

**What happens when I disconnect a CRM?**
CapHive stops all syncing and deletes the access it stored. The records it wrote stay in the CRM as your data, and the connection's Activity history is kept. Connecting again later starts a new connection.

**What happens when I change the object on the Fields tab?**
New sends go to the new object, starting afresh. Records already sent to the old object stay there, untouched, and CapHive no longer updates them.

**Who is notified when won deals arrive?**
The firm's active company admins get an email "N won deals to review in …" (Salesforce and Dynamics 365: opportunities) each time a fetch adds deals to **To review**, with a link to the **Review** tab.

### Troubleshooting and edge cases

**Why does the Matches tab say the CapHive commitment object is "Not installed"?**
CapHive couldn't find the object in the CRM. Ask your CRM admin to create it (see [what your CRM admin sets up](#before-you-connect-what-your-crm-admin-sets-up)), or map your own object on the **Fields** tab, then click **Check again**. Matching and won deals work meanwhile; sending figures waits.

**Why are an investor's figures not in the CRM?**
Usually the investor isn't matched: check the **Matches** tab. Otherwise their account may have been deleted or merged in the CRM (you would have had an email), or the connection is paused, needs reconnecting, or isn't enabled for your firm. Activity shows "N not matched" and any failure.

**Why did Suggest matches suggest nothing for some investors?**
An investor is suggested only when its key value is its own (no other investor shares it) and exactly one account answers. Investors without a value for a key (for example no verified KYC for tax id) skip that key. Use **Pick Account** for the rest.

**Why does Confirm say an account is already matched to another investor?**
Each account can be matched to one investor per connection. Unmatch the other investor first if the match is wrong.

**Why does Save on the Fields tab say "Not saved"?**
CapHive checked your fields against the CRM and one doesn't fit, for example a text field for an amount, a field CapHive can't write, a field used twice, or no external id field chosen. The list under **Not saved** says which; fix it in the mapping or ask your CRM admin to change the field.

**Why can't I accept a deal?**
The **Accept** form lists the reason: no fund picked, no committed amount, a missing email for a new investor, a folio id already used in that fund, or no permission to add investors or commitments to that fund. Fix it and click **Save** again.

**Why did a won deal not appear on the Review tab?**
Deals arrive on the next hourly fetch; click **Sync now** to fetch at once. Check the won rule on the **Fields** tab matches how your team marks deals won, and that the connection is connected. Salesforce fetches are skipped while the org has less than 10% of its daily API limit left.

**Why does the connection say "Needs reconnecting"?**
The CRM refused CapHive's access, for example the user who connected was deactivated or lost permissions, or the app was removed. Click **Reconnect** and sign in again. HubSpot and Dynamics 365 require the same portal or org; a different one must be a new connection.

**Why does a push to the Instant sync address answer 409?**
The connection can't fetch right now: it is paused, needs reconnecting, or Integrations or this CRM is switched off for your firm. Fix that and pushes work again.

**What happens if the Instant sync token leaks?**
Someone could make CapHive fetch more often (at most about once a minute) and nothing else: what is pushed is never read. Click **New token** on the **Instant sync** tab and update the CRM automation.

**Why does Disconnect not remove CapHive from Dynamics 365?**
CapHive deletes the access it stored, but Dynamics 365 has no way for CapHive to withdraw it remotely. To be thorough, your Microsoft admin can remove CapHive's app in your Microsoft Entra admin centre.

---

## Related Guides

- [Integrations](integrations_user_guide) — the Integrations page, connection health, Activity, pause and disconnect.
- [Messaging integrations](messaging_integrations_user_guide) — Slack, Teams and webhook alerts for the same events.
- [Capital Commitments](../capital_commitments_user_guide) — the commitments whose figures are sent, and the ones created from won deals.
- [Investors](../investors_user_guide) — the investors (stakeholders) matched to CRM accounts.
- [Investor KYC](../investor_kyc_user_guide) — the verified KYC whose PAN or tax id is used as a match key.
- [Capital Calls](../capital_calls_user_guide) — approving a call sends updated figures.
- [Capital Distributions](../capital_distributions_user_guide) — approving a distribution sends updated figures.
- [LP CRM](../lp_crm_user_guide) — CapHive's own CRM for investor relationships.
