# What each integration does, in the words the "About" page shows (openspec/changes/integration-entitlements D4) —
# the same format as a support agent's LONG_DESCRIPTION (an intro, "•" bullets, a "Setting it up:" paragraph),
# rendered by format_agent_description. One entry per connector key; a connector without one shows its description.
module IntegrationAbout
  TEXT = {
    "slack" => <<~DESC,
      Posts CapHive's business events to a Slack channel the firm chooses, and lets the team save Slack messages into CapHive.

      What it does:
      • Capital call approved — "Capital call Q3 2026 Drawdown approved for Alpha Growth Fund I: INR 25,00,00,000 due on Dec 15, 2026."
      • Investor payment received — the paid count, or the investor's name and amount when an admin switches investor details on for that channel.
      • Distribution approved — the distribution and its gross amount.
      • Save to CapHive — a message shortcut and /caphive note, task or event commands save notes, tasks and events against an investor.
      • Safe messages — each has an Open in CapHive button; names are shown as plain text, never formatted.

      Setting it up: choose the channel when signing in to Slack; pick events on the Events tab; investor details are off unless switched on per channel.
    DESC
    "teams" => <<~DESC,
      Posts CapHive's business events to a Microsoft Teams channel as Adaptive Cards, through a Teams Workflows address.

      What it does:
      • Events — capital call approved, investor payment received and distribution approved, in the same sentences as Slack.
      • Safe cards — names in bold, never formatted; an Open in CapHive button on every card.
      • Privacy — investor names only when an admin switches investor details on for that channel.
      • Reliable — retries when Teams is busy; if the workflow is deleted or turned off the connection asks to be reconnected and admins get one email.

      Setting it up: in Teams, open the channel › Workflows › "Post to a channel when a webhook request is received", and paste the address it gives.
    DESC
    "webhook" => <<~DESC,
      Posts CapHive's events, signed, to any HTTPS address — for systems CapHive has no connector for (your data warehouse, Zapier, Make, an in-house app).

      What it does:
      • One message per event — JSON, with a delivery id that stays the same on every retry so the receiver can drop duplicates.
      • Signed — HMAC-SHA256 with a secret shown once; rotating the secret keeps the old one working for 24 hours.
      • Privacy — no investor data in the message: the call, the fund and the totals.
      • Safe delivery — only public internet addresses; redirects are never followed; a refusing receiver asks to be reconnected.

      Setting it up: give the address; give the signing secret to the developer who runs the receiver; pick events on the Events tab.
    DESC
    "salesforce" => <<~DESC,
      Keeps each LP's figures on their Salesforce Account and brings won opportunities into CapHive for review.

      What it does:
      • Match investors to Accounts — suggested by name or your own match keys, confirmed by you.
      • Send figures — committed, called, paid, unfunded and distributed per commitment, to the CapHive commitment object (or your own fields).
      • Two-way — each sync reads the figures back and puts right any edited or deleted in Salesforce; an Account deleted or merged there is unmatched with one alert.
      • Won opportunities — fetched every hour into a review list; Accept creates a draft commitment.
      • Instant sync — optionally, a Salesforce Flow tells CapHive when an opportunity is won and CapHive fetches within a minute.

      Setting it up: match investors on the Matches tab; choose the object and fields on the Fields tab; the hourly sync runs by itself.
    DESC
    "hubspot" => <<~DESC,
      Keeps each LP's figures on a CapHive commitment object linked to their HubSpot company, and brings won deals into CapHive for review.

      What it does:
      • Match investors to Companies — suggested by name or your own match keys, confirmed by you.
      • Send figures — committed, called, paid, unfunded and distributed per commitment, associated with the company.
      • Won deals — fetched every hour into a review list; Accept creates a draft commitment.
      • Instant sync — optionally, a HubSpot workflow tells CapHive when a deal is won and CapHive fetches within a minute.

      Setting it up: HubSpot custom objects need an Enterprise portal; match on the Matches tab, fields on the Fields tab.
    DESC
    "dynamics" => <<~DESC,
      Keeps each LP's figures on a CapHive commitment table linked to their Dynamics 365 account, and brings won opportunities into CapHive for review.

      What it does:
      • Match investors to Accounts — suggested by name or your own match keys, confirmed by you.
      • Send figures — committed, called, paid, unfunded and distributed per commitment.
      • Won opportunities — fetched every hour into a review list; Accept creates a draft commitment.
      • Instant sync — optionally, a Power Automate flow tells CapHive when an opportunity is won and CapHive fetches within a minute.

      Setting it up: type your organisation's address (yourorg.crm.dynamics.com) when connecting; match on the Matches tab, fields on the Fields tab.
    DESC
    "xero" => <<~DESC,
      Reads a portfolio company's monthly books from Xero into its KPIs, so founders don't have to upload them.

      What it does:
      • Connect — by the founder through a connect link (no CapHive account needed), or by you if you can sign in to their Xero.
      • Map — each Xero account feeds one of the company's KPIs (Revenue, COGS, Operating expenses, Cash…), suggested by account type; copy a mapping from another company.
      • Fetch daily — the last three closed months, sent through the KPI import as unapproved KPIs; corrections in Xero update the waiting figures.

      Setting it up: connect from the portfolio company's page (Misc › Connect Xero); map accounts on the Mapping tab.
    DESC
    "xero_ledger" => <<~DESC,
      Keeps a fund's books in CapHive and Xero in step, account by account, both ways — through the fund's ledger when it is on (ledger mode), or through its financial statements' account entries when it is off (statements mode).

      What it does:
      • From Xero, ledger mode — each closed month becomes a ledger journal in CapHive, waiting for a second person to approve; later corrections become adjusting journals.
      • From Xero, statements mode — each closed month becomes fund-level account entries under the mapping rule you choose, so the statements pick them up; a corrected month replaces only those entries, never ones your team entered.
      • To Xero — each closed month of the ledger (ledger mode) or of each mapping rule's total (statements mode) is posted as one Xero manual journal, then only the difference.
      • Safeguards — figures never loop back; a month locked in Xero, or in locked CapHive statements, fails alone; the Reconcile tab compares both sides.

      Setting it up: a fund with its ledger on connects from Financial statements › Ledger and maps Xero accounts to ledger accounts; a fund without the ledger connects from Financial statements › Statements and maps them to mapping rules. The mode is fixed when you connect: switching the ledger on later stops a statements connection until Xero is connected again.
    DESC
    "quickbooks" => <<~DESC,
      Reads a portfolio company's monthly books from QuickBooks Online into its KPIs, so founders don't have to upload them.

      What it does:
      • Connect — by the founder through a connect link (no CapHive account needed), or by you if you can sign in to their QuickBooks.
      • Map — each QuickBooks account feeds one of the company's KPIs, suggested by account type; copy a mapping from another company.
      • Fetch daily — the last three closed months of profit and loss and bank balances, sent through the KPI import as unapproved KPIs.

      Setting it up: connect from the portfolio company's page, or send links to many companies from Integrations › QuickBooks Online › Portfolio companies.
    DESC
    "zoho_books" => <<~DESC,
      Reads a portfolio company's monthly books from Zoho Books into its KPIs — India, US, EU and other Zoho data centres.

      What it does:
      • Connect — by the founder through a connect link, or by you; the company's organisation is chosen after sign-in.
      • Map — each Zoho Books account feeds one of the company's KPIs, suggested by account type; copy a mapping from another company.
      • Fetch daily — the last three closed months of profit and loss and month-end balances, sent through the KPI import as unapproved KPIs.

      Setting it up: connect from the portfolio company's page, or send links to many companies from the Portfolio companies page.
    DESC
    "tally" => <<~DESC,
      Brings a portfolio company's monthly books from Tally into its KPIs, from Tally's own XML export — Tally has no cloud connection.

      What it does:
      • Connect — name the company as it appears in Tally, or send the founder a link to an upload page (no CapHive account needed).
      • Upload — the founder or you upload Tally's export (masters and day book, XML) on the connection page; each upload is read at once.
      • Map — each Tally ledger feeds one of the company's KPIs, suggested by its Tally group; copy a mapping from another company.
      • KPIs — the closed months in the export (up to 12) go through the KPI import as unapproved KPIs.

      Setting it up: in Tally, Gateway › Export › Masters and Day Book as XML; upload both files on the connection page each month.
    DESC
    "plaid" => <<~DESC,
      Reads a US fund's own bank account through Plaid and matches the deposits to the fund's capital calls — no bank statement to download or upload.

      What it does:
      • Connect — a company admin signs in to the fund's bank in Plaid's window and chooses the accounts; CapHive never sees the password.
      • Read — posted deposits into those accounts, the last 90 days at first, then within a minute of Plaid's message (and every 6 hours as a safety net). Money going out, pending items and other currencies are skipped.
      • Match — each open capital call of the fund is reconciled by the Remittance Reconciliation agent: an exact match (amount and the investor's bank account number) is recorded as a payment, the rest wait on the call's Reconciliation tab.
      • Warn — the admins are emailed when the bank asks for a new sign-in, a week before the bank's permission ends, and if the bank withdraws a deposit already recorded.

      Setting it up: enable Plaid for the firm, set up the Remittance Reconciliation agent, then open a USD fund's capital call › Reconciliation › Connect bank account.
    DESC
    "granola" => <<~DESC,
      Brings investor meeting summaries from Granola into CapHive as notes. One way: CapHive only reads, and never changes anything in Granola.

      What it does:
      • Connect — a company admin pastes the firm's workspace API key; Granola checks it before anything is saved, and it is stored encrypted.
      • Files — about every 15 minutes, a meeting with one investor's contacts becomes a note on that investor. Uncertain ones wait in Granola Meetings; meetings with nobody your firm knows are ignored.
      • Follows — a filed note is updated when Granola changes, until someone edits it in CapHive.
      • Personal — anyone at the firm can connect their own Granola from My profile; their private notes are then included.
      • Health — if Granola refuses the key, the connection shows Needs reconnecting and the admins (or the person whose key it is) get one email.

      Setting it up: in Granola (Business or Enterprise plan), Connect › Workspace API keys › create a key, then paste it here.
    DESC
    "sharepoint" => <<~DESC,
      Copies the fund's investor documents into the firm's own SharePoint or OneDrive, filed by fund and investor.

      What it does:
      • Copies — capital call and distribution notices, statements and agreements once approved; KYC and fund documents if switched on.
      • Filed — <folder>/<Fund>/<Investor>/<kind>/<file>; KYC under <folder>/KYC/<Investor>.
      • Versions — a replaced document becomes a new version of the same file; a deletion in CapHive is recorded, the copy is kept.
      • Copy all now — copies existing documents, with progress in Activity; large files upload in parts.
      • Safe — never overwrites a file CapHive didn't create; a revoked permission asks to be reconnected and admins get one email.

      Setting it up: sign in with Microsoft, choose a folder on the Storage tab and the kinds of documents to copy.
    DESC
    "google_drive" => <<~DESC,
      Copies the fund's investor documents into the firm's own Google Drive, including shared drives, filed by fund and investor.

      What it does:
      • Copies — capital call and distribution notices, statements and agreements once approved; KYC and fund documents if switched on.
      • Filed — <folder>/<Fund>/<Investor>/<kind>/<file>; KYC under <folder>/KYC/<Investor>.
      • Versions — a replaced document becomes a new version of the same file; a deletion in CapHive is recorded, the copy is kept.
      • Copy all now — copies existing documents, with progress in Activity; large files upload in parts.
      • Safe — never overwrites a file CapHive didn't create; a revoked permission asks to be reconnected and admins get one email.

      Setting it up: sign in with Google, choose a folder (My Drive or a shared drive) on the Storage tab and the kinds of documents to copy.
    DESC
    "box" => <<~DESC
      Copies the fund's investor documents into the firm's own Box, filed by fund and investor.

      What it does:
      • Copies — capital call and distribution notices, statements and agreements once approved; KYC and fund documents if switched on.
      • Filed — <folder>/<Fund>/<Investor>/<kind>/<file>; KYC under <folder>/KYC/<Investor>.
      • Versions — a replaced document becomes a new version of the same file; a deletion in CapHive is recorded, the copy is kept.
      • Copy all now — copies existing documents, with progress in Activity; large files upload in parts.
      • Safe — never overwrites a file CapHive didn't create; a revoked permission asks to be reconnected and admins get one email.

      Setting it up: sign in with Box, choose a folder on the Storage tab and the kinds of documents to copy.
    DESC
  }.freeze

  module_function

  def for(provider) = TEXT[provider.key].presence || provider.description
end
