# Xero Fund Books Integration

Xero · fund books keeps a fund's own books in CapHive and the fund's Xero organisation in step: each Xero account moves one way only, either from Xero into CapHive or from CapHive to Xero, as monthly totals.

> **Where to find it:** Sidebar → [**Funds → Funds**](/funds) → open the fund → **Actions → Account Entries → Financial Statements**. With the fund ledger on, use the **Xero · fund books** card on the **Ledger** tab (**Overview**). With the ledger off, use the same card on the **Statements** tab. You need the company admin role, and CapHive support must have switched Integrations and **Xero Ledger** on for your firm.

## Contents

1. [How it works](#how-it-works)
2. [Ledger mode and statements mode](#ledger-mode-and-statements-mode)
3. [Before you start](#before-you-start)
4. [Connecting a fund](#connecting-a-fund)
5. [Mapping accounts and choosing a direction](#mapping-accounts-and-choosing-a-direction)
6. [Clearing accounts](#clearing-accounts)
7. [From Xero: journals waiting for approval](#from-xero-journals-waiting-for-approval)
8. [To Xero: manual journals CapHive posts](#to-xero-manual-journals-caphive-posts)
9. [Which months are synced](#which-months-are-synced)
10. [Reconcile](#reconcile)
11. [Frequently Asked Questions](#frequently-asked-questions)
12. [Related Guides](#related-guides)

## How it works

A fund's accountant often keeps some accounts in Xero (audit fees, legal fees, bank charges) while CapHive keeps others (capital called, distributions, fees computed by CapHive). Xero · fund books connects the fund to its Xero organisation and, for each Xero account, you choose which side is the record:

- **From Xero**: Xero is the record. Each closed month's movement comes into CapHive.
- **To Xero**: CapHive is the record. Each closed month's movement is posted to Xero as one manual journal.

An account is never synced both ways. Accounts you don't map are left alone. CapHive never edits or deletes anything in Xero: a later change is posted as a correction.

## Ledger mode and statements mode

The mode is fixed when you connect, from the state of the fund at that moment.

| | **Ledger mode** | **Statements mode** |
|---|---|---|
| When | The fund's ledger is on | The ledger is off, but the fund's Financial Statements are set up |
| Connect from | **Ledger** tab › **Overview** | **Statements** tab |
| You map each Xero account to | A ledger account of the fund | A mapping rule of the fund's statements |
| From Xero arrives as | One ledger journal per closed month, waiting for a second person's approval | Fund-level account entries under the mapping rule, dated the month end |
| To Xero posts | The month's approved ledger movement of each To Xero account | Each To Xero rule's monthly total |

If a fund connected in statements mode later switches its ledger on, nothing syncs and the connection says: "*Fund*'s ledger is on now, and this connection brings Xero in as account entries. Disconnect it and connect Xero again from the Ledger tab to sync ledger journals." A ledger-mode connection syncs nothing while the ledger is off.

## Before you start

- CapHive support has switched on **Integrations** and, under enabled integrations, **Xero Ledger** for your firm. Without it the card says "Xero · fund books isn't enabled for your firm — ask to enable it."
- You are a **company admin**, signed in as yourself (not through CapHive support's sign-in-as).
- **Ledger mode:** the fund ledger is switched on (see the [Fund Ledger guide](../fund_ledger_user_guide)), and it has an account to clear against, for example a liability called "Xero clearing".
- **Statements mode:** Financial Statements are set up for the fund, with mapping rules that send entries to statement accounts (see the [Financial Statements guide](../financial_statements_user_guide)).
- In Xero, an account to balance CapHive's journals against, for example a current liability "899 CapHive clearing".
- A second person to approve: journals that come from Xero are prepared by the admin who connected Xero, so someone else with the **Approver** role approves them.

## Connecting a fund

1. Open the fund → **Actions → Account Entries → Financial Statements**, then the **Ledger** tab (ledger on) or the **Statements** tab (ledger off).
2. On the **Xero · fund books** card, click **Connect Xero**. Sign in to Xero and allow access.
3. If your sign-in can see several organisations, pick the fund's and click **Connect**. You see "Xero · fund books connected to *organisation*". The connection is named "Xero · *fund*".
4. On the connection page, click **Sync now** once. The Xero accounts then appear on the **Mapping** tab.

Once connected, the card shows the organisation, the connection's health, how many accounts are From Xero and To Xero, and an **Open connection** button. On the Statements tab it also shows the **Statements mode** badge.

One Xero organisation can belong to only one fund of your firm: connecting it again shows "That Xero organisation is already connected to Xero · *fund*."

## Mapping accounts and choosing a direction

On the connection's **Mapping** tab, each Xero account has a dropdown. Pick **From Xero → *account*** or **To Xero → *account*** (in statements mode, **From Xero → *rule*** or **To Xero → *rule***), **Ignored**, or **Not mapped**. The cards at the top count **From Xero**, **To Xero**, **Not mapped** and **Ignored** accounts.

- One ledger account (or rule) can't receive from Xero and go to Xero on the same connection. Trying shows "*account* already receives from Xero on this connection" or "… already goes to Xero on this connection".
- In statements mode, several Xero accounts can feed one rule From Xero: their amounts are added.
- In statements mode, if the fund has no mapping rules that send entries to a statement account yet, the tab says so and links to **Add rules**.
- New accounts created in Xero arrive as **Not mapped** and nothing moves for them until you map them.
- **Copy mapping from…** fills Not mapped accounts from another fund's Xero connection in the same mode. Ledger accounts are paired by name (rules by entry type and name); anything with no counterpart is listed under "Not copied". The clearing accounts are copied too when this connection has none.

## Clearing accounts

Every journal must balance, so each month's journal is balanced against one account on each side. Under **Clearing accounts** on the Mapping tab:

- **Ledger mode:** choose **In CapHive (*fund*)** (a ledger account, for example Xero clearing) and **In Xero** (for example 899 CapHive clearing), then click **Save**. You see "Clearing accounts saved".
- **Statements mode:** **In Xero** is needed for To Xero. **Balancing rule in CapHive (optional)**: when chosen, each month's Xero entries get one more entry under it, so the balance sheet still balances.

Neither clearing account can be mapped to anything, and an account already mapped can't be chosen as the clearing account until you set it back to Not mapped.

## From Xero: journals waiting for approval

**Ledger mode.** For each closed month, the movements of the From Xero accounts become one ledger journal, described "Xero · Oct 2026", dated the month end and balanced against the CapHive clearing account. It waits for approval in the fund's **Journal vouchers** (**Journal entries** on US sites).

- The admin who connected Xero is its preparer, so a different user with the **Approver** role must approve it. The preparer sees "You prepared this journal, so someone else must approve it".
- If Xero changes before the journal is approved, the same journal is updated.
- If Xero changes after it is approved, a correcting journal "Xero · Oct 2026 · correction 1" with only the difference waits for approval. A further change before that correction is approved updates the same correction.

**Statements mode.** For each closed month, the From Xero accounts become fund-level account entries under the mapped rule, dated the month end, with notes such as "From Xero · Oct 2026 · 404 Audit fees". A later change in Xero updates those entries in place. A month is refused, with a message on the **Activity** tab, when:

- entries made in CapHive already feed the same rule that month, so Xero's figure would be counted twice;
- the fund's statements for that month are locked ("unlock them to bring Xero's change in");
- the rule is reported as a running total, while Xero sends monthly movements.

## To Xero: manual journals CapHive posts

For each closed month, CapHive posts one Xero manual journal for the To Xero accounts, balanced against the Xero clearing account. Its narration reads "CapHive F*id* · Oct 2026 · *fund*", and each line's description is "CapHive ledger" (ledger mode) or "CapHive statements" (statements mode).

- **Ledger mode** posts the month's approved ledger movement. Journals that came from Xero are never posted back.
- **Statements mode** posts each To Xero rule's monthly total.
- If the figure changes later, a second journal "… · correction 1" posts only the difference. The first journal is left as it was.
- A month with nothing new posts nothing.
- If Xero refuses a month (a lock date, an archived account), that month fails with Xero's reason on the **Activity** tab, and the other months still post. It is tried again on the next sync.

## Which months are synced

- Only **closed months**: the current month is never synced.
- The first sync with something mapped looks back **12 months**. After that, each daily sync looks at the **last 3** closed months. **Sync now** runs one at once.
- **Ledger mode** never syncs months before the fund's **ledger start date**.
- Neither mode goes back more than 12 months before the connection was made.

## Reconcile

The connection's **Reconcile** tab compares both sides for every mapped account and closed month, with the **CapHive**, **Xero** and **Difference** columns. When everything matches it says "Both sides agree for every mapped account in …". Otherwise it counts the differences and tells you what settles them: "From Xero: approve the waiting journal. To Xero: the next sync posts it (or Sync now)." Before anything is mapped or any month has closed it says "Nothing to reconcile yet: map accounts and wait for a month to close."

## Frequently Asked Questions

### Navigation and getting there

**Where do I connect a fund's books to Xero?**
Open the fund → **Actions → Account Entries → Financial Statements**. With the ledger on, use **Connect Xero** on the **Xero · fund books** card on the **Ledger** tab; with the ledger off, the same card is on the **Statements** tab.

**Why is there no Xero · fund books card on the fund's Ledger tab?**
The Ledger tab shows it only while the fund ledger is on. With the ledger off, the card is on the **Statements** tab instead, once Financial Statements are set up for the fund. You also need the company admin role and Integrations switched on for your firm.

**Why does the card say Xero · fund books isn't enabled for your firm?**
CapHive switches each integration on per firm. Use the card's **ask to enable it** link, which opens the Integrations page, or ask CapHive support to enable **Xero Ledger**.

**Where is the fund's Xero connection after it is connected?**
Click **Open connection** on the fund's **Xero · fund books** card, or open Company menu (the house icon at the top right) → [**Integrations**](/integration_connections) → **Connections**. It has **Mapping**, **Reconcile** and **Activity** tabs.

**Where do I approve the journals that come from Xero?**
In the fund's ledger, **Journal vouchers** (**Journal entries** on US sites): each month's journal is described "Xero · *month*". Approve it as any other journal; see the [Fund Ledger guide](../fund_ledger_user_guide).

### Creating, updating and managing the Xero fund books connection

**How do I connect a fund to its Xero organisation?**
On the **Xero · fund books** card, click **Connect Xero**, sign in to Xero, allow access and pick the fund's organisation. Then click **Sync now** on the connection page so the accounts appear on the **Mapping** tab.

**How do I choose which accounts come from Xero and which go to Xero?**
On the connection's **Mapping** tab, set each account's dropdown to **From Xero → *account*** or **To Xero → *account*** (a mapping rule in statements mode). Leave the rest **Not mapped** or set them to **Ignored**.

**How do I set the clearing accounts?**
On the **Mapping** tab under **Clearing accounts**, choose the account in CapHive and the account in Xero, then click **Save**. In statements mode the CapHive side is an optional **Balancing rule in CapHive**.

**How do I copy the mapping from another fund?**
On the new connection's **Mapping** tab, choose the other fund's connection under **Copy mapping from…** and click **Copy**. Only connections in the same mode are offered. Accounts are paired by name, and the ones with no counterpart are listed under "Not copied".

**How do I sync now instead of waiting for the daily sync?**
Click **Sync now** on the connection page. The **Activity** tab shows the result, including any month that failed and why.

**How do I switch a fund from statements mode to ledger mode?**
The mode is fixed when you connect. After switching the fund's ledger on, disconnect the statements-mode connection and connect Xero again from the **Ledger** tab.

### Why use Xero fund books

**Why connect a fund's books to Xero?**
So the accounts your accountant keeps in Xero and the ones CapHive keeps stay in step without re-keying. Each account has one record side, and the **Reconcile** tab shows both sides agree.

**Why does every journal from Xero need a second person's approval?**
The admin who connected Xero is the journal's preparer, and the fund ledger needs a different person to approve each journal. Nothing from Xero counts in the ledger until someone checks it.

**Why does each account go only one way?**
If both sides could change the same account, neither would be the record and the figures would bounce back and forth. Choosing From Xero or To Xero makes one side the record.

**Why do I need a clearing account?**
Each journal has to balance. CapHive moves only the mapped accounts, so the other side of each month's journal goes to a clearing account, one in CapHive and one in Xero.

### What happens when I …

**What happens when I connect a fund to Xero?**
The connection takes its mode from the fund at that moment: ledger mode if the ledger is on, statements mode if it is off. Nothing moves until you map accounts with a direction and set the clearing accounts.

**What happens each day after the fund is connected?**
CapHive reads the Xero accounts, brings in each closed month of the From Xero accounts and posts each closed month of the To Xero accounts. The first sync with a mapping looks back 12 months, later ones the last 3; the current month is never synced.

**What happens when an amount changes in Xero after the journal was approved?**
The approved journal stays. A correcting journal "Xero · *month* · correction 1" with only the difference waits for approval. A further change before that is approved updates the same correction.

**What happens when a CapHive figure that goes to Xero changes?**
The next sync posts a second manual journal "… · correction 1" with only the difference. CapHive never edits the journal it posted earlier.

**What happens when a month is locked in Xero?**
That month fails on the **Activity** tab with Xero's reason, and the other months still post. Once the lock date is removed, the next sync posts it.

**What happens in statements mode when I already entered figures under the same rule?**
That month is refused: "… already has entries made in CapHive for this month, so Xero's figure would be counted twice. Remove them, or map the Xero account to another rule".

**What happens when I switch the fund's ledger on after connecting in statements mode?**
Nothing syncs. The card, Mapping and Reconcile tabs say the ledger is on now and ask you to disconnect and connect Xero again from the **Ledger** tab.

**What happens when I disconnect the fund's Xero connection?**
CapHive asks Xero to revoke its access, deletes what it stored and stops syncing. Journals and entries already made in CapHive and in Xero stay as they are, and the Activity history is kept.

### Troubleshooting and edge cases

**Why does Activity say "Choose the Xero clearing account on the Mapping tab"?**
A month has something to post or bring in, but a clearing account isn't chosen. Choose both under **Clearing accounts** on the **Mapping** tab, click **Save** and sync again.

**Why can't I approve the journal that came from Xero?**
You connected Xero, so you are its preparer: "You prepared this journal, so someone else must approve it". Another user with the **Approver** role and edit access to the fund must approve it.

**Why does it say "That Xero organisation is already connected to …"?**
A Xero organisation can belong to only one fund of your firm. Connect the fund's own organisation, or disconnect the other fund first.

**Why can't I map this account?**
Either it is a clearing account ("… is the Xero clearing account; it can't be mapped"), or the same ledger account or rule already goes the other way on this connection. Choose another account or change the existing one first.

**Why did nothing sync for months before a certain date?**
Ledger mode never syncs months before the fund's ledger start date, and neither mode goes back more than 12 months before the connection was made.

**Why does Reconcile say "Nothing to reconcile yet"?**
No account is mapped with a direction yet, or no month in the window has closed. Map accounts on the **Mapping** tab and wait for a month to close.

**Why does Activity say "No preparer: reconnect Xero as a company admin"?**
The user who connected Xero is no longer active, so no one can prepare the journals. Click **Reconnect** as a current company admin.

**Why does Activity say the statements for a period are locked?**
In statements mode, a Xero change would alter a month inside locked statements. Unlock them on the fund's Financial Statements to bring Xero's change in, or leave Xero's figure as it was.

## Related Guides

- [Integrations](integrations_user_guide) — the Integrations page, health, Activity, pause and disconnect for every connection
- [Portfolio company accounting](portfolio_accounting_integrations_user_guide) — a portfolio company's Xero, QuickBooks, Zoho Books or Tally into KPIs
- [Fund Ledger](../fund_ledger_user_guide) — the ledger, its start date, journals and approvals
- [Financial Statements](../financial_statements_user_guide) — mapping rules, account entries and locking
- [Approvals](../approvals_user_guide) — the Approver role and maker–checker
