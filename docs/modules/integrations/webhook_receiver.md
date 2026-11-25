# Receiving CapHive webhooks

> For the developer who builds the endpoint a fund gives CapHive (Integrations › Webhook › Add endpoint).
> Design: [`openspec/changes/integration-webhook-out`](../../../openspec/changes/integration-webhook-out/design.md).

CapHive POSTs each event the fund subscribed to as JSON to your HTTPS address, signed with the endpoint's
**signing secret** (`whsec_…`). The fund admin sees the secret once, when the endpoint is added or the secret
is rotated; store it in your secret manager.

## What arrives

```
POST https://hooks.example.com/caphive
Content-Type: application/json
User-Agent: CapHive-Webhooks/1.0
X-CapHive-Event: capital_call.approved
X-CapHive-Delivery: dlv_48213
X-CapHive-Attempt: 1
X-CapHive-Signature: t=1795330200,v1=6b1e…9d
```

```json
{
  "id": "dlv_48213",
  "type": "capital_call.approved",
  "created": "2026-11-22T10:30:00+05:30",
  "version": "2026-11",
  "data": {
    "fund": { "id": 12, "name": "Alpha Fund I", "currency": "INR" },
    "subject": { "type": "CapitalCall", "id": 881, "name": "Call 3" },
    "url": "https://alpha.caphive.com/capital_calls/881",
    "figures": { "call_amount_cents": "10000000000", "due_date": "2026-12-15" }
  }
}
```

| `type` | When | `data.figures` |
|---|---|---|
| `capital_call.approved` | A capital call is approved | `call_amount_cents`, `due_date` |
| `capital_remittance.paid` | An investor's payment for a call is received in full | `paid_count`, `total_count` (the call's investors) |
| `capital_distribution.approved` | A distribution is approved | `gross_amount_cents` |
| `ping` | An admin clicked **Send test message** | none (`data.message` only) |

- Amounts are in **cents, as strings** (no rounding in JSON numbers); the fund's `currency` says which.
- **No investor data** is ever in a message: an event names the call, the fund and totals, never an LP.
- `version` changes only when the shape changes incompatibly; new fields may be added at any time.

## Checking the signature

`X-CapHive-Signature` is `t=<unix seconds>,v1=<hex HMAC-SHA256(secret, "<t>.<raw body>")>`.

1. Take the **raw** request body (before any JSON parsing; re-serialising changes the bytes).
2. Compute `HMAC-SHA256(secret, t + "." + raw_body)` as lowercase hex.
3. Accept if it equals **any** `v1=` value (constant-time compare) and `t` is within 5 minutes of now.
4. Answer `401` otherwise.

After the admin **rotates** the secret, messages carry two `v1=` values for 24 hours (new secret, then the
old one), so a receiver holding either secret keeps accepting while you switch.

## Answering

| You answer | CapHive does |
|---|---|
| `2xx` within 10 seconds | Delivered |
| `429`, `5xx`, or no answer in 10 s | Retries after about 1, 2, 5, 10 and 15 minutes (longer if you send `Retry-After`), then marks it Failed |
| `401`, `403`, `410` | Stops: the endpoint moves to **Needs reconnecting** and the fund's admins get one alert |
| `3xx` | Failed: CapHive never follows redirects; give it the final address |
| any other `4xx` | That delivery Failed; the endpoint stays connected |

- **Retries repeat the same `X-CapHive-Delivery` id** (and `X-CapHive-Attempt` counts up): skip an id you have
  already processed.
- **Replays** (the fund chose *Replay events…* for a date range) also repeat the original `X-CapHive-Delivery` id and add
  `X-CapHive-Replay: 1`. Process a replay again if you lost the data; otherwise skip it like a retry.
- Answer quickly and do the work afterwards (a queue); the body of your answer is ignored.
- The address must be public HTTPS; CapHive refuses private, loopback and link-local addresses, checked on save
  and before every delivery.

## Example receivers

Python (standard library only):

```python
import hashlib, hmac, os, time
from http.server import BaseHTTPRequestHandler, HTTPServer

SECRET = os.environ["CAPHIVE_WEBHOOK_SECRET"].encode()
seen = set()  # use your database in production

def valid(header, body, now=None):
    parts = [p.split("=", 1) for p in header.split(",") if "=" in p]
    t = next((v for k, v in parts if k == "t"), "")
    if not t.isdigit() or abs((now or time.time()) - int(t)) > 300:
        return False
    expected = hmac.new(SECRET, t.encode() + b"." + body, hashlib.sha256).hexdigest()
    return any(hmac.compare_digest(expected, v) for k, v in parts if k == "v1")

class Receiver(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if not valid(self.headers.get("X-CapHive-Signature", ""), body):
            return self.send_response(401) or self.end_headers()
        delivery = self.headers["X-CapHive-Delivery"]
        if delivery not in seen:
            seen.add(delivery)  # then queue `body` for processing
        self.send_response(200); self.end_headers()

HTTPServer(("", 8080), Receiver).serve_forever()
```

Node (Express):

```js
const crypto = require("crypto");
const express = require("express");
const SECRET = process.env.CAPHIVE_WEBHOOK_SECRET;
const app = express();

app.post("/caphive", express.raw({ type: "application/json" }), (req, res) => {
  const parts = (req.get("X-CapHive-Signature") || "").split(",").map((p) => p.split("="));
  const t = (parts.find(([k]) => k === "t") || [])[1] || "";
  if (!/^\d+$/.test(t) || Math.abs(Date.now() / 1000 - Number(t)) > 300) return res.sendStatus(401);
  const expected = crypto.createHmac("sha256", SECRET).update(`${t}.`).update(req.body).digest("hex");
  const ok = parts.some(([k, v]) => k === "v1" && v.length === expected.length &&
    crypto.timingSafeEqual(Buffer.from(v), Buffer.from(expected)));
  if (!ok) return res.sendStatus(401);
  // skip if req.get("X-CapHive-Delivery") was already handled; queue JSON.parse(req.body)
  res.sendStatus(200);
});

app.listen(8080);
```

## Trying it without a receiver

Integrations › Simulators › Webhook › **Create simulated Webhook connection** adds a simulated receiver inside
CapHive. It checks each message's signature exactly as above, lists what arrived (Open console › Deliveries)
and can be told to fail (Faults) to see retries and Needs reconnecting. Nothing is sent to the internet.

## FAQ

**Why didn't my receiver get anything after I added the endpoint?**
A new endpoint is subscribed to no events. Tick them on the endpoint's Events tab; use Send test message to check
the connection first.

**My signature check fails, but the secret is right. Why?**
Almost always the body: verify against the raw bytes CapHive sent, before your framework parses and re-serialises
the JSON. Also check the server clock (the 5-minute window).

**We lost the secret. What now?**
CapHive can't show it again. An admin clicks **Rotate secret** on the endpoint's page; the new one is shown once,
and the old one keeps signing for 24 hours.

**Our receiver was down for a day. Are the events resent?**
Each delivery is retried for about half an hour, then marked Failed in Activity and not resent. After 24 hours of
failures the endpoint moves to Sync failing and admins get one alert. Resending failed deliveries is planned.

**What happens after we answered 410 by mistake?**
The endpoint moves to Needs reconnecting and nothing more is sent. When the receiver is fixed, an admin clicks
**Reconnect** on the endpoint's page; CapHive checks the address again and resumes. The secret is unchanged.
