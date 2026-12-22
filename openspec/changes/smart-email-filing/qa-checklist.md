# Smart Email Filing — Manual QA Checklist

> **Audience:** Testers on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

**ID legend:** **H** happy path · **E** edge case · **X** error case · **J** journey step · **R** role sweep · **C** cross-cutting

## Contents
- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging, with incoming email verification on |
| Accounts | Anita (company admin), Ravi (employee who can see Meera only), Meera (investor) |
| Second entity | An admin at another firm |
| Seed data | Meera Shah with one KYC and a contact; Oak Trust with a main email |
| Mailboxes | Real ones for Ravi and Meera; send real emails |
| Background work | Confirmations arrive within about a minute |
| Ask a developer | X1, X4, X5 and E15 need a simulated email |

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Forward to a stakeholder | Setup | Ravi forwards Meera's "Address change" | Filed to Meera with its file | | |
| ☐ | H2 | KYC mentioned | Meera has one KYC | Ravi forwards "Signed KYC form" | Filed to her KYC | | |
| ☐ | H3 | Set the firm name | Anita signed in | Saves `acme` | Full address shown | | |
| ☐ | H4 | Use a suggestion | E2 waiting | Anita clicks a KYC | Filed with its file; row gone | | |
| ☐ | H5 | Choose a record | Waiting email | Anita uses "File…" | Filed there | | |
| ☐ | H6 | Move | Filed to Meera | Anita moves it to Oak Trust | Email and file only on Oak Trust | | |
| ☐ | H7 | Filed | H1 | Saved | Ravi gets "Filed: …" with View and Move links | | |
| ☐ | H8 | Needs filing | E2 | Saved | Ravi gets "Needs filing: …" with the reason | | |
| ☐ | H9 | Show and use it | KYC page | Ravi picks it in the "+" menu; Meera emails the address | On the KYC's Emails tab | | |
| ☐ | H10 | KYC notification, on | Ticked | Sent, Meera replies | Reply-to has both addresses; reply on the KYC | | |
| ☐ | H11 | Fund notification, on | Ticked | Sent for a commitment | Reply-to has the commitment's address | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | CC and BCC | Setup | Ravi emails Meera, firm address in CC / BCC | Filed to Meera | | |
| ☐ | E2 | Two KYCs | Meera has two | "Signed KYC form" | Waits; both suggested | | |
| ☐ | E3 | Two stakeholders | Both in the email | Ravi forwards | Waits; both suggested | | |
| ☐ | E4 | Same domain only | From `legal@oaktrust.com` | Anita forwards | Waits; Oak Trust suggested | | |
| ☐ | E5 | Outside sender | Setup | Meera writes to the firm address | Waits; Meera suggested | | |
| ☐ | E6 | No access | Ravi can't see Oak Trust | Ravi forwards its email | Waits; not named to Ravi | | |
| ☐ | E7 | Delivered twice | Already saved | Same message again | One copy | | |
| ☐ | E8 | File name says KYC | `KYC_form.pdf`, plain subject | Ravi forwards | Filed to the KYC | | |
| ☐ | E9 | KYC mentioned, no KYC | Meera has none | "KYC form" | Waits; Meera suggested | | |
| ☐ | E10 | Employee's list | One from Ravi, one from Anita | Ravi opens the list | Sees only his | | |
| ☐ | E28 | Read the email | A plain-text email waits | Anita opens it | The whole message on its own lines, addresses included; no scripts or remote images | | |
| ☐ | E29 | The bell menu | Anita is a company admin, Ravi is not, Meera is an investor | Each opens the bell | Anita: Needs Filing and All Incoming Emails. Ravi: Needs Filing. Meera: neither | | |
| ☐ | E30 | Filter all emails | One email is filed on Meera, one waits | Anita filters by subject, stakeholder, where or how it was filed, or date | Only the matching emails; a clear message when none match | | |
| ☐ | E31 | How it works | Ravi is on Needs Filing | Ravi clicks How it works | A popup with the steps, the firm's address and the matching rules in the order they are checked | | |
| ☐ | E32 | Delete a filed email | Filed on Meera, Ravi is not an admin | Ravi deletes it | Gone, and Ravi is back on Meera's page | | |
| ☐ | E33 | Moved files change hands | A file on Meera is shared with her | Anita moves the email to Oak Trust | Meera can no longer open the file | | |
| ☐ | E34 | A merged stakeholder | Oak Trust was merged into another stakeholder | Ravi forwards an email from its old primary email | It waits; nothing is filed on the merged one | | |
| ☐ | E35 | An older mailbox value | The firm's value is Incoming@MyEntity.com | An admin saves another setting | Saved | | |
| ☐ | E36 | A group company | Acme belongs to a group; an email is on Meera | The group's admin opens her Emails tab | The email is listed | | |
| ☐ | E11 | Shared sender folder | Two emails from Meera | One is moved | The other keeps its file | | |
| ☐ | E12 | Already there | Same message on the target | Move | Refused, says why | | |
| ☐ | E13 | Empty list | None waiting | Open | "Nothing waiting" | | |
| ☐ | E14 | Delete a waiting email | Waiting | Anita deletes | Gone with its file | | |
| ☐ | E15 | Job runs twice | H7 sent | Runs again | One email | | |
| ☐ | E16 | Outside sender | E5 | Saved | No confirmation | | |
| ☐ | E17 | No access | E6 | Saved | Does not name Oak Trust | | |
| ☐ | E18 | Every record type | Stakeholder, commitment, fund | Email each address | Each filed | | |
| ☐ | E19 | Two addresses | Email to KYC and commitment | Arrives | Filed to both | | |
| ☐ | E20 | New address | Replaced | Email the old one | Waits; KYC suggested | | |
| ☐ | E21 | Old-style address | `individual_kyc.23@…` | Arrives | Waits; KYC suggested | | |
| ☐ | E22 | Investor view | Meera signed in | Opens her KYC | No menu item, tab or filed files | | |
| ☐ | E23 | Off | Not ticked | Sent | Reply-to unchanged | | |
| ☐ | E24 | Not offered | A notification whose record has no Emails tab (secondary sale) | Open the form | No checkbox | | |
| ☐ | E25 | Sandbox | Firm in sandbox | Sent | Reply-to unchanged | | |
| ☐ | E26 | Call and distribution notices | Ticked on each | Sent for Meera's payment | Reply-to has the address of her commitment | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | Forged staff sender | From Ravi, DKIM pass for `evil.com` | Arrives | Waits | | |
| ☐ | X2 | Bad firm name | Taken by a firm / a deal / digits only / record shape | Save | Refused with the reason | | |
| ☐ | X3 | Unknown address | Nobody uses it | Arrives | Nothing saved; logged; accepted | | |
| ☐ | X4 | Verification off | Not enforced | Ravi forwards | Waits; no addresses shown | | |
| ☐ | X5 | Automatic message | Out-of-office | Arrives | Ignored | | |
| ☐ | X6 | Other firm | Birch admin | Direct request to view / file | Refused | | |
| ☐ | X7 | Hidden record | Ravi | Direct request to file to Oak Trust | Refused | | |
| ☐ | X8 | Someone else's waiting email | Ravi | Opens Anita's by link | Refused | | |
| ☐ | E27 | Filing off | Verification off | Ravi opens the "+" menu | "Email to this record" is greyed out; its tooltip says why | | |
| ☐ | X9 | Direct request | Birch admin | Asks for the KYC's address | Refused | | |

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | Edit Entity | Type `acme`, save, Copy | Full address copied | | |
| ☐ | J1.2 | Email app | Forward Meera's email to it | Confirmation arrives | | |
| ☐ | J1.3 | Confirmation | Click "Wrong place? Move it" | Move popup after sign-in | | |
| ☐ | J2.1 | Stakeholders › Needs Filing | Open | Count, explainer, reasons, suggestions | | |
| ☐ | J2.2 | Needs Filing | Click a suggestion | Row goes, page stays | | |
| ☐ | J3.1 | KYC › Email to this record | Open, Copy | Address and warning text | | |
| ☐ | J3.2 | KYC › Emails | Open the tab | The email and how it was filed | | |
| ☐ | J4.1 | Custom notification, step 4 | Tick "Save replies to the record" | Shown in step 5's summary | | |

## Role Sweep

✓ allowed · ✗ refused

| ID | Screen / action | Company admin | Employee | Investor | Other firm |
|---|---|---|---|---|---|
| R1 | Needs Filing list | ✓ all | ✓ own only | ✗ | ✗ |
| R2 | File or move | ✓ | ✓ records they can see | ✗ | ✗ |
| R3 | Emails tab, record address | ✓ | ✓ records they can see | ✗ | ✗ |
| R4 | Set the firm address | ✓ | ✗ | ✗ | ✗ |

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Confirmation email | Right person, links work, date like `Dec 22, 2026` | | |
| ☐ | C2 | Screen dates | Follow the user's locale | | |
| ☐ | C3 | Mobile width | Buttons reachable | | |
| ☐ | C4 | Other firm, direct link | Refused | | |
| ☐ | C5 | Add-ins, deal emails, other notifications | Work as before | | |
| ☐ | C6 | Empty states | Sensible message | | |
| ☐ | C7 | Tooltips and help text | Every item in design.md "Help on every screen" is there | | |
| ☐ | C8 | User guide | Guide icon opens the new guide; its FAQs match the screens | | |
| ☐ | C9 | Subject containing `<b>Test</b>` | Shown as text | | |

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
