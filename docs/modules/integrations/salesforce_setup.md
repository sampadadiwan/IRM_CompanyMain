# Salesforce setup for a firm (the CapHive commitment object)

CapHive keeps one **CapHive commitment** record per fund commitment on each matched LP's Account. A
Salesforce admin at the firm creates the object once. Until then, CapHive can still match investors and
fetch won opportunities; sending figures waits, and the connection's Matches tab says
"Install the CapHive commitment object in Salesforce first".

## 1. Create the object

Setup › Object Manager › Create › Custom Object:

| Setting | Value |
|---|---|
| Label / Plural | CapHive Commitment / CapHive Commitments |
| Object Name | `CapHive_Commitment` (API name `CapHive_Commitment__c`) |
| Record Name | Auto Number `CHC-{0000}` |
| Allow Reports | On |

## 2. Add the fields

| Field label | API name | Type | Notes |
|---|---|---|---|
| CapHive Id | `CapHive_Id__c` | Text(40), **External ID**, **Unique** | CapHive writes by this id (`CH-<commitment id>`) |
| Account | `Account__c` | Lookup(Account) | the matched LP |
| Fund | `Fund__c` | Text(255) | |
| Folio | `Folio__c` | Text(80) | |
| Currency | `Currency__c` | Text(3) | the fund's currency, e.g. INR |
| Committed | `Committed__c` | Number(16, 2) | major units |
| Called | `Called__c` | Number(16, 2) | |
| Paid | `Paid__c` | Number(16, 2) | verified payments |
| Unfunded | `Unfunded__c` | Number(16, 2) | committed − called |
| Distributed | `Distributed__c` | Number(16, 2) | |
| CapHive link | `CapHive_URL__c` | URL(255) | opens the commitment in CapHive |

## 3. Show it on Accounts

Account page layout › Related Lists › add **CapHive Commitments** with Fund, Folio, Currency, Committed,
Called, Paid, Unfunded.

## 4. Permissions

Give the CapHive integration user (the person who clicks Connect) **Read / Create / Edit** on CapHive
Commitment and **Read** on Account and Opportunity. Everyone else: Read.

## 5. Check from CapHive

Settings › Integrations › Salesforce › Matches › **Check again** shows "Installed".

## What CapHive never does

- Create, edit or delete Accounts, Contacts or Opportunities.
- Delete CapHive commitment records (after Disconnect they stay, as the firm's data).
