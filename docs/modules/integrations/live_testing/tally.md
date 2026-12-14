# Tally — real connection: setup and testing

TallyPrime keeps a company's books on the company's own computer and has no cloud API. So the `tally` connector has
**no sign-in and no app registration**. You connect a portfolio company by typing its company name as Tally shows it,
or the founder does it through a connect link. The books then arrive as Tally's own **XML export** (Masters + Day
Book), uploaded on the connection page or on the founder's link page.

Each upload is one pass:

- CapHive reads per-ledger monthly totals for the **closed months** in the export (at most the latest 12).
- The ledgers go to the Mapping tab.
- The mapped KPIs go through the KPI import as **unapproved** KPIs.

**Sync now** applies the latest upload again, which is useful after a mapping change. Nothing is ever fetched on a
schedule. "Real" testing here means a real TallyPrime company and real exported files, not the simulated company's
sample files.

Overview and rake tasks: [README.md](README.md). Design: `openspec/changes/accounting-connectors/` (TA1–TA9). The
accountant's export steps and the reading rules: [../tally_setup.md](../tally_setup.md).

**You deliver**

- [ ] `integrations:live:readiness[tally]` clean (it needs nothing).
- [ ] A connection fed by exports from a real TallyPrime company, mapped, with KPIs that match Tally's own reports.
- [ ] The exercise and report output, and the manual table filled in.
- [ ] Clean-up done.

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Tally:

- **Tunnel on development:** No. Tally has no cloud API: the company's books arrive as an uploaded XML export, the same on development and staging.
- **Vendor app:** No app registration and no credentials.
- On development, an upload is applied through the KPI import, which runs in Sidekiq. A founder's upload link works through `localhost` too.

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Notes |
|---|---|
| TallyPrime | Any recent release on Windows. **Educational mode** (no licence) is enough. It lets you enter vouchers only on the 1st, 2nd and 31st of a month, which is fine for these tests (use the 1st and 2nd). |
| A test company in Tally | Create one: **Create Company**, name "LT Rhea Tech Pvt Ltd", books beginning **Apr 1 2026**. Ledgers: **Sales** (Sales Accounts), **Interest Received** (Indirect Incomes), **Purchases** (Purchase Accounts), **Salaries** (Indirect Expenses), a group **Office Expenses** under Indirect Expenses with a ledger **Travelling Expenses**, and **HDFC Bank** (Bank Accounts) with an opening balance. Enter Sales, Purchase, Payment and Receipt vouchers in **Aug, Sep and Oct 2026**, and one in **Nov 2026** (the current month). A second company, "LT Orbit Labs Pvt Ltd", with a few ledgers is for the copy and wrong-company tests. |
| A way to move files | You export the XML on the Windows machine and upload it from a browser. |
| Staging access, test firm, two portfolio companies, a mailbox | As in [xero.md](xero.md) §1. The admin connect is refused while support is signed in as you. |
| Cost and approvals | None. TallyPrime educational mode is free, and there is no vendor app. |

### Set up the Tally side (free)

1. Download **TallyPrime** from tallysolutions.com › **Download** and install it on a Windows machine or a Windows VM.
   A free Windows evaluation VM from Microsoft works.
2. On first start, choose **Work in Educational Mode**. You don't need a licence or an account. You can enter vouchers
   only on the 1st, 2nd and 31st of a month, so date everything on the 1st and 2nd.
3. Create the two companies and the ledgers and vouchers in the table above.
4. There is no vendor app and no cloud account: CapHive receives the XML you export (§2).

## 2. Register CapHive with Tally

Nothing to register. `TallyProvider#configured?` is always true, so Tally is connectable in every region.

## 3. Add credentials to CapHive

No credentials. Don't add an `integrations.tally.sandbox` block. Tally's contracts post to the simulator's own address
(`tally.simulated.caphive.test`), so `integrations:live:contracts[tally]` can't run against anything real. Check
readiness on the server:

```bash
cd /home/ubuntu/IRM/current
RAILS_ENV=staging bin/rails "integrations:live:readiness[tally]"
# [info]    Tally (tally) — guide: docs/modules/integrations/live_testing/tally.md
# [ok]      connector reports configured? = true
# [info]    books arrive as an uploaded export; no app registration
# [info]    no integrations.tally.sandbox credentials (integrations:live:contracts will skip)
# [info]    real connections: none yet
```

## 4. Switch it on for the test firm

In **Admin › Entities** › the firm › **Edit**:

- Under **Permissions**, tick **Enable Integrations** and **Enable Kpis**.
- Under **Enabled integrations**, tick **Tally**.
- Save.

## 5. Connect for real, then map ledgers

1. Open the portfolio company "LT Rhea Tech" › **Misc** › **Connect Tally**.
2. Under **Or connect it yourself**, type `LT Rhea Tech Pvt Ltd` and click **Connect Tally**. Case and extra spaces
   don't matter. You should see "Tally connected to LT Rhea Tech Pvt Ltd. Upload its export to bring in the books."
3. Export from TallyPrime, with the company open:
   - **Alt+E** (Export) › **Masters** › **All Masters**. Set the format to **XML (Data Interchange)** and export.
     Tally writes `Master.xml`.
   - **Alt+E** › **Transactions** › **Day Book**. Set the period from **Apr 1 2026** (the date the books begin) to **Oct
     31 2026** (the last closed month). Format **XML (Data Interchange)**. Export. Tally writes `DayBook.xml`.
4. On the connection page, the card **Upload Tally's export** appears. Choose both files and click **Upload**. You
   should see "Export received (2 files). Activity shows the result; new ledgers appear on the Mapping tab." The pass
   runs in Sidekiq.
5. On the **Mapping** tab, click **Add standard KPIs**, then **Suggest**, then **Confirm selected**. The suggestions
   come from each ledger's primary group:
   - Sales Accounts, Direct Incomes, Indirect Incomes → Revenue
   - Purchase Accounts, Direct Expenses → COGS
   - Indirect Expenses → Operating expenses. Travelling Expenses is in Office Expenses, a group under Indirect
     Expenses, so it counts here.
   - Bank Accounts, Cash-in-Hand → Cash

   Then click **Sync now**. It applies the same upload with the mapping.

## 6. Automated checks

On the server, with `RAILS_ENV=staging`:

```bash
bin/rails "integrations:live:connections[tally]"
bin/rails "integrations:live:probe[<id>]"
# [ok]      status connected
# [ok]      Tally switched on for …
# [info]    no renewable sign-in for Tally (nothing to renew)
# [info]    no read-only contracts for Tally; use exercise (sync) instead
```

The last probe line suggests `test_message`, but Tally has no such step. Its only step is `sync`.

```bash
bin/rails "integrations:live:exercise[<id>]"            # dry run: would run sync
EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"
# [ok]      sync: succeeded (Activity entry 555; read 7, written 0, skipped 28, failed 0)
```

`read` is the closed months in the export (Apr–Oct = 7). Re-applying an upload that was already imported gives
`written 0`. With nothing uploaded you get `[warn] sync: skipped (…) — No Tally export uploaded yet`.

Run `SINCE=48 bin/rails "integrations:live:report[<id>]"`. Check these in the report:

- One `pass` row per upload and per Sync now, with trigger `manual`, read = months, and the written and skipped counts.
- The Mappings line.
- No unexplained `failed` rows.

## 7. Manual tests

Change things in TallyPrime, export **both** files again (Day Book always from the books' beginning), upload them, and
check **Activity** and the company's **Kpis** tab › **Kpis**. Example today: Nov 25, 2026, so Nov is never read.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| TA-M1 | First upload, then map and Sync now (§5) | One import named "Tally · LT Rhea Tech · Apr–Oct 2026" (named after the months it carries), with unapproved KPIs. No Nov report. | Activity › **View import**; Kpis |
| TA-M2 | Compare with Tally: **Profit & Loss A/c** for Oct only, and the **Balance Sheet** as at Oct 31 | Revenue, COGS and Operating expenses match the group totals for Oct. Cash = HDFC Bank's closing balance on Oct 31. | TallyPrime reports |
| TA-M3 | Upload the same two files again | Activity shows Completed with written 0, and no new import | Activity |
| TA-M4 | In Tally, alter a Sales voucher of Sep 1 (+1,000). Re-export, upload. | Sep Revenue +1,000, updated in place (unapproved). The import is "… · Sep 2026", with 1 row. | Kpis |
| TA-M5 | Approve Oct's KPIs. Alter an Oct voucher. Re-export, upload. | The approved value stays. The new value waits unapproved beside it. | Oct KPI report |
| TA-M6 | Create a ledger **Consultancy Income** (Indirect Incomes) and use it on Oct 2. Re-export, upload. | It arrives **Not mapped**. Map it to Revenue and click Sync now (**no new upload**): Revenue includes it. | Mapping; Kpis |
| TA-M7 | Rename the ledger **Travelling Expenses** to **Travel**. Re-export, upload. | The same mapping row, with the name updated (ledgers are keyed by Tally's GUID). The mapping is kept. | Mapping |
| TA-M8 | Mark one voucher **Optional**, and cancel another (**Cancel Vch**). Re-export, upload. | Neither counts in the month's figures. | Kpis |
| TA-M9 | Export a Day Book for **Nov 1–2 2026 only** and upload it with the masters | "The export has no closed month yet (only this month's vouchers)" | Flash on the connection page |
| TA-M10 | Upload `Master.xml` alone, then `DayBook.xml` alone | "The export has no vouchers. Export the Day Book from Tally too (see the steps)." / "The export has no ledgers. Export Masters from Tally too (see the steps)." | Flash |
| TA-M11 | Upload a CSV, or Tally's export in **ASCII/Excel** format instead of XML | "That file isn't a Tally XML export" | Flash |
| TA-M12 | Upload 4 files at once | "Upload at most 3 files" | Flash |
| TA-M13 | Upload **LT Orbit Labs Pvt Ltd**'s export to LT Rhea Tech's connection | "This export is for LT Orbit Labs Pvt Ltd, not LT Rhea Tech Pvt Ltd. Export LT Rhea Tech Pvt Ltd from Tally." No pass is created. | Flash; Activity |
| TA-M14 | Export the Day Book from **Sep 1** instead of the books' beginning, and upload | Sep–Oct income and expenses are still right, but Cash is wrong (the opening plus the earlier vouchers are missing). This is documented behaviour. Re-upload the full export afterwards. | Kpis |
| TA-M15 | Connect "LT Orbit Labs" by naming `lt rhea tech  pvt ltd` | "That Tally company is already connected to LT Rhea Tech." | Flash |
| TA-M16 | Connect LT Orbit Labs to its own company, upload, and use **Copy mapping from…** › "Tally · LT Rhea Tech" › **Copy** | "N accounts copied …". Tally ledgers have no code, so they are paired by name. | Mapping |
| TA-M17 | **Connect link.** On a third company, **Misc › Connect Tally** › **Send link** to your mailbox | The email says the link opens an upload page. Notice "Connect link sent to … (valid until Dec 02, 2026)". | Mailbox |
| TA-M18 | Open the link in a private window. The page is "Send Tally books". Choose both files and click **Upload**. | "<Company>'s Tally is connected. You can close this page." A connection "Tally · <Company>" now exists, with **Account** = the company name from the export. The first pass runs. Connected by is the sender. | Founder page; connection |
| TA-M19 | Open the same link again | "This link has expired. Ask <firm> for a new one." | Founder page |
| TA-M20 | **Portfolio companies** page (Settings › Integrations › Tally › **Portfolio companies**) › select › **Send links to selected** | "N links sent". Each link opens an upload page. | Portfolio companies page |
| TA-M21 | On a fresh connection with nothing uploaded, click **Sync now** | Skipped "No Tally export uploaded yet". The header shows **By upload** where other connectors show Next sync. No pass appears on its own later. | Activity; header |
| TA-M22 | **Actions › Pause** | The upload card disappears and Sync now is gone. **Resume** brings them back. | Connection page |
| TA-M23 | Untick **Tally** under Enabled integrations, then upload | "Tally isn't enabled for your firm. A company admin can ask CapHive to enable it from the Integrations page." The connection shows **Not enabled**. Tick it again. | Flash; banner |
| TA-M24 | **Disconnect** | "Tally (…) disconnected. Its activity history is kept." | Connection page |

Not applicable to Tally: revoked access and **Needs reconnecting** (there is no sign-in), and a region or data-centre
mismatch.

## 8. Clean up

1. **Disconnect** the test connections.
2. Delete the test KPI reports and imports if the firm is shared.
3. Keep the TallyPrime test companies and the exported files. They are useful for the next run. Attach one export to
   the ticket if it shows a defect.

## 9. Sign-off

Run `SINCE=<hours> RAILS_ENV=staging bin/rails "integrations:live:report[<id>]"` for each connection, and copy the
reports from `tmp/integration_live/`. Fill in **Manual review** with TA-M1…TA-M24, noting the TallyPrime release you
used. Attach the reports and the exercise output.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| "Name the company as it appears in Tally" | The name is blank or over 100 characters | Type the name from Gateway of Tally |
| "That file isn't a Tally XML export" | Not XML, not an `<ENVELOPE>` document, or the file has a DTD or entity declarations | Export again with **XML (Data Interchange)** |
| "That file isn't a Tally XML export (it can't be read as XML)" | The file is broken or truncated (for example a partial copy) | Copy the file again |
| "Each file must be under 20 MB" | The Day Book is too large | Export a shorter period. Keep it starting at the books' beginning for the right Cash, or accept the Cash caveat. |
| "This export is for X, not Y. Export Y from Tally." | The wrong company was open in Tally | Open the right company and export again |
| "<Connection> isn't connected" on upload | The connection is paused or disconnected | Resume, or connect again |
| Activity Skipped "No Tally export uploaded yet" | Sync now before any upload | Upload first |
| Activity Skipped "Reconnect Tally: no one to run the import as" | The user who connected it is gone | Disconnect and connect again as a current admin |
| A ledger shows no type, or isn't suggested | Its group chain doesn't reach a Tally primary group (the Masters export lacks groups) | Export **All Masters** |
| Cash looks wrong while income and expenses are right | The Day Book doesn't start at the books' beginning | Export it from the books' beginning |
