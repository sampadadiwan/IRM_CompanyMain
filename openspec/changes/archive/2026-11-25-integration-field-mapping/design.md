# Integration Field Mapping: Design

> **Companions:** [Proposal](proposal.md) · [Business rules](business-rules.md) · [Tasks](tasks.md) · [LLD](lld.md)

> **Planning phase: no code changes.**

## 1. The idea

Today three things are hard-coded in the Salesforce connector:
- **what is sent:** `SalesforceCommitmentRows` builds a fixed hash for `CapHive_Commitment__c`;
- **what is read:** `SalesforceProvider#won_query` and `#opportunity_fields`;
- **how investors pair with Accounts:** `IntegrationMatcher` compares exact names.

This change makes each of them **data on the connection**. A mapping is a list of rows (CapHive field → their
field, transform) plus a few settings (object, external id, won rule, match keys). The connector reads the
**effective mapping**: the saved one, or the defaults, which reproduce today's fields exactly. A saved mapping
is checked against Salesforce's own description of the object before it is stored.

```mermaid
flowchart LR
    CAT["① Field catalogue<br/><i>CapHive fields per direction,<br/>kind, today's default</i>"] --> EFF
    MAP["② Saved mapping<br/><i>rows + settings</i>"] --> EFF["③ Effective mapping<br/><i>saved, else defaults</i>"]
    CHK["④ Check<br/><i>describe the object,<br/>names, types, external id</i>"] -->|"guards"| MAP
    EFF --> OUT["⑤ Send<br/><i>rows for any object</i>"]
    EFF --> KEYS["⑥ Match keys<br/><i>external id, tax id, email, name</i>"]
    EFF --> IN["⑦ Fetch<br/><i>query + draft fields</i>"]
    UI["⑧ Fields tab"] --> CHK
    SIM["⑨ Simulated Salesforce<br/><i>fuller describe,<br/>Fund_Commitment__c, PAN__c, Tax_ID__c</i>"] -.-> CHK
```

### Walkthrough

Alpha keeps LP figures on `Fund_Commitment__c` (lookup `LP_Account__c` to Account, external id `CapHive_Id__c`,
numbers `LP_Commitment__c`, `LP_Paid__c`), and investors' PANs on Account `PAN__c` (a US fund would keep EINs in, say, `Tax_ID__c`).

| # | What happens | Behind the scenes | Result |
|---|---|---|---|
| 1 | Meera opens Fields | ③ no saved rows → defaults | "Using CapHive's default fields" |
| 2 | Picks `Fund_Commitment__c`, Load fields | ⑨/real describe | pickers list that object's fields |
| 3 | Maps; `LP_Paid__c` was a Text field; Save | ④ type check | "LP_Paid__c is a text field; Paid needs a number field" |
| 4 | Fixes; Save | ④ passes; ② stored | "Field mapping saved (6 fields)" |
| 5 | Match keys tax id (`PAN__c`), then name | ② settings | — |
| 6 | Matches › Suggest | ⑥ one SOQL per key per 100 investors | 16 by tax id, 2 by name |
| 7 | Send all figures | ⑤ upsert `Fund_Commitment__c` by `CapHive_Id__c` | 20 records on their object |

## 2. Design decisions

| # | Decision | Why |
|---|---|---|
| D1 | Rows in `integration_field_mappings` (direction, caphive_field, external_field, transform, fixed_value); object, external id, won rule, match keys in the connection's `settings["field_mapping"]` | Rows are validated and listed; settings are one-per-connection |
| D2 | A **field catalogue** per direction names every CapHive field, its kind (amount, text, date, lookup, id) and today's Salesforce field | One source for the UI, the checker and the defaults |
| D3 | **Effective mapping** = saved rows, else the catalogue's defaults; defaults produce today's hash key-for-key | No behaviour change, and no mass resend: fingerprints stay identical (E1) |
| D4 | **Checked on save** against `describe(object)`: exists, writable/readable, type compatible, external id flag, lookup to Account | Typos and type mistakes caught before a send |
| D5 | Object and field names must match `\A[A-Za-z][A-Za-z0-9_]{0,79}\z`; inbound fields may add one relationship level (`Owner.Name`, `Account.Name`); checked before Salesforce is called; SOQL is built only from checked names | Field names are interpolated into SOQL: injection guard |
| D6 | Match keys: an ordered list of `{key, field}` from external id, tax id, email, name; each key one SOQL per 100 investors; first unambiguous hit wins; still only suggestions | Most funds keep a tax id or an id; exact names stay the fallback |
| D7 | Tax id = the verified KYC's tax-id column (`investor_kycs.PAN`, labelled "Tax ID" in en-US, "PAN / Tax ID" in en): a PAN in India, an EIN or SSN/TIN in the US. Asked for in each common written form (as stored, letters-and-digits only, and for 9 digits `NN-NNNNNNN` and `NNN-NN-NNNN`); answers compared letters-and-digits only, case-insensitive. Sent only inside SOQL to the firm's own org; never logged or stored in item fields | Works in both regions; Salesforce compares strings exactly |
| D8 | Inbound: object (default Opportunity), won rule (field = value), fields for name, account, amount, currency, close date, owner; cursor on `SystemModstamp` | Their won stage and amount field differ |
| D9 | Changing the outbound object/external id starts afresh: links are per object (`external_type` = object), old records stay | Never touch records CapHive no longer owns |
| D10 | Simulated Salesforce: describe returns `externalIdField`, Salesforce types, `length`, `referenceTo`, `createable/updateable`; schema gains `Fund_Commitment__c`, `Account.PAN__c` and `Account.Tax_ID__c` | Show and test the whole flow without a real org |
| D11 | Viewing: `matches?`; saving: `update?` (company admin), as the Matches tab; a mapping holds no credentials | Same as the Matches tab |
| D12 | Xero's account mapping stays separate | Account → KPI maps values, not field names |

## 3. One card per box

### ① Field catalogue
Outbound (one record per commitment): `external_id` (id, required for a custom object), `account` (lookup to the
matched Account), `fund`, `folio`, `currency` (text), `committed`, `called`, `paid`, `unfunded`, `distributed`
(amount), `commitment_date` (date), `caphive_url` (text), `investor_name` (text). Inbound: `name`, `account`,
`amount`, `currency`, `close_date`, `owner`. Transforms: `major` (amount, default), `date`, `text`, `fixed`.
**Examples:** H1, H3.

### ③ Effective mapping
`IntegrationFieldMapping.effective(connection, :outbound)` → `{ object:, external_id_field:, rows: [...] }`.
**Examples:** H1, E1.

### ④ Check
`IntegrationFieldMappingCheck.call(connection, direction, object, rows, settings)` → errors by row, in plain words.
Type table: amount → `currency double int percent`; date → `date datetime`; text → `string textarea url picklist
email phone`; lookup → `reference` with `referenceTo` Account; id → `string` with `externalId`.
**Examples:** X1–X5, X9, X10.

### ⑤ Send
`SalesforceCommitmentRows.for` builds `fields` from the effective rows; the upsert uses the effective object and
external id. Unmapped figures aren't sent.
**Examples:** H2, H3, E2, E3, X6.

### ⑥ Match keys
`IntegrationMatcher.suggest` walks the keys in order over unmatched investors; each key answers
`{investor_id => account_id}` from one SOQL per batch; ambiguous answers (two Accounts) drop out.
**Examples:** H4, H5, E4–E6.

### ⑦ Fetch
`won_query` and `opportunity_fields` read the inbound settings; review items keep the same field names.
**Examples:** H6, E7.

### ⑧ Fields tab
A lazy tab beside Matches: Outbound card (object, external id, Load fields, a row per catalogue field with a
picker and transform), Match keys card (ordered list), Inbound card. Save → checked → stream + `user_alert`.
"Reset to defaults" deletes the saved mapping.

## 4. Reference

### Data model

`integration_field_mappings`: `entity_id`, `integration_connection_id` not null; `direction` (8) `outbound|inbound`;
`caphive_field` (40); `external_field` (80); `transform` (10); `fixed_value` (255); `position`; timestamps;
unique `[integration_connection_id, direction, caphive_field]`.

Connection `settings["field_mapping"]`: `{ "outbound_object", "external_id_field", "inbound_object", "won_field",
"won_value", "match_keys": [{ "key": "tax_id", "field": "PAN__c" }, …] }`.

### Security

| Item | How | Test |
|---|---|---|
| SOQL injection | D5 name check before any call; values quoted by `SalesforceSoql.quote` | X4 |
| Authorization / isolation | connection policy scope; `update?` to save | X7, X8 |
| PII | Tax id only in SOQL to the firm's org; never logged, never in item fields | H4, E9 |
| Mass assignment | rows built from the catalogue's keys only; unknown keys dropped | X1 |

### Risks
- Funds whose object has validation rules may refuse some writes → per-record errors as today (X6).
- Picklist values in the won rule are free text → checked against the field's values when Salesforce lists them.
