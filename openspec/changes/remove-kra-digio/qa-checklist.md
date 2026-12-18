# Remove KRA lookups via Digio — Manual QA Checklist

> **Audience:** Testers running the change by hand on a deployed build.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail. Row IDs match the design's worked examples.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

The message, referred to below as **the message**:
"KRA isn't set up for this fund yet. Fill the KYC by hand, and ask CapHive support to connect the fund's KRA account."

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
| Environment | Staging (India) |
| Accounts | CapHive super user; a fund admin in each fund below |
| Funds | Fund A: KRA on, KRA connection Connected. Fund B: KRA on, no KRA connection |
| Second entity | A user in a fund that is neither A nor B |
| Seed data | A PAN and date of birth known to CVL, from the team. In Fund B, a KYC whose KRA record was fetched before this release, if one exists |
| Background work | None. To connect a fund: Admin › KRA connections › **Test connection** (a developer may need to allow UAT on staging) |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Connected fund is unchanged | Fund A | 1. New KYC 2. Enter PAN and date of birth 3. **Next** | The KRA record is shown, as before the release | | |
| ☐ | H2 | KRA switches on with no provider | Super user; a fund with KRA off and no FI code | 1. Admin › the fund › switch KRA on, save 2. Open its Entity settings | Saves. There is no **KRA service provider** field | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Connection not tested or failed | Fund A | 1. Change the connection's password to a wrong one, save 2. Look up a new PAN 3. Click **Test connection** so it fails 4. Look up again | **The message**, both times. Put the password back and test afterwards | | |
| ☐ | E2 | No Server IP | A developer prepares a Connected connection with no Server IP | 1. Look up | **The message** | | |
| ☐ | E3 | UAT connection on production | Not testable by hand on production | Confirm with a developer that the automated scenario E3 passed | Passed | | |
| ☐ | E4 | Old record still usable | Fund B, a KYC with a KRA record from before the release | 1. Open the KYC's KRA data 2. **Use selected** | Values are shown and copied into the KYC | | |
| ☐ | E5 | Fresh answer still shown | Fund A, a lookup done under 10 minutes ago | 1. Break the connection as in E1 step 1 2. Re-open the KRA step for that KYC | The saved answer is shown, not the message | | |
| ☐ | E6 | Works once connected | Fund B, after a lookup that showed the message | 1. Connect Fund B and test it 2. Look up the same KYC again | The KRA record comes back | | |
| ☐ | E7 | PAN and bank checks untouched | Any fund with PAN and bank verification on | 1. Verify a PAN card 2. Verify a bank account | Both behave as before | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | No connection | Fund B, new KYC | 1. Enter PAN and date of birth 2. **Next** | **The message**. No **Try again**. **Continue without KRA data** works. No email sent | | |
| ☐ | X2 | API lookup | A developer with an API login for Fund B | Ask them to send a KRA lookup | 422, `kra_failed`, **the message** | | |
| ☐ | X3 | Re-fetch | Fund B, a KYC with an old KRA record; super user | 1. **Re-fetch** 2. Force re-fetch as support | **The message** both times. The old record is unchanged | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | New KYC, Fund B | Enter PAN and date of birth, **Next** | The KRA step with **the message** | | |
| ☐ | J1.2 | KRA step | Look for a retry form | No **Try again**, no PAN / date of birth retry fields | | |
| ☐ | J1.3 | KRA step | **Continue without KRA data** | The KYC form, ready to fill by hand | | |
| ☐ | J2.1 | Admin › Entity settings | Open the edit form | No **KRA service provider** field | | |

---

## Role Sweep

No roles or permissions change.

| ID | Screen / action | Fund admin | Employee with KYC access | Investor on a KYC link | Other-entity user |
|---|---|---|---|---|---|
| R1 | KRA step, Fund B: sees the message | | | | ✗ expected |
| R2 | KRA step, Fund A: lookup works | | | | ✗ expected |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails | None is sent for "not set up" | | |
| ☐ | C2 | Dates on changed screens | N/A — no dates added | | |
| ☐ | C3 | Narrow / mobile width | The message wraps; buttons reachable | | |
| ☐ | C4 | Tenant isolation | The other fund's user can't open Fund A's or B's KYC | | |
| ☐ | C5 | Regression on modified screens | Fund A's KRA step and the Entity settings form work as before | | |
| ☐ | C6 | Empty states | The KRA step with no record shows the message, not a blank panel | | |
| ☐ | C7 | Looks like the rest of CapHive | The message uses the KRA step's existing warning box | | |
| ☐ | C8 | Direct link without the role | Pasting Fund A's KRA step URL as the other fund's user is refused | | |
| ☐ | C9 | Support signed in as a client | N/A — no privileged action added | | |
| ☐ | C10 | Maker can't approve their own change | N/A — no money or payout fields | | |
| ☐ | C11 | Names with HTML | N/A — the message shows no names | | |
| ☐ | C12 | Security events | N/A — no privileged action added | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
