# Instant Sync: Business Rules

- Features: `features/integrations/instant_sync.feature`, `features/security/integrations_instant_sync.feature`.
- Setup: Alpha Capital, Meera (company admin), a simulated Salesforce connection.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Turn on | — | Turn on | Push address, a chpush_ token (only its digest stored), Salesforce's three steps; reload → token hidden |
| H2 | Push | On | Push with the token | 202 syncing; one "Sync (instant)" Completed; "1 push" |
| E1 | Burst | On | 5 pushes in a minute | 1 fetch at once, 1 a minute later |
| E2 | Bearer | On | Authorization: Bearer | 202 |
| E3 | Paused | On, paused | Push | 409 not_syncing; no fetch |
| E4 | New token | On | New token; push with old, then new | 401, then 202 |
| H3 | Turn off | On | Turn off; push | 401 |
| E5 | No tab | A Slack connection | Open it | No Instant sync tab |
| X1 | Wrong token | On | chpush_wrong | 401; no fetch |
| X2 | Another / unknown | A second connection with its own token | First token on second; unknown id | 401; 401 |
| X3 | Body ignored | On | A body claiming a won deal | 202; nothing from the body |
| X4 | Support | — | Support signed in as Meera turns on | Token unchanged |
| X5 | Employee | Not a company admin | POST turn on | Token unchanged |
