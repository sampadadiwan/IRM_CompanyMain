# Integration Usability: Business Rules

- Feature: `features/integrations/integration_usability.feature` (security X1 in the same file, tagged @security).
- Setup: Alpha Capital, Meera (company admin), a webhook endpoint "Northwind notices" subscribed to capital call approved.

| # | Scenario | Given | When | Then |
|---|---|---|---|---|
| H1 | Retry one | A delivery Failed (400); the endpoint now answers 200 | Retry | A new entry "Retry" Delivered; the receiver saw the same delivery id twice |
| H2 | Retry all | Two failed deliveries; endpoint answers 200 | Retry all failed (2) | Both delivered; no Retry all button afterwards |
| H3 | Filter | One delivered, one failed | Filter Failed | Only the failed entry |
| E1 | Next sync | A simulated Xero connection | Open it | A "Next sync" card, no "Events subscribed" |
| E2 | Already through | A failed delivery retried and delivered | Open Activity | No Retry on the original |
| H4 | Needs attention first | A healthy Slack connection and the endpoint needing reconnecting (410) | Open Integrations | The endpoint's row is first with its last error |
| H5 | Example message | — | Open the endpoint's Events tab | Each event shows the exact headers and JSON a receiver gets |
| X1 | Paused | The endpoint paused; a failed delivery | POST retry directly | Refused; nothing sent |
