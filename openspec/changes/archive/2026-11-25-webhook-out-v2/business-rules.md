# Event Connections v2: Business Rules

- Feature: `features/integrations/webhook_v2.feature`.
- Setup: Alpha Capital, Meera (company admin); funds Alpha Growth Fund I (call Q3 2026 Drawdown) and Alpha Credit Fund;
  webhook "Northwind notices" subscribed to capital call approved, answering 200.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Only these funds | Limited to Alpha Credit Fund | Fund I's call approved | Nothing sent, no entry; limited to Fund I → sent |
| X1 | No fund / another firm's | — | Only these funds with none; or Beta's fund posted | "Choose at least one fund, or All funds."; still every fund |
| H2 | Replay | The call approved (delivered) | Replay today | "Replaying 1 event"; 2 requests, same delivery id, the second with X-CapHive-Replay: 1; data has no replay/retry_of; Activity Replay entry Delivered |
| E1 | Nothing | — | Replay today | "No events between …"; nothing sent |
| E2 | Limits | — | Jan 1 → Nov 25; Nov 25 → Nov 1 | "Replay at most 92 days at a time."; "The start date is after the end date." |
| H3 | Message | The call approved | Open Activity | The JSON with type capital_call.approved and the call name; no secret, no v1= |
| H4 | Teams | A Teams channel | The call approved; Activity | The card's sentence; the Events tab offers both funds |
| X2 | Employee | Not a company admin | POST replay | Nothing more sent |
