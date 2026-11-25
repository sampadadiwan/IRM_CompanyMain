# Integration Webhook Out: Business Rules

> **Companions:** [Proposal](proposal.md) · [Design](design.md) · [Tasks](tasks.md)

- **H** happy · **E** edge · **X** error. Spec short name **WH** integrations/webhook.
- Delivery scenarios run the real client against the simulated receiver; real addresses are stubbed.

## Shared setup

| Record | Name | Key data |
|---|---|---|
| Entity | Alpha Capital | Integrations on; showcase prepared |
| User | Meera Shah | Alpha, company admin |
| User | Raj Iyer | Alpha, employee |
| Endpoint | Northwind notices | `https://hooks.northwind.example/caphive` (resolves to 203.0.113.10) |

## 1. Adding an endpoint

Feature: `features/integrations/webhook_connect.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H1 | Add endpoint | — | Add "Northwind notices", the address | Connected; the secret shown once (`whsec_…`); reloading the page doesn't show it; a security event "integration.connected" | WH: Add | webhook_connect |
| X1 | Not HTTPS | — | `http://hooks.northwind.example/caphive` | "The address must start with https://"; nothing created | WH: Address checks | webhook_connect |
| X2 | Private address | — | `https://10.0.0.5/hook`, `https://localhost/hook`, `https://169.254.169.254/latest` | "That address is on a private network; CapHive only posts to public internet addresses" | WH: Address checks | webhook_connect |
| X3 | Password in the address | — | `https://user:pass@hooks.northwind.example/x` | "Take the user name and password out of the address" | WH: Address checks | webhook_connect |
| X4 | Employee | Raj | POST create directly | Refused; nothing created | WH: Admins only | security/integrations_webhook |
| X5 | Support signed in as Meera | — | Add endpoint | "Webhook endpoints can't be added while CapHive support is signed in as you." | WH: Admins only | security/integrations_webhook |

## 2. Delivering

Feature: `features/integrations/webhook_deliver.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H2 | Call approved | Subscribed to capital call approved | A call is approved | One POST; headers Event, Delivery, Signature; the signature verifies with the secret; Activity Delivered | WH: Signed events | webhook_deliver |
| H3 | Test message | — | Send test message | A `ping` arrives; Activity Delivered | WH: Signed events | webhook_deliver |
| E2 | Retried, then delivered | The receiver answers 503 once | A call is approved | Delivered after 2 attempts; the same delivery id both times | WH: Retries | webhook_deliver |
| E3 | Rate limited | 429 with Retry-After 60 | A call is approved | Retried no sooner than 60 s; Delivered | WH: Retries | webhook_deliver |
| E1 | Address turns private | The host now resolves to 10.0.0.7 | A call is approved | Failed "The address resolves to a private network"; nothing sent | WH: Address checks | webhook_deliver |
| X6 | Gone | The receiver answers 410 | A call is approved | Failed; Needs reconnecting; one alert to Meera | WH: Retries | webhook_deliver |
| X7 | Rejected | The receiver answers 400 | A call is approved | Failed "The endpoint rejected it (400)"; connection Connected | WH: Retries | webhook_deliver |
| X8 | Redirect | The receiver answers 302 | A call is approved | Failed "The endpoint redirected; give CapHive the final address"; the redirect isn't followed | WH: Address checks | webhook_deliver |
| X10 | No investor data | Subscribed to investor payment received | An LP pays in full | The message names the call and counts, no investor name, email or amount per LP | WH: Signed events | security/integrations_webhook |

## 3. The secret

Feature: `features/integrations/webhook_connect.feature`.

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H4 | Rotate | H1 | Rotate secret | A new secret shown once | WH: Rotation | webhook_connect |
| E5 | Overlap | Rotated 1 hour ago | A call is approved | Two `v1=` signatures: one verifies with the new secret, one with the old | WH: Rotation | webhook_deliver |
| E6 | Overlap ends | Rotated 25 hours ago | A call is approved | One signature, with the new secret | WH: Rotation | webhook_deliver |
| X9 | Another firm | Beta admin | Open or rotate Alpha's endpoint | Refused | WH: Admins only | security/integrations_webhook |

## 4. Simulated receiver and showcase

| # | Scenario | Given | When | Then | Spec | Feature |
|---|---|---|---|---|---|---|
| H5 | Simulated receiver | A simulated endpoint | Send test message | The console lists the ping with "signature valid" | WH: Simulated receiver | simulated_webhook |
| E7 | Simulated fault | Faults › unavailable (next) | Send test message | Retried, then Delivered | WH: Simulated receiver | simulated_webhook |
| H6 | Showcase | Showcase prepared | Run all `call_approved_to_webhook` | passed | SH: webhook | showcase |

## Coverage

| Section | H | E | X | Feature files |
|---|---|---|---|---|
| 1 Adding | 1 | 0 | 5 | webhook_connect, security |
| 2 Delivering | 2 | 3 | 4 | webhook_deliver, security |
| 3 Secret | 1 | 2 | 1 | webhook_connect, webhook_deliver, security |
| 4 Simulated, showcase | 2 | 1 | 0 | simulated_webhook, showcase |
| **Total** | **6** | **6** | **10** | **22 scenarios** |
