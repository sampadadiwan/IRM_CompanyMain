# KRA Lookups Direct to CVL — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail, put the defect link in Notes.
> Rows marked **Dev** need something CVL won't do on demand (a time-out, a revoked login). Ask a developer to set it up, or
> accept the automated test with the same ID and write "automated".

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging (India), with the CKYC host's proxy allowing CVL and its IP whitelisted on the fund's CVL user |
| Accounts | A CapHive super user; a fund admin and an employee of the test fund; an investor with a KYC link |
| Second entity | An admin of another fund with KRA on and **no** KRA connection |
| Seed data | A KRA connection for the test fund. PANs and dates of birth you are allowed to look up, ideally one held by CVL and one by another KRA |
| Real data | Lookups return real people's records and may be billed to the fund. Don't paste PANs or answers into defects or chat |
| Background work | None. Every lookup runs when you click. Emails go out within a minute |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Add and test a connection | Fund has none | 1. Admin › KRA connections › New 2. Pick the fund, fill in the CVL login and keys, Save 3. Click Test connection | "Not tested" after Save, "Connected" after the test | | |
| ☐ | H2 | Record held by CVL | Connected | 1. Open a KYC for the CVL-held PAN 2. Enter PAN and date of birth 3. Run the KRA lookup | "KRA Data found for PAN: …" and the review screen with name and addresses | | |
| ☐ | H3 | Record held by another KRA | Connected; a PAN held by NDML, CAMS, Karvy or KFin | 1. Run the lookup for that PAN | Data is shown; the status reads "Validated (held by NDML)" with that KRA's name | | |
| ☐ | H4 | Use the KRA data | H2 done | 1. On the review, choose the KRA addresses 2. Click Use selected | The KYC's addresses now hold the KRA values | | |
| ☐ | H5 | Two lookups in a row | Connected | 1. Look up one PAN 2. Look up a different PAN | Both work. **Dev** can confirm from the logs that CapHive logged in to CVL once | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | One connection per fund | Fund has one | 1. New KRA connection for the same fund 2. Save | Refused with a message that the fund already has one | | |
| ☐ | E2 | Saved secrets stay hidden | Fund has one | 1. Open Edit 2. Look at password, API key, encryption key 3. Change only the POS code, Save 4. Restore the POS code and Test | All three are empty on the form; after restoring, the test passes without retyping them | | |
| ☐ | E3 | Changing a credential | Connected | 1. Edit, type a new password, Save | Status goes back to "Not tested" | | |
| ☐ | E4 | Fund not yet connected | Connection is Not tested or Failed | 1. Run a KRA lookup for that fund | It behaves exactly as before this release (Digio) | | |
| ☐ | E5 | UAT login on production | **Dev** | 1. A Connected UAT connection on a production-mode build 2. Run a lookup | Not sent to CVL; behaves as before this release | | |
| ☐ | E6 | No KRA service provider set | Connected; fund's "KRA service provider" blank | 1. Run a lookup | It works. No "KRA isn't fully set up" message | | |
| ☐ | E7 | CVL ends our login early | **Dev** | 1. Developer invalidates the saved token 2. Run a lookup | It works, with no message to the user | | |
| ☐ | E8 | Wrong-size encryption key | New form | 1. Type a 10-character encryption key 2. Save | Error on that field; nothing is saved | | |
| ☐ | E9 | Company | Connected; a company PAN with its date of incorporation | 1. Run the lookup on the company's KYC | The company's KRA record is shown | | |
| ☐ | E10 | State CapHive has no name for | **Dev** | 1. A record whose state code isn't in the list 2. Open the review | The code is shown in place of the state name; the page works | | |
| ☐ | E11 | Asking again straight away | H2 done in the last 10 minutes | 1. Open the KRA step again for the same PAN and date of birth | The same answer at once, with "KRA was checked less than 10 minutes ago, so its answer is shown again." on re-fetch | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Only super users | Signed in as a fund admin | 1. Paste the URL of Admin › KRA connections | Refused: "Not authorized." | | |
| ☐ | X2 | IP not whitelisted | A CVL user without our IP, or **Dev** | 1. Click Test connection | "Failed", and the message says CVL doesn't accept CapHive's IP for this user | | |
| ☐ | X3 | Wrong password | Connection saved | 1. Edit, type a wrong password, Save 2. Test connection | "Failed", and the message says to check the username, POS code and password | | |
| ☐ | X4 | CVL down during a test | **Dev** | 1. Click Test connection | "Failed": "CVL is not responding. Please try again later." | | |
| ☐ | X5a | PAN with no KRA record | Connected | 1. Look up a valid-format PAN with no record | "No KRA record was found for PAN … with this date of birth. Check both, or continue without KRA data and fill the KYC by hand." | | |
| ☐ | X5b | PAN that isn't valid | Connected | 1. Look up a PAN that CVL calls invalid | "KRA says PAN … isn't a valid PAN. Check it with the investor and correct it." | | |
| ☐ | X5c | Wrong date of birth | Connected; a PAN with a record | 1. Look it up with the wrong date of birth | "KRA found PAN …, but the date of birth doesn't match. Check it with the investor, correct it and try again." No name is shown | | |
| ☐ | X5d | Record on hold | Connected; a PAN on hold, or **Dev** | 1. Look it up | "KRA has a record for PAN …, but its status is On Hold …" and nothing is copied to the KYC | | |
| ☐ | X6 | Answer for someone else | **Dev** | 1. Developer makes the answer carry another PAN 2. Look up | "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it." Nothing is shown from the record | | |
| ☐ | X7 | Fund's CVL account refused | Connected; then change the password on CVL's site, or **Dev** | 1. Look up a PAN 2. Look up another PAN the same day | Both times: "KRA isn't working for this fund right now because of its KRA account. CapHive support has been told." Support receives **one** email, naming the fund and no investor | | |
| ☐ | X8 | CVL slow or unreadable | **Dev** | 1. Look up while CVL times out | "The KRA registry isn't responding right now. Please try again in a few minutes, or continue without it." | | |

The design's X5 is one automated scenario with four cases; it is split into X5a–X5d here because each is a separate thing to click.

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Admin › KRA connections › New | Fill in and Save | ① the saved environment, username and POS code; status "Not tested" | | |
| ☐ | J1.2 | The connection's page | Look before testing | Password, API key and encryption key are not shown anywhere | | |
| ☐ | J1.3 | The connection's page | Click ③ Test connection | "Connected", or "Test failed: …" with the cause | | |
| ☐ | J1.4 | The connection's page | Come back later | ② status and the date and time it was last tested | | |
| ☐ | J2.1 | A KYC's KRA step | Enter PAN and date of birth, click Next | The same steps and buttons as before this release | | |
| ☐ | J2.2 | KRA review | Look at the status line | "Validated", or "Validated (held by NDML)" for another KRA's record | | |
| ☐ | J2.3 | KRA review | Click Continue without KRA data | The KYC continues with nothing copied | | |

---

## Role Sweep

✓ = allowed and works, ✗ = correctly blocked, ! = wrong. Each cell shows what should happen.

| ID | Screen / action | Super user | Fund admin | Employee | Investor | Other fund's admin |
|---|---|---|---|---|---|---|
| R1 | See the list or a connection | ✓ | ✗ | ✗ | ✗ | ✗ |
| R2 | Add or edit a connection | ✓ | ✗ | ✗ | ✗ | ✗ |
| R3 | Test connection | ✓ | ✗ | ✗ | ✗ | ✗ |
| R4 | Delete a connection | ✓ | ✗ | ✗ | ✗ | ✗ |
| R5 | Run a KRA lookup on the fund's KYC | As today | As today | As today | As today, on their own KYC | ✗ |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Account-problem email | Goes to CapHive support only, names the fund, no PAN or investor name, date shown as `Dec 16, 2026` | | |
| ☐ | C2 | Dates on the connection pages | Follow the user's locale format | | |
| ☐ | C3 | Narrow / mobile width | Connection pages and the KRA review have no horizontal scroll | | |
| ☐ | C4 | Tenant isolation | The other fund's lookups don't use the test fund's login, and its admin can't see the connection | | |
| ☐ | C5 | Regression | A fund with no KRA connection gets the same KRA lookup, messages and review as before. CKYC lookups still work (same proxy) | | |
| ☐ | C6 | Empty state | Admin › KRA connections with no rows shows the standard empty list | | |
| ☐ | C7 | Looks like the rest of CapHive | The three connection screens match Admin › CKYC connections | | |
| ☐ | C8 | Direct link without the role | A fund admin pasting the edit or test URL is refused | | |
| ☐ | C9 | Support signed in as a client | Admin › KRA connections is refused | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout details | | |
| ☐ | C11 | Names with HTML | A KRA answer or fund named `<b>Test</b>` shows the tags as text | | |
| ☐ | C12 | Security events | Creating a connection and changing its password appear on Security Events with a sensible "What to do" | | |
| ☐ | C14 | Saved requests and responses | After a lookup with a wrong date of birth, a support user adding `?debug=true` sees both CVL responses in full; a fund user and the investor adding it see none | | |
| ☐ | C13 | Speed | A lookup answers in a few seconds; the connections list opens in under 2 s | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
