# Dynamics 365 setup for a firm (the CapHive commitment table)

CapHive keeps one **CapHive commitment** row per fund commitment, linked to each matched LP's account. A Dynamics 365
system customizer at the firm creates the table once, in a solution with the publisher prefix `cap`. Until the table
exists, CapHive can still match investors and fetch won opportunities; sending figures fails with "Install the
CapHive commitment table in Dynamics 365 first".

Design: `openspec/changes/crm-connectors-hubspot-dynamics/` (decisions A3–A6).

## 1. Create the table

make.powerapps.com › the firm's environment › Solutions › New solution (publisher prefix `cap`) › New › Table:

| Setting | Value |
|---|---|
| Display name / plural | CapHive commitment / CapHive commitments |
| Schema name | `cap_commitment` (Web API collection `cap_commitments`) |
| Primary column | CapHive id (`cap_caphiveid`, text, 40) |

## 2. Add the columns and the key

| Display name | Logical name | Data type | Notes |
|---|---|---|---|
| CapHive id | `cap_caphiveid` | Text (40) | primary column; CapHive writes `CH-<commitment id>` |
| Account | `cap_accountid` | Lookup → Account | the matched LP |
| Fund | `cap_fund` | Text (255) | |
| Folio | `cap_folio` | Text (80) | |
| Currency | `cap_currency` | Text (3) | the fund's currency, e.g. INR |
| Committed | `cap_committed` | Currency | major units |
| Called | `cap_called` | Currency | |
| Paid | `cap_paid` | Currency | verified payments |
| Unfunded | `cap_unfunded` | Currency | committed − called |
| Distributed | `cap_distributed` | Currency | |
| CapHive link | `cap_caphiveurl` | Text (255), format URL | opens the commitment in CapHive |

Then Keys › **New key** "CapHive id" on `cap_caphiveid`. This alternate key is how CapHive finds the same row on every
send (UpsertMultiple). Publish the solution. Add a CapHive commitments subgrid to the Account form.

## 3. Security role

Give the person who connects a role with Organization-level **Create / Read / Write** on CapHive commitment and
**Read** on Account, Contact, Opportunity and User. CapHive acts as that person.

## 4. Connect

Settings › Integrations › Dynamics 365: type the **org URL** (Settings › Session details, or the browser address bar:
`https://<yourorg>.crm.dynamics.com`, `crm4`, `crm8` … depend on the region) and click **Connect**. Microsoft asks the
person to sign in with their work account and to allow CapHive for that environment (an Entra administrator may need to
grant consent once for the tenant). Only `*.crm.dynamics.com`-style addresses are accepted; US government clouds are
not supported yet. Reconnecting must use the **same** environment.

## 5. Check from CapHive

Integrations › Dynamics 365 › Matches › **Check again** shows "Installed".

## Matching, Fields and won opportunities

- **Matches.** Suggest pairs investors with accounts of the same name; on the Fields tab you can add keys first:
  CapHive investor id or tax id in an account column (e.g. `cap_pan`), or a contact's email.
- **Fields tab.** Point figures at another table with an alternate key, or rename the columns. Option-set (choice)
  columns can't take text figures. Save checks every column against Dynamics 365 first.
- **Won opportunities.** By default opportunities with status **Won** (`statecode = 1`), read hourly and on Sync now,
  with their account (`parentaccountid`) and owner, into the Review tab. The amount is the **Actual revenue**
  (`actualvalue`); a firm that records commitments elsewhere (e.g. `cap_commitmentamount`) maps it on the Fields tab.

## Limits CapHive respects

Dataverse's service protection limits (6,000 requests per 5 minutes per user). CapHive sends up to 100 rows per
request and, on "too many requests", waits for the Retry-After Microsoft gives and retries.

## What CapHive never does

- Create, edit or delete accounts, contacts or opportunities.
- Delete CapHive commitment rows (after Disconnect they stay, as the firm's data).
