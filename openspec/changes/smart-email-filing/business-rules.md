# Smart Email Filing — Business Rules (worked examples)

> Companion to [design.md](design.md). Each row is exactly one Cucumber scenario.
> **H** = happy path · **E** = edge case · **X** = error case.

## Contents
- [Shared setup](#shared-setup)
- [1. Receiving and matching](#1-receiving-and-matching--phase-1)
- [2. Needs Filing and moving](#2-needs-filing-and-moving--phase-1)
- [3. Confirmations](#3-confirmations--phase-2)
- [4. Record addresses](#4-record-addresses--phase-3)
- [5. Save replies](#5-save-replies--phase-4)

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Firm | Acme Capital | Filing name `acme` |
| Admin | Anita | Company admin |
| Employee | Ravi | Can see Meera, not Oak Trust |
| Stakeholder | Meera Shah | Contact `meera@shah.in`; one KYC |
| Stakeholder | Oak Trust | Main email `accounts@oaktrust.com` |
| Other firm | Birch Partners | Own admin |

## 1. Receiving and matching — phase 1
Feature: `features/integrations/email_filing/receiving.feature`

| # | Scenario | Given | When | Then | Spec scenario |
|---|---|---|---|---|---|
| H1 | Forward to a stakeholder | Setup | Ravi forwards Meera's "Address change" | Filed to Meera with its file | One stakeholder |
| H2 | KYC mentioned | Meera has one KYC | Ravi forwards "Signed KYC form" | Filed to her KYC | KYC mentioned |
| H3 | Set the firm name | Anita signed in | Saves `acme` | Full address shown | Choose a firm address |
| E1 | CC and BCC | Setup | Ravi emails Meera, firm address in CC / BCC | Filed to Meera | Address in CC or BCC |
| E2 | Two KYCs | Meera has two | "Signed KYC form" | Waits; both suggested | Not certain |
| E3 | Two stakeholders | Both in the email | Ravi forwards | Waits; both suggested | Not certain |
| E4 | Same domain only | From `legal@oaktrust.com` | Anita forwards | Waits; Oak Trust suggested | Not certain |
| E5 | Outside sender | Setup | Meera writes to the firm address | Waits; Meera suggested | Not certain |
| E6 | No access | Ravi can't see Oak Trust | Ravi forwards its email | Waits; not named to Ravi | Not certain |
| E7 | Delivered twice | Already saved | Same message again | One copy | Repeat delivery |
| E8 | File name says KYC | `KYC_form.pdf`, plain subject | Ravi forwards | Filed to the KYC | KYC mentioned |
| E9 | KYC mentioned, no KYC | Meera has none | "KYC form" | Waits; Meera suggested | Not certain |
| E28 | Read the email | A plain-text email waits | Anita opens it | The whole message on its own lines, addresses included; no scripts or remote images | Not permitted |
| E29 | The bell menu | Anita is a company admin, Ravi is not, Meera is an investor | Each opens the bell | Anita: Needs Filing and All Incoming Emails. Ravi: Needs Filing. Meera: neither | Not permitted |
| E30 | Filter all emails | One email is filed on Meera, one waits | Anita filters by subject, stakeholder, where or how it was filed, or date | Only the matching emails; a clear message when none match | Not permitted |
| E31 | How it works | Ravi is on Needs Filing | Ravi clicks How it works | A popup with the steps, the firm's address and the matching rules in the order they are checked | Not permitted |
| E32 | Delete a filed email | Filed on Meera, Ravi is not an admin | Ravi deletes it | Gone, and Ravi is back on Meera's page | Not permitted |
| E33 | Moved files change hands | A file on Meera is shared with her | Anita moves the email to Oak Trust | Meera can no longer open the file | Not permitted |
| E34 | A merged stakeholder | Oak Trust was merged into another stakeholder | Ravi forwards an email from its old primary email | It waits; nothing is filed on the merged one | Not permitted |
| E35 | An older mailbox value | The firm's value is Incoming@MyEntity.com | An admin saves another setting | Saved | Not permitted |
| E36 | A group company | Acme belongs to a group; an email is on Meera | The group's admin opens her Emails tab | The email is listed | Not permitted |
| X1 | Forged staff sender | From Ravi, DKIM pass for `evil.com` | Arrives | Waits | Not certain |
| X2 | Bad firm name | Taken by a firm / a deal / digits only / record shape | Save | Refused with the reason | Name not available |
| X3 | Unknown address | Nobody uses it | Arrives | Nothing saved; logged; accepted | Not certain |
| X4 | Verification off | Not enforced | Ravi forwards | Waits; no addresses shown | Verification not enforced |
| X5 | Automatic message | Out-of-office | Arrives | Ignored | No confirmation |

## 2. Needs Filing and moving — phase 1
Feature: `features/integrations/email_filing/needs_filing.feature`

| # | Scenario | Given | When | Then | Spec scenario |
|---|---|---|---|---|---|
| H4 | Use a suggestion | E2 waiting | Anita clicks a KYC | Filed with its file; row gone | File from the list |
| H5 | Choose a record | Waiting email | Anita uses "File…" | Filed there | File from the list |
| H6 | Move | Filed to Meera | Anita moves it to Oak Trust | Email and file only on Oak Trust | Move |
| E10 | Employee's list | One from Ravi, one from Anita | Ravi opens the list | Sees only his | Not permitted |
| E11 | Shared sender folder | Two emails from Meera | One is moved | The other keeps its file | Move |
| E12 | Already there | Same message on the target | Move | Refused, says why | Move |
| E13 | Empty list | None waiting | Open | "Nothing waiting" | File from the list |
| E14 | Delete a waiting email | Waiting | Anita deletes | Gone with its file | File from the list |
| X6 | Other firm | Birch admin | Direct request to view / file | Refused | Not permitted |
| X7 | Hidden record | Ravi | Direct request to file to Oak Trust | Refused | Not permitted |
| X8 | Someone else's waiting email | Ravi | Opens Anita's by link | Refused | Not permitted |

## 3. Confirmations — phase 2
Feature: `features/integrations/email_filing/confirmations.feature`

| # | Scenario | Given | When | Then | Spec scenario |
|---|---|---|---|---|---|
| H7 | Filed | H1 | Saved | Ravi gets "Filed: …" with View and Move links | Confirmation |
| H8 | Needs filing | E2 | Saved | Ravi gets "Needs filing: …" with the reason | Confirmation |
| E15 | Job runs twice | H7 sent | Runs again | One email | Confirmation |
| E16 | Outside sender | E5 | Saved | No confirmation | No confirmation |
| E17 | No access | E6 | Saved | Does not name Oak Trust | Confirmation |

## 4. Record addresses — phase 3
Feature: `features/integrations/email_filing/record_addresses.feature`

| # | Scenario | Given | When | Then | Spec scenario |
|---|---|---|---|---|---|
| H9 | Show and use it | KYC page | Ravi picks it in the "+" menu; Meera emails the address | On the KYC's Emails tab | Email to a record address |
| E18 | Every record type | Stakeholder, commitment, fund | Email each address | Each filed | Email to a record address |
| E19 | Two addresses | Email to KYC and commitment | Arrives | Filed to both | Email to a record address |
| E20 | New address | Replaced | Email the old one | Waits; KYC suggested | Replaced or guessable address |
| E21 | Old-style address | `individual_kyc.23@…` | Arrives | Waits; KYC suggested | Replaced or guessable address |
| E22 | Investor view | Meera signed in | Opens her KYC | No menu item, tab or filed files | Not permitted |
| E27 | Filing off | Verification off | Ravi opens the "+" menu | "Email to this record" is greyed out; its tooltip says why | Email to a record address |
| X9 | Direct request | Birch admin | Asks for the KYC's address | Refused | Not permitted |

## 5. Save replies — phase 4
Feature: `features/integrations/email_filing/save_replies.feature`

| # | Scenario | Given | When | Then | Spec scenario |
|---|---|---|---|---|---|
| H10 | KYC notification, on | Ticked | Sent, Meera replies | Reply-to has both addresses; reply on the KYC | Option on |
| H11 | Fund notification, on | Ticked | Sent for a commitment | Reply-to has the commitment's address | Option on |
| E23 | Off | Not ticked | Sent | Reply-to unchanged | Option off |
| E24 | Not offered | A notification whose record has no Emails tab (secondary sale) | Open the form | No checkbox | Option off |
| E25 | Sandbox | Firm in sandbox | Sent | Reply-to unchanged | Option off |
| E26 | Call and distribution notices | Ticked on each | Sent for Meera's payment | Reply-to has the address of her commitment | Option on |

**Counts:** H 11 · E 36 · X 9 = 56 scenarios.
