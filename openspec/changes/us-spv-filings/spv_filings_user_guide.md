# US SPV filings — user guide

> Kept in this change folder on purpose: guides in `docs/user_guides` are shown to every firm.

**Where to find it:** Funds menu › Filings, or an SPV's page › Filings tab.
**Who sees it:** staff of a firm with the SPV feature who can see the SPV. Investors and advisors never do.

```mermaid
flowchart LR
    A["Investor signs"] --> B["CapHive proposes<br/>the first sale date"]
    B --> C["You confirm it"]
    C --> D["Form D and<br/>state notices, with due dates"]
    D --> E["You or counsel file"]
    E --> F["Upload proof"]
    F --> G["CapHive checks the Form D<br/>on the SEC's record"]
```

## Words

| Word | Meaning |
|---|---|
| First sale | The day the first investor was irrevocably committed. Deadlines count from it |
| Provisional | Dated from a first sale nobody has confirmed yet |
| Form D | The notice to the SEC, due 15 days after the first sale |
| State notice | The notice to each state with an investor |
| CIK | The SEC's number for the SPV |
| Accession number | The SEC's number for one submission |
| Evidenced | Proof was uploaded |
| Verified | CapHive found the Form D on the SEC's public record and it matches |
| Pending legal review | No lawyer has checked that state's rule yet |

## Steps

| # | Do this | Then |
|---|---|---|
| 1 | Open the SPV › Filings and press **Confirm**, or **Use another date** with a reason | Due dates are no longer provisional |
| 2 | Open **Filing details**, enter the CIK and offering amount | The SEC check can run |
| 3 | File outside CapHive | — |
| 4 | Press **Upload proof** on the row | It shows Evidenced. A yearly amendment appears after the Form D |
| 5 | Open the Form D and press **Check again** | Verified, or Differs with a comparison |

## Questions

| Question | Answer |
|---|---|
| Does CapHive file for me? | No. It works out what is due, reminds you and keeps the proof |
| The signature was a side letter. What now? | Press **Not a sale** and say why. The next signature is proposed |
| We signed on paper | Press **Enter first sale date** |
| Does confirming late move the deadline? | No. It counts from the sale, not from the day you confirm |
| Why does a row say "Assumed — check rule"? | CapHive doesn't know that state's rule and used 15 days. Check with counsel, then add your own rule |
| Can we use our own rule for a state? | Yes. A company admin presses **Use our own** on State rules. Filings not yet filed get the new date |
| An investor moved to another state | Nothing changes. The state at the time of the sale counts |
| Why is a state missing? | The investor's KYC has no US state. A red message names them; complete the KYC and press **Refresh filings** |
| Why can't I check a state notice? | States have no public record to compare with |
| It says Differs. Must we amend? | Ask counsel. CapHive shows the difference and doesn't decide |
| Who is reminded? | Staff tagged Compliance. If nobody is, company admins |
