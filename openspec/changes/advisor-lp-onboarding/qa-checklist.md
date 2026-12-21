# Advisor LP Onboarding — QA checklist

Run on staging with a fund firm (admin A), an advisor firm (advisor P, role investor advisor) and a second fund in a different firm.

| # | Step | Expected | Pass |
|---|---|---|---|
| 1 | A: fund › Actions › **Onboarding Partners** › P's email › Give Onboard | P listed; no other permission stored | |
| 2 | A: give Onboard to an email that is not an advisor | "No advisor found with that email" | |
| 3 | P signs in | **Onboard LPs** in the menu; lists A's fund only | |
| 4 | P: *Onboard one LP* | Fund fixed; commitment locked on; advisor step is P, with a warning if switched off | |
| 5 | P finishes the wizard | LP exists in A's firm with a commitment; P is its investor advisor; no approval, no commitment email | |
| 6 | P opens A's fund pages by URL | Access Denied; P sees only the LPs P advises | |
| 7 | P: *Upload a sheet* with no Fund column | Page says the sheet is for this fund; rows import | |
| 8 | P: sheet row naming another fund | Row fails: "this upload is for …" | |
| 9 | P: sheet with a blank advisor | Uploader is advisor | |
| 10 | A removes Onboard | P's menu item gone; wizard and sheet refused; LPs already onboarded stay with P | |
| 11 | P: forge a post to the second fund's id | Refused; **Onboarding refused** event shown on A's Security Events | |
| 12 | Security Events (A): granted, removed | Both events listed | |
| 13 | Staff wizard and sheet in A | Unchanged | |

Sign-off: ____ date ____
