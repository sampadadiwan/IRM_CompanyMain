# KRA lookup: screens and what each button does

This page shows how a fund user fills a new KYC from KRA when the entity has KRA on and CKYC off. It covers what each screen and button does, and what happens on Back, double-clicks and repeat lookups.
Background and decisions: [ckyc_kra_explained.md §11](ckyc_kra_explained.md#11-kra-phase-1-branch-kra-lookup-phase-1-nov-2026).

## The flow

```mermaid
flowchart LR
    A["1 · Lookup form<br/>Investor, PAN, date of birth (required)"]
    D{KRA answer}
    F["2 · KRA lookup: found<br/>each field: keep the KYC's value or take KRA's"]
    N["2 · KRA lookup: not found<br/>reason from KRA + PAN/DOB fields to correct"]
    C["3 · KYC form<br/>the full KYC, with any KRA values picked"]

    A -- "Next (saves the KYC, asks KRA)" --> D
    D -- "Validated (007)" --> F
    D -- "any other answer" --> N
    F -- "Use selected / Continue without KRA data" --> C
    N -- "Continue without KRA data" --> C
    N -- "Try again (enabled once PAN or DOB changes)" --> D
    F -. "Back: same KYC, PAN and DOB kept" .-> A
    N -. "Back" .-> A
    A -- "Continue without KRA (no lookup)" --> C
```

- Steps 2 and 3 are the same KYC record. **Next** saves it before asking KRA, so nothing typed is lost.
- Both KRA states are one page (`download_kra_data`).
- With CKYC on, the KRA screen shows **Continue to CKYC** instead, and the comparison happens on the CKYC review screen. That path is unchanged in phase 1.

## What's on each screen

**1 · Lookup form** (new KYC, or Edit with `?lookup=1`)
- The date of birth (date of incorporation for a company) is required when a PAN is entered. KRA only answers when both match.
- Bad input (a malformed PAN, a missing or future DOB) stays on this form with the field highlighted. Nothing is saved and KRA isn't called.
- **Next** saves the KYC and asks KRA.
- **Continue without KRA** saves it and goes straight to the KYC form.

**2 · KRA lookup: found** (only a Validated (007) record counts as found)
- The screen shows a table with the KYC's current value and KRA's value for each field. The user picks one per row.
- **Use selected** copies the picked values into the KYC. They can still be edited afterwards.
- The full KRA record sits under a collapsed "All KRA details".
- Fund users may overwrite a KYC that's already filled in. An investor can't replace their own filled-in details.

**2 · KRA lookup: not found** (DOB mismatch, invalid PAN, not shareable, other status, no record)
- A plain message says what KRA said and what to check with the investor.
- The PAN and DOB can be corrected right here. **Try again** stays disabled until one of them changes.
- **Continue without KRA data** moves on, and the KYC is filled by hand.

## Going back, double-clicks and repeats

| What the user does | What happens |
|---|---|
| Clicks **Back** on the KRA screen | Returns to the lookup form for *this* KYC, with the PAN and DOB filled in. **Next** updates the same KYC. The button uses a fixed link, not browser history. |
| Uses the browser's Back to reach the new-KYC form | The form shows "You started a KYC for this investor at …; Next continues it." **Next** updates that KYC instead of creating a second one. **Start a separate KYC instead** opens a blank form for a new KYC. This applies within 30 minutes, in the same login session, while that KYC isn't submitted or verified. |
| Double-clicks a button | One request is sent: the buttons disable themselves and show a spinner while it runs. |
| Comes back to a page with the browser's Back after clicking | The buttons are usable again; the earlier spinner is cleared. |
| Clicks Try again or Re-fetch without changing anything | KRA isn't called again. The stored answer is shown with the reason (see below). |

## When KRA is asked again

Each KRA lookup is a paid call, and KRA gives the same answer for the same PAN and DOB. So for the same pair the stored answer is reused for a while. A different PAN or DOB always makes a fresh call.

| Last answer for this PAN + DOB | Reused for | What the user sees |
|---|---|---|
| Record found | 10 minutes | The same result, with "You can re-fetch in N minutes." |
| Not found / rejected | 6 hours | Try again is disabled, with "Change the PAN or date of birth to try again… KRA can be asked again after &lt;time&gt;." |
| KRA unreachable or erroring | not reused | Try again calls KRA straight away. |
| Support user, page opened with `?debug=true` | bypassed | **Force re-fetch** calls KRA now. The server checks the support role, and each forced call is logged on the KRA record. |

## Using KRA data later, from an existing KYC

KYC page → menu **Review KRA data** → KRA data page → **Review & use** → pick fields, then **Use selected**

The KRA data page has one row of actions: Back to KYC, Edit, Re-fetch and Review & use. Support users who open it with `?debug=true` also get Force re-fetch. Re-fetch follows the same reuse rule as above. The edit form's button reads "Fetch KRA data".
