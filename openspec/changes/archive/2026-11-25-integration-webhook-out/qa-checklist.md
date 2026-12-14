# Integration Webhook Out: QA Checklist

> Staging, with the simulated receiver (Integrations › Webhook › Try a simulated endpoint) or webhook.site.

| ☐ | ID | Check | Steps | Expected | P/F |
|---|---|---|---|---|---|
| ☐ | H1 | Add | Add endpoint with a webhook.site address | Secret shown once; reload: not shown | |
| ☐ | X2 | Private | Add `https://10.0.0.5/x` | Refused in plain words | |
| ☐ | H3 | Test message | Send test message | ping arrives; Delivered | |
| ☐ | H2 | Event | Subscribe; approve a call | Signed JSON arrives; signature verifies (receiver guide script) | |
| ☐ | X6 | Gone | Simulated fault refused (every); approve | Needs reconnecting; one alert | |
| ☐ | H4 | Rotate | Rotate; approve a call within 24 h | Two signatures | |
| ☐ | H6 | Showcase | Scenarios › Call approved → webhook › Run all | passed | |

| Tester | Build | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
