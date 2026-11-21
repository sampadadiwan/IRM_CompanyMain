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
  field names, a PAN or an investor id on the Account. They can't use the connection without changing their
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
  holding CapHive's investor id, the investor's **PAN / tax id** in an Account field, the primary **email** of a
  Contact on the Account, or the **exact name** (today's rule). Suggestions are still only saved when confirmed.
- **Inbound fields.** For won opportunities the admin picks the object (Opportunity by default), the field and
  value that mean "won", and which fields give the name, amount, currency, close date and owner of the draft
  commitment in Review.
- **Nothing changes for existing connections.** A connection with no mapping keeps today's behaviour exactly:
  CapHive's object and fields, exact names, the standard Opportunity fields.

### Key concepts

| Concept | What it is | Example |
|---|---|---|
| Field mapping | One CapHive figure → one field in the other system, and how it's written | Paid → `LP_Paid__c` (amount) |
| Target object | Where per-commitment records live in the other system | `Fund_Commitment__c` |
| External-id field | The field CapHive's id goes in, so a resend updates, not duplicates | `CapHive_Id__c` |
| Match key | A way to pair an investor with an Account | PAN in `PAN__c` |
| Inbound mapping | Which of their fields fill a draft commitment | Amount ← `Commitment_Amount__c` |
| Default mapping | Today's fixed fields, used until an admin saves a mapping | CapHive commitments object |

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
    A6 --> B1["B1 Match keys: PAN, then name"]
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
| B1 | Meera | Fields › Match keys | PAN in `PAN__c`, then exact name | Stores the order | "Match keys saved" |
| B2 | Meera | Matches › Suggest | Confirms | Suggests by PAN first | "18 suggested (16 by PAN, 2 by name)" |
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
  `Fund_Commitment__c` plus `PAN__c` on Account, so the whole flow can be shown without a real org.

## FAQ

| Question | Answer |
|---|---|
| Do existing firms need to do anything? | No. Without a saved mapping nothing changes. |
| Can two figures go to one field? | No; one field takes one figure. |
| Is the PAN sent to Salesforce? | Only when PAN is chosen as a match key, and only to look up Accounts in the firm's own org. |
