# CRM Two-Way Read-Back: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

## How to read this

- **H** happy · **E** edge · **X** error. Each ID has one scenario (a Scenario Outline over HubSpot and Dynamics 365
  unless it says otherwise), marked `# <ID> — ` in its feature file.
- Every scenario runs the real connector, pass job and read-back against the simulated CRM.
- Feature: `features/integrations/crm_two_way.feature`; security: `features/security/integrations_crm_connectors.feature`
  ("Read-back X1/X2"). Salesforce's own examples stay in `salesforce-two-way-sync` (`salesforce_two_way.feature`).

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; showcase prepared (Showcase Fund I, 20 LPs "Showcase LP 01…20"); an approved call with a remittance per LP |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee |
| Entity | Beta Partners | Integrations on; its admin |
| Simulated HubSpot | the showcase's | every LP matched to its company; all figures sent to `p_caphive_commitment` (`caphive_id`) |
| Simulated Dynamics 365 | the showcase's | every LP matched to its account; all figures sent to `cap_commitment` (`cap_caphiveid`, lookup `cap_accountid`) |

## Examples

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Edited figure put right | LP 01's called figure edited to 1 in the CRM | A sync runs | Called is CapHive's again; the records were read back by CapHive id (HubSpot `idProperty=caphive_id`; Dynamics `$filter` on `cap_caphiveid`); pass Completed, 1 written, "1 edited in HubSpot, put right (called)" / "… in Dynamics 365, put right (cap_called)" |
| H2 | Deleted record recreated | LP 02's record deleted in the CRM | A sync runs | The record exists again with CapHive's figures, linked to LP 02's company (HubSpot association) / account (Dynamics lookup); "1 deleted in <CRM>, put right" |
| H3 | Nothing drifted | — | A sync runs | No figures request; no detail |
| H4 | Resend all | — | Meera confirms Resend all figures | The delivery sends all 20, skips none |
| H5 | Console edit put right on Sync now | Meera edits LP 05's committed figure to 7 in the simulator console | Meera clicks Sync now | Committed is CapHive's again; "1 edited in <CRM>, put right (committed / cap_committed)" |
| E1 | Numbers compare as numbers | LP 04's committed figure stored as "250000.00" (HubSpot text, Dynamics money) | A sync runs | Not counted as edited; no figures request |
| E2 | Switch off | Meera switches Put right edits made in <CRM> off (the switch shows on the connection); LP 01 edited, LP 02 deleted | A sync runs | Neither is corrected; no figures request; 0 written; "1 edited, 1 deleted in <CRM>, not corrected (off)" |
| E3 | Company / account gone | LP 03's company / account deleted in the CRM | A sync runs, then another | LP 03 unmatched; Meera gets one `accounts_gone` alert and the email "1 HubSpot Company to match again" / "1 Dynamics 365 Account to match again" linking to Matches; detail "1 matched Company gone from HubSpot" / "1 matched Account gone from Dynamics 365"; the second sync adds no alert and no detail |
| E4 | Dynamics account merged (Dynamics only) | LP 06's account marked merged in the console (Dataverse deactivates a merged account, it isn't deleted) | A sync runs | LP 06 unmatched; one alert; "1 matched Account gone from Dynamics 365" |
| X1 | Another firm's connection | Beta's admin | PATCH correct_edits off, POST Resend all (force) to Alpha's HubSpot / Dynamics connection | Both refused; the switch still on; no delivery queued |
| X2 | Employee | Raj (employee of Alpha) | The same two requests | Both refused; the switch still on; no delivery queued |

## Rules behind the examples

- **R1** CapHive owns the figures it sends (every mapped field, including Dynamics' account lookup); the CRM owns its
  companies / accounts and deals.
- **R2** A record differs when any mapped field differs or it is missing. Numbers as numbers (E1), blanks as blank.
- **R3** Corrections use the same send as deliveries and the same fingerprints, so Send all figures afterwards skips
  them (H1, H2).
- **R4** An investor unmatched by R5 has no rows: its records are left in the CRM as they are (E3).
- **R5** A matched id the CRM no longer answers (deleted, merged away; Dynamics `merged = true`) is unmatched; one alert
  per sync that unmatched any (E3, E4). An id that isn't the CRM's id format is kept.
- **R6** A correction the CRM refuses: the sync still completes; detail "… not put right: <reason>", failed count set.
