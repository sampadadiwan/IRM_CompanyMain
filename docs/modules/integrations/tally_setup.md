# Tally setup (a portfolio company's books into KPIs, from Tally's export)

TallyPrime keeps the books on the company's own computer and has no internet connection CapHive can use. So instead of
signing in, the company's **export** is uploaded to CapHive. CapHive reads ledger totals by month from it and sends the
figures of the ledgers mapped to KPIs through the KPI import as **unapproved** KPIs. It only reads what is uploaded,
and never changes the books.

Design: `openspec/changes/accounting-connectors/` (decisions A8–A14).

## 1. Connect (fund admin)

On the portfolio company's page: **Misc › Connect Tally**.

| Way | What happens |
|---|---|
| **Send a connect link** to the founder or accountant | The email's link opens an upload page (no sign-in, no CapHive account). Uploading the export connects the company and brings in the first figures. The link works **once**, for 7 days |
| **Connect it yourself** | Type the company's name exactly as Tally shows it (Gateway of Tally, the company name; capitals and spaces don't matter), then upload the export on the connection page |
| **Try a simulated connection** | A simulated company; its connection page offers *Sample Master.xml* and *Sample DayBook.xml* to try the upload |

A Tally company already connected to another portfolio company of the firm is refused.

## 2. Export from TallyPrime (the company's accountant)

Do this in TallyPrime with the company open.

1. **Masters.** Press **Alt+E** (Export) › **Masters**. Choose **All Masters** (or at least Groups and Ledgers).
   Set **Format** to **XML (Data Interchange)**. Press **E** (Export). Tally writes `Master.xml`.
2. **Day Book.** Press **Alt+E** › **Transactions** › **Day Book**. Set the **Period** from the date the **books begin**
   (Gateway › F11 / Company details shows it) to the last day of the **last closed month**. Format **XML (Data
   Interchange)**. Export. Tally writes `DayBook.xml`.
3. Upload both files together — on the CapHive link page, or the admin uploads them on the connection page
   (**Upload Tally's export**).

Why from the books' beginning: a bank or cash ledger's month-end balance is its opening balance plus every voucher up
to that month. A Day Book that starts later gives wrong Cash (income and expense figures are still right for the months
it covers).

Each month after, export again and upload (the fund admin on the connection page, or the fund sends a new link).

## 3. What CapHive reads

| From | What |
|---|---|
| Masters | Each ledger's group (followed up to Tally's primary group, e.g. *Office Expenses* › *Indirect Expenses*) and opening balance; the company's name |
| Day Book | Every voucher's date and ledger amounts — accounting entries and, in item invoices, the accounting allocations |

Rules:

- **Signs.** Tally writes a debit as a negative amount. CapHive turns income (credits) and expenses (debits) both into
  positive figures, as a Profit & Loss shows them. Assets (bank, cash) read as positive balances.
- **Left out:** cancelled vouchers, optional (memo) vouchers, the **current month** (never read; only closed months),
  and months beyond the latest 12 in one upload.
- **Foreign currency:** the base-currency amount Tally writes after "=" is used.
- **Company name:** when the export names its company, it must be the connected one ("This export is for X, not Y").
- **Limits:** at most 3 files, each under 20 MB; the export must have ledgers and vouchers and at least one closed month.
  Files with a DTD or entity declarations are refused (Tally never writes them).

## 4. Map ledgers to KPIs

After the first upload the connection's **Mapping** tab lists the ledgers.

| Primary group | Suggested KPI |
|---|---|
| Sales Accounts, Direct Incomes, Indirect Incomes | Revenue |
| Purchase Accounts, Direct Expenses | COGS |
| Indirect Expenses | Operating expenses |
| Bank Accounts, Cash-in-Hand | Cash (month-end balance) |

Other ledgers (debtors, creditors, duties and taxes, Suspense A/c …) are listed Not mapped. After changing the mapping,
**Sync now** applies the latest upload again — no new export needed.

## 5. What arrives

Each upload is one entry on the **Activity** tab; with changes it creates a KPI import "Tally · <company> · Aug–Oct 2026".
Approved figures are never changed; a corrected figure in a later upload waits beside it as unapproved. Tally
connections are never fetched on a schedule; **Sync now** with nothing uploaded says "No Tally export uploaded yet".
