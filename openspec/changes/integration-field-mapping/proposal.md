# Integration Field Mapping (choose the fields, not the code): Proposal

> **Audience:** Business team, product, QA, support. Non-technical.
> **Companion documents:** [Design](design.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)
> **Part 1** of [`integration-configurability`](../integration-configurability/proposal.md). Builds on
> [`salesforce-connector`](../salesforce-connector/proposal.md) (send figures, fetch won opportunities, matches).
> Decided 2026-11-22: covers outbound figures, match keys and inbound fields; figures can go to any object the
> fund picks, with CapHive's own object staying the default.

> **Planning phase: no code changes.**

---

## Why

- Today CapHive's Salesforce connection only works one way: the fund must install **CapHive's own object**
  (CapHive commitments) in its Salesforce org, CapHive writes **fixed fields** on it, reads a **fixed set** of
  Opportunity fields, and pairs investors with Accounts by **exact name only**.
- Most funds already have their own way of keeping LP figures in Salesforce: their own custom object, their own
  field names, a tax id (PAN in India, EIN or SSN/TIN in the US) or an investor id on the Account. They can't use the connection without changing their
  org to fit CapHive, and a typo'd or renamed field is only found when a send fails.
- Every new system or field needs a developer. Mapping is the first step to setting systems up instead of
  coding them.

## What Changes

- **Outbound figures.** On the connection's new **Fields** tab an admin picks:
  - the **object** that holds one record per commitment (CapHive's object by default, or the fund's own);
  - the **external-id field** CapHive writes its commitment id into, so a send updates the same record every time;
  - for each CapHive figure (committed, called, paid, unfunded, distributed, fund, folio, currency, link…),
    the **field** it goes to, or none, and how it is written (amount in major units, a date, text, or a fixed value).
- **Checked when saved.** CapHive asks Salesforce for the object's fields and refuses a mapping that names a
  field that doesn't exist, can't be written, has the wrong type, or isn't an external id. The admin sees why
  in plain words before anything is sent.
- **Match keys.** Investors pair with Accounts by the keys the admin chooses, in order: an **external-id field**
  holding CapHive's investor id, the investor's **tax id** in an Account field (the KYC "Tax ID": a PAN for Indian
  investors, an EIN or SSN/TIN for US ones, written any common way, e.g. `12-3456789` or `123456789`), the primary **email** of a
  Contact on the Account, or the **exact name** (today's rule). Suggestions are still only saved when confirmed.
- **Inbound fields.** For won opportunities the admin picks the object (Opportunity by default), the field and
  value that mean "won", and which fields give the name, amount, currency, close date and owner of the draft
  commitment in Review.
- **Nothing changes for existing connections.** A connection with no mapping keeps today's behaviour exactly:
  CapHive's object and fields, exact names, the standard Opportunity fields.

### Key concepts

All examples follow one fund: **Alpha Capital**, whose LP **Sunrise Family Office** committed **₹5 crore** to
**Alpha Fund I** (folio AF1-014) and has paid **₹2 crore** so far. Alpha keeps its LP records in Salesforce on its
own object, "Fund Commitment", built by Alpha's Salesforce admin long before CapHive.

| Concept | What it is | Example |
|---|---|---|
| Field mapping | One CapHive figure → one field in the other system, and how it's written | CapHive's **Paid** (₹2,00,00,000) is written to Alpha's field **LP Paid (`LP_Paid__c`)** as the number 20000000. Its **Committed** (₹5 crore) goes to **LP Commitment (`LP_Commitment__c`)**; **Called** isn't mapped, so it isn't sent |
| Target object | The kind of Salesforce record that holds one row per commitment | Alpha's **Fund Commitment (`Fund_Commitment__c`)** object: Sunrise's Fund I commitment becomes one Fund Commitment record, linked to the Sunrise Account |
| External-id field | The field on that record where CapHive writes its own id for the commitment, so the next send finds and updates the same record instead of making a second one | Alpha adds a field **CapHive Id (`CapHive_Id__c`)**. The first send writes `CH-4512` into it; when Sunrise pays another ₹1 crore, CapHive looks up `CH-4512` and changes LP Paid on that same record to 30000000 |
| Match key | How CapHive works out which Salesforce Account is which CapHive investor | Sunrise's KYC tax id (its PAN, **AAACS1234F**) is also in the **PAN (`PAN__c`)** field of exactly one Account, "Sunrise Family Office (Mumbai)", so CapHive suggests that pair even though the names differ. For a US fund the same key reads the EIN: CapHive's **12-3456789** for "Oak Ridge Partners LLC" finds the Account whose **Tax ID (`Tax_ID__c`)** says `123456789`. An LP with no tax id falls back to matching by exact name |
| Inbound mapping | Which fields of a won deal in Salesforce fill the draft commitment CapHive puts in Review | Alpha records the commitment size in **Commitment Amount (`Commitment_Amount__c`)**, not Salesforce's standard Amount, and calls a won deal "Signed". So the draft for "Horizon Capital — Fund I" shows ₹3 crore from Commitment Amount, and only Signed deals are fetched |
| Default mapping | What CapHive uses until an admin saves a mapping: exactly today's fields | A firm that never opens the Fields tab keeps sending to CapHive's own object, **CapHive commitment (`CapHive_Commitment__c`)**, with Paid in `Paid__c`, Committed in `Committed__c` and so on, and matches by exact name, as it does today |

```mermaid
flowchart LR
    C["Connection"] --> F["Fields tab"]
    F --> O["Outbound: object, external id,<br/>figure → field"]
    F --> K["Match keys, in order"]
    F --> I["Inbound: object, won rule,<br/>field → draft"]
    O -->|"checked against<br/>the object's fields"| S["Send figures"]
    K --> M["Matches tab suggestions"]
    I --> R["Review items"]
```

## How It Works

A field mapping is a **translation table** kept on the connection. It never moves data by itself. It changes what
the existing **Send figures** and **Sync now** do, and which Accounts **Suggest** proposes. There are three tables,
one per job: **outbound** (CapHive to Salesforce), **match keys** (which Account is which LP) and **inbound**
(Salesforce to CapHive).

### 1. Setting up a mapping (once, by a company admin)

1. **Integrations › Salesforce › Fields.** With nothing saved, the tab shows today's defaults (CapHive's own
   object and fields), and that is what is used.
2. **Pick the object** (e.g. `Fund_Commitment__c`) and click **Load fields**. CapHive asks Salesforce to describe
   that object: every field's name, type, length, whether it's an external id, and what a lookup points to.
3. **Fill the table.** Each row is one CapHive figure, with a picker of that object's fields beside it:

   | CapHive figure | Their field | Written as |
   |---|---|---|
   | (CapHive id, always) | `CapHive_Id__c` (must be an external id) | `CH-4512` |
   | Account (matched) | `LP_Account__c` (must be a lookup to Account) | the Account's id |
   | Fund | `Fund_Name__c` | text |
   | Committed | `LP_Commitment__c` | number, major units |
   | Paid | `LP_Paid__c` | number, major units |
   | Called | none | not sent |
   | Fixed value | `Note__c` | "From CapHive" on every record |

4. **Save.** CapHive checks each row against the description it just read and refuses, in plain words, anything
   that wouldn't work. For example, Paid on a text field gets "LP_Paid__c is a text field; Paid needs a number
   field". Only a mapping that passes is stored.
5. **Match keys** and **inbound** are set the same way, on the same tab.

### 2. CapHive → Salesforce (when figures are sent)

```mermaid
sequenceDiagram
    participant E as CapHive event<br/>(payment, call approved, Send all)
    participant R as Commitment rows
    participant M as Outbound mapping
    participant SF as Salesforce
    E->>R: which commitments changed
    R->>R: values per commitment<br/>(committed, paid, fund, Account…)
    R->>M: translate
    M-->>R: {CapHive_Id__c: "CH-4512", LP_Paid__c: 20000000, …}
    R->>R: skip if identical to what was last sent
    R->>SF: upsert Fund_Commitment__c by CapHive_Id__c
    SF-->>R: created / updated, or the field it rejected
```

Sunrise Family Office pays ₹2 crore toward its ₹5 crore Fund I commitment:

| Step | What happens | With Sunrise |
|---|---|---|
| 1 | The payment fires the existing "remittance paid" event | Commitment 4512 changed |
| 2 | CapHive gathers the commitment's values | committed 50000000, paid 20000000, called 20000000, fund "Alpha Fund I", Account `001…SUN` |
| 3 | The **outbound mapping** renames and formats them; unmapped figures are dropped | `{CapHive_Id__c: "CH-4512", LP_Account__c: "001…SUN", Fund_Name__c: "Alpha Fund I", LP_Commitment__c: 50000000, LP_Paid__c: 20000000, Note__c: "From CapHive"}` |
| 4 | Unchanged since the last send? Skipped | Changed: paid went from 0 to 20000000 |
| 5 | One **upsert** to the mapped object, keyed by the external-id field: Salesforce updates the record with `CapHive_Id__c = CH-4512`, or creates it | The Fund Commitment record now shows LP Paid 2,00,00,000 |

Without a saved mapping, step 3 produces exactly today's record on CapHive's own object, so nothing changes.

### 3. Which Account is which LP (match keys)

Only matched LPs are sent, so matching comes first. **Suggest** tries the keys in the admin's order for each
unmatched LP and stops at the first key where exactly one Account answers:

| Key | CapHive side | Salesforce side | Sunrise |
|---|---|---|---|
| 1. Tax id | KYC tax id: PAN (India), EIN or SSN/TIN (US) | `PAN__c` on Account | `AAACS1234F` found on one Account → suggested "by tax id" |
| 2. Exact name | investor name | Account Name | (not needed) |

Suggestions are never saved by themselves; the admin confirms them, as today.

### 4. Salesforce → CapHive (Sync now and the daily fetch)

```mermaid
sequenceDiagram
    participant J as Fetch (Sync now / daily)
    participant M as Inbound mapping
    participant SF as Salesforce
    participant RV as Review list
    J->>M: object, won rule, fields
    M-->>J: SELECT Id, Name, Commitment_Amount__c, … FROM Opportunity<br/>WHERE StageName = 'Signed'
    J->>SF: query (only changes since the last fetch)
    SF-->>J: won deals
    J->>M: translate each deal
    M-->>J: {name, amount, close date, owner, Account}
    J->>RV: one review item per deal
    RV->>RV: admin accepts → draft investor + commitment (not approved)
```

Alpha's fundraising team marks "Horizon Capital — Fund I" as **Signed**, with **Commitment Amount** ₹3 crore:

| Step | What happens | With Horizon |
|---|---|---|
| 1 | The **inbound mapping** builds the query: its object, its won rule, the fields it maps | `… FROM Opportunity WHERE StageName = 'Signed'`, reading `Commitment_Amount__c` for the amount |
| 2 | Salesforce returns the deals changed since the last fetch | Horizon's deal |
| 3 | Each deal is translated into a review item's fields | name "Horizon Capital — Fund I", amount 30000000, close date, owner, Account |
| 4 | An admin accepts it in **Review**, as today | A draft investor and commitment, onboarding not completed |

Without a saved mapping, the query is today's (`IsWon = true`, standard Amount), so nothing changes.

## Workflow Journey

**Who is involved**

| Person | Role | What they do here |
|---|---|---|
| Meera Shah | Alpha Capital, company admin | Sets up the mapping, confirms matches |
| Alpha's Salesforce admin | In Salesforce | Owns the `Fund_Commitment__c` object and its fields |

```mermaid
flowchart TD
    A1["A1 Meera opens Fields"] --> A2["A2 Picks object + external id"]
    A2 --> A3["A3 Maps figures to fields"]
    A3 --> A4{"A4 Valid against<br/>Salesforce?"}
    A4 -->|"no"| A5["A5 Sees why; fixes"]
    A5 --> A3
    A4 -->|"yes"| A6["A6 Saved"]
    A6 --> B1["B1 Match keys: tax id, then name"]
    B1 --> B2["B2 Matches › Suggest › Confirm"]
    B2 --> B3["B3 Send all figures"]
    B3 --> B4["B4 Records appear on Fund_Commitment__c"]
```

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | Meera | Integrations › Salesforce › **Fields** | Opens the tab | Lists today's default mapping | "Using CapHive's default fields" |
| A2 | Meera | Fields › Outbound | Picks `Fund_Commitment__c`, external id `CapHive_Id__c` | Reads the object's fields from Salesforce | The field pickers fill with that object's fields |
| A3 | Meera | Fields › Outbound | Paid → `LP_Paid__c`, Committed → `LP_Commitment__c`, Fund → `Fund_Name__c`; Account lookup → `LP_Account__c` | — | — |
| A4/A5 | Meera | Save | Saves | Checks each field | "LP_Paid__c is a text field; a figure needs a number field" |
| A6 | Meera | Save | Saves after fixing | Stores the mapping | "Field mapping saved (7 fields)" |
| B1 | Meera | Fields › Match keys | Tax id in `PAN__c`, then exact name | Stores the order | "Match keys saved" |
| B2 | Meera | Matches › Suggest | Confirms | Suggests by tax id first | "18 suggested (16 by tax id, 2 by name)" |
| B3 | Meera | Send all figures | — | Upserts by `CapHive_Id__c` on `Fund_Commitment__c` | "Delivered · 20 sent" |

## What This Feature Does NOT Cover

- Other systems' mapping (Dynamics, HubSpot): the model is generic; only Salesforce gets the screen here.
- Formulas or scripts in a mapping: transforms are a fixed list.
- Writing totals onto the Account itself (decided: per-commitment records on an object the fund picks).
- Xero's account → KPI mapping: it stays as built (values to KPIs, a different thing from field names).
- Reading back what's in Salesforce or re-sending edited records (part 4 of the umbrella).

## Validation Rules

- A mapped field must exist on the object, be writable (outbound) or readable (inbound), and have a compatible
  type: amounts → number/currency fields; dates → date fields; text → text fields; the Account → a lookup to Account.
- The external-id field must be marked external id in Salesforce.
- Field and object names must look like Salesforce API names; anything else is refused before Salesforce is asked.
- At least one figure and the external id must be mapped for a custom outbound object.
- At least one match key; the inbound object needs a name and an amount field.

## Behavior Rules

- No mapping saved → today's behaviour, byte for byte.
- A saved mapping is used by the next send, Send all and fetch; changing it doesn't resend by itself.
- Changing the outbound object or external id starts afresh: records already sent to the old object are left there.
- Match keys only change suggestions; existing matches stay.
- A field removed in Salesforce after saving makes the next send fail with the field's name (as today's errors).

## Resolved Design Decisions

| Question | Decision |
|---|---|
| Where do figures go? | Any object the fund picks, with an external-id field; CapHive's object stays the default |
| Which mappings first? | Outbound figures, match keys and inbound fields |
| Who sets it up? | A company admin, on the connection (decided for the umbrella) |
| Checked when? | On save, against Salesforce's own description of the object |

## Capabilities

### New Capabilities
- none.

### Modified Capabilities
- `integrations/field-mapping` (from `xero-connector`): adds field-level mapping of CapHive records to another
  system's objects, match keys and inbound field mapping.
- `integrations/crm-matching` (from `salesforce-connector`): suggestions use the configured match keys.

## Impact

- New table `integration_field_mappings`; connection settings gain the outbound/inbound object and match keys.
- Salesforce send, Send all, fetch and suggestions read the mapping; defaults reproduce today's fields.
- Simulated Salesforce: richer "describe" (external id, type, length, lookups) and a sample custom object
  `Fund_Commitment__c` plus `PAN__c` and `Tax_ID__c` on Account, so the whole flow can be shown without a real org.

## FAQ

| Question | Answer |
|---|---|
| Do existing firms need to do anything? | No. Without a saved mapping nothing changes. |
| Can two figures go to one field? | No; one field takes one figure. |
| Is the tax id sent to Salesforce? | Only when tax id is chosen as a match key, and only to look up Accounts in the firm's own org. |
| Does the tax id key work outside India? | Yes. It reads the KYC "Tax ID" (PAN in India; EIN or SSN/TIN in the US), asks Salesforce for each common way of writing it, and compares letters and digits only. |
