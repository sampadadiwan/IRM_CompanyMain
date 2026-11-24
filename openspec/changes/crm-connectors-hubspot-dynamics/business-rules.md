# CRM Connectors: HubSpot and Dynamics 365 — Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

## How to read this

- **H** happy · **E** edge · **X** error. Spec short names: **HS** integrations/hubspot, **DY** integrations/dynamics,
  **FM** integrations/field-mapping, **SH** integrations/showcase.
- Every scenario runs the real connector against its simulated CRM, except sign-in against the real hosts (stubbed).
- Each ID has exactly one scenario, marked `# <ID> — ` in its feature file.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; showcase prepared (Showcase Fund I, 20 LPs "Showcase LP 01…20", simulated Salesforce, HubSpot, Dynamics 365) |
| Entity | Beta Partners | Integrations on |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee |
| Simulated HubSpot | "HubSpot · Simulated portal (simulated)" | a company per investor; prospect "Zeta Capital" with open deal "Zeta — Fund II" (20000000, close 2026-12-15, owner Anika Rao); object `p_caphive_commitment` (`caphive_id` unique, `paid` number, `caphive_note` text) |
| Simulated Dynamics | "Dynamics 365 · simulated.crm.dynamics.com (simulated)" | an account per investor; prospect "Zeta Capital" with open opportunity "Zeta — Fund II"; table `cap_commitment` (alternate key `cap_caphiveid`, lookup `cap_accountid` → account, `cap_paid` money, `cap_note` text) |

## 1. Shared CRM layer

Feature: `features/integrations/crm_connectors.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H1 | Listed, not set up | No HubSpot or Dynamics credentials in the region | Meera opens Integrations | Both show "Not set up in this region" and "Try a simulated connection"; neither shows "Coming soon" | HS: Connect; DY: Connect | crm_connectors |
| E1 | Each CRM's defaults | One simulated connection of each CRM | Meera opens each Fields tab | Salesforce "CapHive_Commitment__c", HubSpot "p_caphive_commitment", Dynamics "cap_commitment"; won rules `IsWon = true`, `dealstage = closedwon`, `statecode = 1` | FM: Defaults per CRM | crm_connectors |
| X1 | Check names the CRM | HubSpot connection | Load fields for object `nope_object` | "HubSpot has no object nope_object" | FM: Checked on save | crm_connectors |

## 2. HubSpot

Feature: `features/integrations/hubspot.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H2 | Connect | HubSpot app credentials; HubSpot grants portal 4417012 (`alpha.hubspot.com`) | Connect | "HubSpot · Portal 4417012" Connected; security event `integration.connected` | HS: Connect | hubspot |
| H3 | Payment updates the record | All LPs matched | LP 01's remittance becomes Paid | One `p_caphive_commitment` with `caphive_id` CH-<id>, CapHive's current paid and unfunded, associated with LP 01's company; delivery Delivered, 1 sent | HS: Figures out | hubspot |
| H4 | Call approved, one request | All LPs matched | A call is approved | Delivered, 20 sent, 1 batch upsert request | HS: Figures out | hubspot |
| H5 | Send all figures | All LPs matched | Send all figures | Delivered, 20 sent; every record links to its commitment on CapHive | HS: Figures out | hubspot |
| H6 | Won deal fetched | "Zeta — Fund II" moved to closedwon | Sync now | Review holds it for "Zeta Capital", amount 20000000, close date 2026-12-15, owner Anika Rao | HS: Won deals in | hubspot |
| H7 | Suggest by name | No matches | Matches › Suggest, Confirm | 20 showcase LPs matched to companies of the same name | HS: Matches | hubspot |
| E2 | Unchanged not sent | All figures sent | Send all figures | Delivered, 0 sent, 20 skipped | HS: Figures out | hubspot |
| E3 | Unmatched counted | 19 LPs matched | A call is approved | Delivered, 19 sent, detail "1 not matched" | HS: Figures out | hubspot |
| E4 | Token renewed | The access token expired | Send all figures | Delivered, 20 sent; HubSpot's token endpoint called once | HS: Sign-in kept | hubspot |
| E5 | Rate limited, retried | The next call answers 429 (secondly limit) | Send all figures | Delivered after 2 attempts | HS: Figures out | hubspot |
| E6 | Not won ignored | "Zeta — Fund II" in stage `contractsent` | A pass runs | Completed, read 0; review empty | HS: Won deals in | hubspot |
| E7 | Search pages followed | 120 deals closedwon | A pass runs | Completed, read 120 over 2 search requests | HS: Won deals in | hubspot |
| E8 | Match by tax id | Match keys: tax id in company property `pan`, then name; 16 companies carry the LP's PAN | Suggest | 16 by tax id, 4 by name | HS: Matches | hubspot |
| X2 | Renewal refused | Every call refused | Send all figures | Failed "HubSpot refused CapHive's access"; Needs reconnecting, 1 alert | HS: Sign-in kept | hubspot |
| X3 | Object not created | The portal has no `p_caphive_commitment` | Send all figures | Failed "Create the CapHive commitment object in HubSpot first"; still Connected | HS: Figures out | hubspot |
| X4 | Property rejected | The next call rejects property `paid` | Send all figures | Failed "HubSpot rejected property paid" | HS: Figures out | hubspot |
| X5 | Wrong type refused | — | Map Paid → `caphive_note`; Save | "caphive_note is a text field; Paid needs a number field"; nothing saved | FM: Checked on save | hubspot |
| X6 | Missing scopes | The portal answers 403 MISSING_SCOPES | A pass runs | Failed "HubSpot refused CapHive's access"; Needs reconnecting | HS: Sign-in kept | hubspot |

## 3. Dynamics 365

Feature: `features/integrations/dynamics.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H8 | Connect with an org URL | Dynamics app credentials; Entra grants a token for `https://beta.crm4.dynamics.com` | Connect with that org URL | "Dynamics 365 · beta.crm4.dynamics.com" Connected; the token was asked for that org only | DY: Connect | dynamics |
| H9 | Payment updates the row | All LPs matched | LP 01's remittance becomes Paid | One `cap_commitment` row `cap_caphiveid` CH-<id> with CapHive's paid; its `cap_accountid` is LP 01's account | DY: Figures out | dynamics |
| H10 | Call approved, one request | All LPs matched | A call is approved | Delivered, 20 sent, 1 UpsertMultiple request | DY: Figures out | dynamics |
| H11 | Won opportunity fetched | "Zeta — Fund II" closed as Won | Sync now | Review holds it for "Zeta Capital", amount 20000000, owner Anika Rao | DY: Won deals in | dynamics |
| H12 | Suggest by name | No matches | Suggest, Confirm | 20 showcase LPs matched | DY: Matches | dynamics |
| E9 | Unchanged not sent | All figures sent | Send all figures | 0 sent, 20 skipped | DY: Figures out | dynamics |
| E10 | Token renewed, rotated | The access token expired | Send all figures | Delivered; token endpoint called once; the new refresh token is stored | DY: Sign-in kept | dynamics |
| E11 | Throttled, retried | The next call answers 429 Retry-After | Send all figures | Delivered after 2 attempts | DY: Figures out | dynamics |
| E12 | Pages followed | 120 opportunities Won | A pass runs | Completed, read 120 over 2 requests (`@odata.nextLink`) | DY: Won deals in | dynamics |
| E13 | Open ignored | "Zeta — Fund II" open | A pass runs | Completed, read 0 | DY: Won deals in | dynamics |
| X7 | Org URL not Dynamics | — | Connect with `https://evil.example.com` | "Enter your Dynamics 365 org URL, like https://yourorg.crm.dynamics.com"; no redirect to Microsoft | DY: Connect | features/security/integrations_crm_connectors.feature |
| X8 | Renewal refused | Every call refused | Send all figures | Failed "Dynamics 365 refused CapHive's access"; Needs reconnecting | DY: Sign-in kept | dynamics |
| X9 | Table not installed | No `cap_commitment` table | Send all figures | Failed "Install the CapHive commitment table in Dynamics 365 first"; still Connected | DY: Figures out | dynamics |
| X10 | Column rejected | The next call rejects column `cap_paid` | Send all figures | Failed "Dynamics 365 rejected column cap_paid" | DY: Figures out | dynamics |
| X11 | Lookup must be to account | — | Map Account (matched) → `cap_note`; Save | "cap_note is a text field; Account (matched) needs a lookup to Account" | FM: Checked on save | dynamics |

## 4. Simulators

Feature: `features/integrations/simulated_crms.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H13 | Simulated HubSpot sign-in | No HubSpot connection | Try a simulated connection › Allow | "HubSpot · Simulated portal (simulated)" Connected with a company per investor | HS: Simulated | simulated_crms |
| H14 | Mark Closed won in the console | Simulated HubSpot | Console › deals › Mark Closed won "Zeta — Fund II"; Sync now | Review holds "Zeta — Fund II" | HS: Simulated | simulated_crms |
| H15 | Close as won in the console | Simulated Dynamics | Console › opportunities › Close as won; Sync now | Review holds "Zeta — Fund II" | DY: Simulated | simulated_crms |
| E14 | HubSpot describe shape | — | The client describes `p_caphive_commitment` | `caphive_id` externalId, `paid` double, `caphive_note` string | HS: Simulated | simulated_crms |
| E15 | Dynamics describe shape | — | The client describes `cap_commitment` | `cap_caphiveid` externalId, `cap_accountid` reference to Account, `cap_paid` currency | DY: Simulated | simulated_crms |
| E16 | Unsupported OData refused, never ignored | — | A query with a filter function the simulator doesn't implement (`startswith(name,'Z')`; real Dataverse supports it) | 400 "The function 'startswith' is not supported." in Dataverse's error shape, not every row | DY: Simulated | simulated_crms |
| X12 | Unknown token | — | A request with an unknown token reaches each mock | 401 from both; nothing left CapHive | HS, DY: Simulated | simulated_crms |

## 5. Showcase

Feature: `features/integrations/showcase_crms.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H16 | LP pays → HubSpot | Showcase prepared | Run "LP pays → HubSpot updated" | Every step ✓; the record shows LP 01 paid | SH | showcase_crms |
| H17 | Deal won → draft LP (HubSpot) | Showcase prepared | Run it | Every step ✓; investor and commitment linked to the deal and company | SH | showcase_crms |
| H18 | LP pays → Dynamics | Showcase prepared | Run "LP pays → Dynamics 365 updated" | Every step ✓ | SH | showcase_crms |
| H19 | Opportunity won → draft LP (Dynamics) | Showcase prepared | Run it | Every step ✓ | SH | showcase_crms |
| E17 | Prepared before this change | A showcase without HubSpot / Dynamics | Prepare again | Both added; the earlier connections kept | SH | showcase_crms |

## 6. Security

Feature: `features/security/integrations_crm_connectors.feature` (with X7 above).

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| X13 | Another firm's connection | Beta admin | POST Suggest, Send all and a field mapping to Alpha's HubSpot connection | Not found; nothing changes | HS, DY | security |
| X14 | Employee | Raj | POST Send all figures and a field mapping to Alpha's Dynamics connection | Refused; nothing changes | HS, DY | security |
| X15 | Token never logged | Simulated HubSpot sign-in | Read the API log | The access-token lookup URL ends in `***`, not the token | HS: Simulated | security |
| X16 | Reconnect to another portal | Alpha's HubSpot connection is for portal 4417012 and needs reconnecting | Reconnect signing in to portal 999 | "That sign-in is for a different HubSpot account…"; the connection keeps its grant | HS, DY: Sign-in kept | security |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Shared | 1 | 1 | 1 | crm_connectors |
| 2 HubSpot | 6 | 7 | 5 | hubspot |
| 3 Dynamics | 5 | 5 | 5 | dynamics, security (X7) |
| 4 Simulators | 3 | 3 | 1 | simulated_crms |
| 5 Showcase | 4 | 1 | 0 | showcase_crms |
| 6 Security | 0 | 0 | 4 | security |
| **Total** | **19** | **17** | **16** | **52 scenarios** |
