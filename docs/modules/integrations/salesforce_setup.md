# Salesforce setup for a firm (the CapHive commitment object, or the firm's own)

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

## Or use your own object and fields (Fields tab)

A firm that already keeps LP figures in Salesforce doesn't need the CapHive object. On the connection's
**Fields** tab (Integrations › Salesforce › Fields), a company admin:

1. **Figures sent to Salesforce.** Enters the object's API name (e.g. `Fund_Commitment__c`), clicks
   **Load fields**, picks the field CapHive writes its id into, and a field per figure (or "Not sent").
   - The object needs one **Text field marked External ID** (e.g. `CapHive_Id__c`). CapHive writes `CH-<commitment id>`
     into it, so each send updates the same record.
   - The Account link must be a **Lookup(Account)** field; amounts need Number or Currency fields; dates Date fields.
   - **Save** checks every field against Salesforce first and says what's wrong (e.g. "LP_Paid__c is a text field;
     Paid needs a number field"). **Reset to defaults** goes back to the CapHive object.
2. **How investors are matched to Accounts.** Up to four keys, tried in order: CapHive investor id (in an
   Account field), **tax id** (the investor's verified KYC tax id: PAN in India, EIN or SSN/TIN in the US, in an
   Account field; written any common way), a Contact's **email**, **exact name**. Suggest on the Matches tab uses
   them; nothing is matched until confirmed.
3. **Won deals fetched from Salesforce.** The object (Opportunity by default), what marks a deal as won
   (default `IsWon = true`, e.g. `StageName = Signed`), and which fields fill the draft commitment (e.g. the amount
   from `Commitment_Amount__c`).

Changing the object starts afresh: records already sent to the old object stay there, untouched.

## What CapHive never does

- Create, edit or delete Accounts, Contacts or Opportunities.
- Delete CapHive commitment records (after Disconnect they stay, as the firm's data).
