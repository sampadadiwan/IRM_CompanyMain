# Adding a simulated system (mock API) for a connector

> Design: [`openspec/changes/integration-simulated-systems`](../../../openspec/changes/integration-simulated-systems/design.md).
> Worked examples in the code: `slack/`, `salesforce/`, `xero/`, `xero_ledger/`, `webhook/`, `quickbooks/`, `zoho_books/`, `tally/` under `app/packs/integrations/`.

A simulated connection runs the connector's **real** provider and client; only the HTTP connection is swapped for
an in-process mock (`IntegrationProvider#http_for` → `IntegrationMockTransport`). Nothing leaves CapHive.

## The five pieces

| Piece | Where | What it holds |
|---|---|---|
| Mock API | `<key>/simulator/<key>_mock_api.rb` | `hosts`, `call(env)` → `[status, headers, [body]]`, the vendor's URLs, answer shapes and error codes; reads `env["integrations.connection"]`; applies `IntegrationSimulatorFault.consume!` |
| Record rules | `<key>/simulator/schema.yml` | record types, fields (string, text, integer, decimal, boolean, date, datetime, picklist, json), id format, what the console shows |
| Starting data | `<key>/simulator/seed.yml` (+ `Provider#simulated_dynamic_seed`) | the records a new or reset simulated system starts with |
| Contract checks | `<key>/simulator/contracts.yml` | each client request and the answer shape the vendor documents (below) |
| Registration | `IntegrationMockApis::REGISTRY` and its class map; `IntegrationContractChecks::CLIENTS` | a fixed table, never constantized from data |

Optional: a console partial per record type (`console_partial:` in schema.yml), a Simulators tab partial
`<key>/views/integration_simulators/_<key>_tab.html.erb`, simulated consent text on the provider.

## Contract checks

```yaml
contracts:
  - name: SOQL query returns records
    covers: query                      # the client's public method this request stands for
    request:
      method: GET
      url: "{{settings.instance_url}}/services/data/v62.0/query?q=SELECT+Id+FROM+Account+LIMIT+1"
      headers: { Authorization: "Bearer {{credentials.access_token}}" }
    expect: { status: 200, body_shape: { totalSize: number, done: boolean, records: [{ Id: string }] } }
```

- Placeholders: `{{credentials.x}}`, `{{settings.x}}`, `{{connection.x}}`, `{{secret}}`, `{{signature}}`.
- `body_shape` compares keys and types, never values: `string`, `number`, `boolean`, `object`, `array`, `null`;
  `"x?"` allows null or absence; a mapping is an object with those keys (others allowed); `[shape]` is an array of it.
- Cover error answers too (an unknown code, a refused tenant): they are what the client's error handling reads.
- `features/integrations/simulator_contracts.feature` runs them against the mock (H7) and fails when a mock has no
  contracts or a client method has none (E12). With `integrations.<key>.sandbox` credentials
  (`{ credentials: {…}, settings: {…}, external_account_id: … }`) the `@contract_live` scenario runs them against the
  vendor's sandbox; without, it is skipped (X11).

## Checklist

1. Mock answers exactly the endpoints the client calls; anything else answers the vendor's "not found".
2. Faults: refused, rate_limited (with Retry-After), unavailable, field_rejected — in the vendor's own words.
3. Every write goes through `IntegrationSimulatedRecord.write!` (record rules, 5,000-record cap).
4. contracts.yml covers every public client method; the contract feature is green.
5. `features/integrations/simulators.feature` E46 ("every connectable connector has a simulator that makes no
   requests") passes — a connector owned by something other than the firm needs `IntegrationSimulation#simulation_owner`.
