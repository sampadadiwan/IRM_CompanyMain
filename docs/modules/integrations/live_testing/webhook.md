# Webhook — real connection: setup and testing

The webhook connector POSTs CapHive's business events (capital call approved, investor payment received in full,
distribution approved) as signed JSON to an HTTPS address the firm gives. It is for systems CapHive has no connector
for. No app is registered anywhere. Each endpoint has a signing secret (`whsec_…`) that CapHive shows once. The
receiver's contract is [`webhook_receiver.md`](../webhook_receiver.md); this guide tests CapHive's side of it
against a real receiver on the internet.

**You deliver**

- [ ] A public HTTPS test receiver that checks signatures, and a real endpoint for the test firm pointing at it
- [ ] `integrations:live:readiness[webhook]` with no `[MISSING]`; probe and exercise green
- [ ] Every row in [section 7](#7-manual-tests) passed or failed, with notes
- [ ] The `integrations:live:report` file attached to the ticket, its **Manual review** table filled in

## 0. Development or staging

Shared set-up for both environments, including the tunnel, credentials, restarts and commands, is in
[README › Development or staging](README.md#development-or-staging). For Webhook:

- **Tunnel on development:** No, for CapHive itself. But the **receiver** must be a public HTTPS address. CapHive refuses `localhost` and private-network addresses ("That address is on a private network…"), so use webhook.site, or run the receiver from section 2 behind its own tunnel (for example `ngrok http 8000` in a second terminal).
- **Vendor app:** No app registration.
- On development, deliveries need Sidekiq running. Retries also run through Sidekiq.

Below, commands are written for staging (`RAILS_ENV=staging` on the server). On development, run them in your
checkout without `RAILS_ENV`, and edit `development` credentials instead of `staging.in`.

## 1. What you need

| Item | Detail |
|---|---|
| A test receiver | The Python script below, on your machine or any box, reachable on public HTTPS. |
| A public HTTPS name | `cloudflared` (a free quick tunnel, no account) or `ngrok`. A host with a fixed name if you run `contracts`. |
| Staging egress | The Sidekiq host must reach the internet on 443. Check on it: `curl -sS -o /dev/null -w '%{http_code}' -X POST https://httpbin.org/status/200` prints `200`. |
| CapHive | Staging (`staging.in` or `staging.us`), a test firm with two funds, a capital call with remittances and a distribution. |
| CapHive users | A company admin of the test firm (your own sign-in, not support's "Login as"). |
| Admin access | A CapHive super-admin login for Admin › Entities. |
| Cost / approval | None. Don't point a test endpoint at a third party's system. |

### The other side

There is no vendor account. The receiver in §2 is the other side, and it runs on your machine for free. Don't point
CapHive at a hosted request bin you don't control: event payloads carry investor names and amounts.

## 2. Stand up a test receiver

CapHive only posts to public HTTPS addresses. `localhost`, private and link-local addresses are refused on save and
again before every delivery.

**1. Start a tunnel** and keep it running for the whole session (a quick tunnel gets a new name each time it
starts, and the address saved in CapHive can't be edited):

```bash
cloudflared tunnel --url http://localhost:8080
# … https://<random-words>.trycloudflare.com
```

Your endpoint address is `https://<random-words>.trycloudflare.com/caphive` (the script ignores the path).

**2. Save the receiver** as `receiver.py` in a scratch folder. It checks the signature exactly as
`webhook_receiver.md` says, prints every delivery and answers what you tell it to:

```python
#!/usr/bin/env python3
# SECRETS=whsec_a[,whsec_b] python3 receiver.py   — listens on :8080
# Answer another status: echo 410 > status.txt  (rm status.txt for 200). Answer slowly: echo 15 > sleep.txt
import hashlib, hmac, json, os, pathlib, time
from http.server import BaseHTTPRequestHandler, HTTPServer

SECRETS = [s.strip().encode() for s in os.environ["SECRETS"].split(",") if s.strip()]
seen = set()

def setting(name, default):
    path = pathlib.Path(name)
    return path.read_text().strip() if path.exists() else default

def check(header, body):
    parts = [p.split("=", 1) for p in header.split(",") if "=" in p]
    t = next((v for k, v in parts if k == "t"), "")
    sigs = [v for k, v in parts if k == "v1"]
    if not t.isdigit() or abs(time.time() - int(t)) > 300:
        return "stale", len(sigs)
    for i, secret in enumerate(SECRETS):
        expected = hmac.new(secret, t.encode() + b"." + body, hashlib.sha256).hexdigest()
        if any(hmac.compare_digest(expected, v) for v in sigs):
            return f"valid (secret {i + 1})", len(sigs)
    return "INVALID", len(sigs)

class Receiver(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        result, count = check(self.headers.get("X-CapHive-Signature", ""), body)
        delivery = self.headers.get("X-CapHive-Delivery")
        duplicate = delivery in seen
        seen.add(delivery)
        time.sleep(float(setting("sleep.txt", "0")))
        status = int(setting("status.txt", "200")) if result.startswith("valid") else 401
        print(json.dumps({"at": time.strftime("%H:%M:%S"), "event": self.headers.get("X-CapHive-Event"),
                          "delivery": delivery, "attempt": self.headers.get("X-CapHive-Attempt"),
                          "replay": self.headers.get("X-CapHive-Replay"), "agent": self.headers.get("User-Agent"),
                          "signature": result, "v1_count": count, "duplicate": duplicate, "answered": status}))
        print(body.decode(), flush=True)
        self.send_response(status)
        if 300 <= status < 400: self.send_header("Location", "https://example.com/")
        if status == 429: self.send_header("Retry-After", "30")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args): pass

HTTPServer(("", 8080), Receiver).serve_forever()
```

You start it in section 5, once CapHive has shown the secret.

A request bin such as webhook.site is fine for a first look at the JSON, but it can't check signatures or answer
`401` to a bad one, so it can't pass this guide.

## 3. Add credentials to CapHive

The webhook needs **no** app credentials in any region. `readiness` has nothing to fail on.

**Optional sandbox for `contracts`.** The two contracts post a signed ping (expects `200`) and a badly signed one
(expects `401`) to a receiver you name. Use a receiver with a **fixed** HTTPS name; a quick tunnel's name changes
every time it starts, and a credentials change needs a deploy. Generate a secret for it:

```bash
ruby -rsecurerandom -e 'puts "whsec_" + SecureRandom.urlsafe_base64(32, false)'
EDITOR=vim bin/rails credentials:edit --environment staging.in   # or staging.us
```

```yaml
integrations:
  webhook:
    sandbox:
      credentials:
        secret: "whsec_…"                       # the one you generated
      settings:
        url: "https://receiver.example.net/caphive"
```

The shape matters: `secret` under `credentials:` and `url` under `settings:`. The flat `{ url, secret }` in the
comment at the top of `webhook/simulator/contracts.yml` leaves both empty. Start that receiver with the same secret
in `SECRETS`. Each release links the credentials file from the repo, so this reaches staging with a deploy, which
restarts Puma and Sidekiq. After a hand change on the box: `sudo systemctl restart puma_IRM_staging sidekiq_IRM_staging`.

Readiness, on the server:

```
[info]    Webhook (webhook) — guide: docs/modules/integrations/live_testing/webhook.md
[ok]      connector reports configured? = true
[info]    connected by a form (an address the firm pastes in); no app registration
[info]    no integrations.webhook.sandbox credentials (integrations:live:contracts will skip)
[info]    real connections: none yet
```

The `data.url` in each message is built from `BASE_URL` and `BASE_DOMAIN` (with the firm's sub-domain). Readiness
doesn't show them for the webhook; check `.env.staging.<region>`.

## 4. Switch it on for the test firm

As a super-admin: **Admin › Entities** › the test firm › **Edit**.

1. Under **Permissions**, tick **Enable Integrations**.
2. Under **Enabled integrations**, tick **Webhook**.
3. Save.

With **Webhook** unticked, the card shows **Not enabled for your firm** and **Ask to enable**.

## 5. Connect for real

Sign in as the test firm's company admin.

1. Company menu › **Integrations** › **Available systems** › Webhook card › **Add endpoint**.
2. Page **Add webhook endpoint**. **Name**: `Live test receiver`. **Address**: your tunnel address with `/caphive`.
   Click **Add endpoint**.
3. You land on **Signing secret: Live test receiver** with "Live test receiver added". Click **Copy**. You have one
   chance: a reload shows "This secret was already shown. …", and the secret expires after 10 minutes unseen.
4. Start the receiver: `SECRETS=whsec_… python3 receiver.py`.
5. **Choose events** › tick all three › **All funds** › **Save events** ("Events saved"). Each event has an
   **Example message** showing the headers and JSON a receiver gets.
6. Health **Connected**, **Simulated** No, **Address** is the full URL. Note the id from the URL.

Messages that name the connection in brackets, such as "Webhook (…) paused", show the address's host, not the
name. Below, `<host>` means that.

## 6. Automated checks

On the staging server, from `/home/ubuntu/IRM/current`:

```bash
RAILS_ENV=staging bin/rails "integrations:live:readiness[webhook]"
RAILS_ENV=staging bin/rails "integrations:live:connections[webhook]"
RAILS_ENV=staging bin/rails "integrations:live:probe[<id>]"
RAILS_ENV=staging bin/rails "integrations:live:exercise[<id>]"            # dry run
RAILS_ENV=staging EXECUTE=1 bin/rails "integrations:live:exercise[<id>]"  # sends a signed ping
RAILS_ENV=staging bin/rails "integrations:live:contracts[webhook]"         # only with the sandbox block
```

| Command | Good output | What it proves |
|---|---|---|
| `readiness` | No `[MISSING]`; `real connections: {"connected" => 1}` after section 5 | The connector is available in this region |
| `connections` | `<id> webhook connected Live test receiver <firm> (<entity id>)` | The endpoint is real |
| `probe` | `[ok] status connected`, `[ok] Webhook switched on for <firm>`, `[info] no read-only contracts for Webhook; use exercise (test_message) instead` | Status and the firm's switch. It never calls the receiver |
| `exercise` (EXECUTE=1) | `[ok] test_message: sent (Activity entry <n>). Check it arrived in Webhook.` | The receiver prints `"event": "ping"`, `"signature": "valid (secret 1)"`, `"v1_count": 1`, `"agent": "CapHive-Webhooks/1.0"`, body `"type":"ping"`, `"data":{"message":"CapHive is connected to this endpoint."}` |
| `contracts` | `[ok]   a signed ping is accepted`, `[ok]   an unsigned message is refused`, `2/2 contracts match` | CapHive's signing still matches what the receiver guide tells receivers to check. The receiver must answer exactly `200` with a non-JSON body (an empty body is fine) |

On a refusal `exercise` prints `[MISSING] test_message: Refused — HTTP 410` and, like the button, moves the
endpoint to **Needs reconnecting** (WH-M10). It refuses to run while Webhook is switched off for the firm.

**Report**, after the manual tests:

```bash
RAILS_ENV=staging SINCE=8 bin/rails "integrations:live:report[<id>]"
scp <staging host>:/home/ubuntu/IRM/current/tmp/integration_live/webhook-<id>-*.md .
```

Check: **Status** `connected`, **Enabled for the firm** `yes`. Activity has `test_message` (trigger `manual`) and
`event_delivery` entries: trigger `event` for real events, trigger `manual` for **Retry** and **Replay**. Failed
entries read exactly as in section 7 ("Webhook refused CapHive's access", "The endpoint rejected it (404)",
"The endpoint redirected; give CapHive the final address", "Webhook was unavailable"). One `skipped` "Paused".
The webhook has no linked records, review items or mappings, and the report never prints the secret.

## 7. Manual tests

Keep the receiver's output open. "Activity" is the endpoint's **Activity** tab; each entry's **Message** shows the
JSON sent (never the signature). Reset the receiver with `rm -f status.txt sleep.txt` after each failure row.

| ID | Do this | Expect | Where to look |
|---|---|---|---|
| WH-M1 | Click **Send test message** | Flash "Test message sent"; receiver: `ping`, valid, answered 200 | Receiver; Activity **Test message** · **Delivered** |
| WH-M2 | Approve a capital call | One POST: header `X-CapHive-Event: capital_call.approved`, `X-CapHive-Attempt: 1`; body `type`, `version` `2026-11`, `data.fund` (id, name, currency), `data.subject` (CapitalCall, id, name), `data.url` opening the call, `data.figures.call_amount_cents` as a string and `due_date` | Receiver; Activity **Capital call approved** · **Delivered** |
| WH-M3 | Mark a remittance Paid in full | `capital_remittance.paid` with `figures.paid_count` and `total_count`; no investor name, id or amount anywhere in the body | Receiver |
| WH-M4 | Approve a distribution | `capital_distribution.approved` with `figures.gross_amount_cents` | Receiver |
| WH-M5 | Events tab › **Only these funds** › the second fund › **Save events**. Approve a call in the first fund. Switch back to the first fund | Nothing posted, no Activity entry; then the next call posts | Receiver; Activity |
| WH-M6 | **Actions** › **Pause**; approve a call; **Actions** › **Resume** | "Webhook (<host>) paused"; banner "Paused by <you> on <date>. …"; no **Send test message**; Activity **Skipped** "Paused"; nothing posted. After resume, the skipped event is not resent | Connection page; receiver |
| WH-M7 | `echo 404 > status.txt`; approve a call | Activity **Failed** "The endpoint rejected it (404)"; health stays **Connected**; one POST only | Activity; receiver |
| WH-M8 | Still on 404: Activity › **Retry** on that entry. Then `rm status.txt` and **Retry** again | Each Retry is a new entry with the **Retry** badge and the **same** `X-CapHive-Delivery` as the original; `"duplicate": true` in the receiver; the last is **Delivered**; **Retry** disappears from the original | Activity; receiver |
| WH-M9 | `echo 302 > status.txt`; **Send test message** | "Webhook rejected the message"; Activity "Webhook rejected the message"; an event fails "The endpoint redirected; give CapHive the final address" | Connection page; Activity |
| WH-M10 | `echo 410 > status.txt`; **Send test message** | "Webhook refused the message: CapHive's access was removed. Reconnect to fix this."; health **Needs reconnecting**; banner "The endpoint refused CapHive's messages on <date> (…). When the receiver is fixed, reconnect to resume."; each company admin gets one email "Action required: reconnect <firm>'s Webhook connection" and one bell alert. Approve a call: no POST, no entry, no second alert. Repeat with 401 and 403 if time allows | Connection page; email; bell; receiver |
| WH-M11 | `rm status.txt`; click **Reconnect** | "Live test receiver reconnected. Send a test message to check the receiver."; **Connected**; the secret is unchanged (receiver still says valid) | Connection page; receiver |
| WH-M12 | `echo 500 > status.txt`; approve a call; wait | The entry shows **Running** with "(<n> attempts)"; the receiver gets the same delivery id with `X-CapHive-Attempt` 1, 2, 3 … about 1, 2, 5, 10, 15 minutes apart; after the last, **Failed** "Webhook was unavailable"; health stays **Connected**. `rm status.txt`, then **Retry all failed (<n>)** delivers it | Activity; receiver |
| WH-M13 | `echo 429 > status.txt` (sends `Retry-After: 30`); approve a call; after the first attempt `rm status.txt` | Second attempt about a minute later (the longer of CapHive's wait and Retry-After), then **Delivered** with "(2 attempts)" | Activity; receiver |
| WH-M14 | `echo 15 > sleep.txt`; **Send test message** | After 10 s: "Webhook was unavailable. Try again shortly."; Activity **Failed** "Webhook was unavailable" | Connection page |
| WH-M15 | **Rotate secret** › read the modal › **Rotate secret** | Secret page "New signing secret issued. The old one keeps working for 24 hours."; copy it. Don't restart the receiver yet: **Send test message** shows `v1_count: 2`, valid with the old secret. Restart with `SECRETS=<new>` only: still valid. Security Events "Webhook signing secret rotated" | Receiver; Security Events |
| WH-M16 | Start the receiver with a wrong secret; **Send test message** | Receiver answers 401: "Webhook refused the message: …"; **Needs reconnecting**. Fix the secret, **Reconnect** | Receiver; connection page |
| WH-M17 | Activity › **Replay events…** › today › **Replay** | "Replaying <n> events from … to …"; each event once more with its original delivery id and `X-CapHive-Replay: 1`; entries carry **Replay**. A range over 92 days: "Replay at most 92 days at a time."; start after end: "The start date is after the end date." | Activity; receiver |
| WH-M18 | **Add endpoint** with `http://…`, `https://user:pw@<tunnel>/x`, `https://localhost/x`, `https://10.0.0.5/x` | "The address must start with https://"; "Take the user name and password out of the address"; "That address is on a private network; CapHive only posts to public internet addresses" (last two) | Form |
| WH-M19 | Admin › Entities › untick **Webhook**. Open the endpoint; approve a call | Health **Not enabled**; banner "Webhook isn't enabled for your firm, so nothing is sent or fetched. Its settings and history are kept."; no POST, no entry. Status unchanged (not paused). **Send test message** is not offered. Tick it again; the next event posts | Connection page; receiver |
| WH-M20 | Optional, writes to staging. Leave `status.txt` at 500 until an entry fails, then: `RAILS_ENV=staging bin/rails runner 'c = IntegrationConnection.find(<id>); c.update_columns(first_failed_at: 25.hours.ago); IntegrationSweepJob.perform_now'` | Health **Sync failing**; banner "Webhook has been failing since <date>. CapHive keeps retrying."; one email "<firm>'s Webhook connection is failing". `rm status.txt` and **Send test message**: back to **Connected**, no email | Connection page; email |
| WH-M21 | **Disconnect** › **Disconnect** | "Webhook (<host>) disconnected. Its activity history is kept."; nothing more posted; no **Reconnect** or **Rotate secret** | Connection page; Security Events "Integration disconnected" |

Note on WH-M19: while the webhook is off for the firm, **Send test message** is not offered and nothing is posted.

## 8. Clean up

1. **Disconnect** every test endpoint.
2. Stop the receiver and the tunnel. A quick tunnel's address dies with it.
3. Delete test calls and distributions if the firm is shared.
4. Remove the `integrations.webhook.sandbox` block if you added one.
5. Leave **Enable Integrations** and **Webhook** as the ticket says.

## 9. Sign-off

1. Run the report with `SINCE` covering your session.
2. Fill in its **Manual review** table: one row per WH-M id, pass or fail, notes. Paste the receiver's output for
   WH-M2, WH-M8, WH-M15 and WH-M17 into the notes.
3. Attach the report and the `readiness` / `probe` / `exercise` (and `contracts`) output to the ticket.

## Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| "The address must start with https://" | `http://` or no scheme | Use the tunnel's `https://` address |
| "Take the user name and password out of the address" | `user:pw@` in the address | Put credentials elsewhere; CapHive signs instead |
| "That address is on a private network; CapHive only posts to public internet addresses" | The host is, or resolves to, a private, loopback or link-local IP | Use a public name (the tunnel) |
| "The address resolves to a private network" (Activity) | The name was re-pointed to a private IP after it was saved | Point it back, or add a new endpoint |
| "CapHive couldn't find that address (DNS)" | The name doesn't resolve from staging (a stopped quick tunnel) | Restart the tunnel; a new name means a new endpoint |
| "That isn't a web address CapHive can post to" / "The address can be at most 500 characters" | Malformed or too long | Fix the address |
| "Webhook endpoints can't be added while CapHive support is signed in as you." | Support's Login as | Sign in as the admin directly |
| "This secret was already shown. CapHive can't show it again. …" | The page was reloaded, or 10 minutes passed | **Rotate secret** |
| Receiver says `INVALID` | Wrong secret, or the body was changed before checking | Check `SECRETS`; check against the raw bytes |
| Receiver says `stale` | Clock skew over 5 minutes | Fix NTP on the receiver or staging |
| "Webhook refused CapHive's access" | The receiver answered 401, 403 or 410 | Fix the receiver; **Reconnect** |
| "The endpoint rejected it (<code>)" | Any other 4xx | Fix the receiver; **Retry** |
| "The endpoint redirected; give CapHive the final address" | A 3xx answer | Use the final address in a new endpoint |
| "Webhook was unavailable" / "Webhook was unavailable. Try again shortly." | 429, 5xx or no answer in 10 s | Make the receiver answer fast; **Retry** |
| "CapHive couldn't reach the endpoint" | Connection refused or reset; staging egress blocked | Check the tunnel; run the egress `curl` from section 1 on the Sidekiq host |
| "The endpoint's HTTPS certificate wasn't accepted" | Self-signed or expired certificate | Use a trusted certificate (tunnels provide one) |
| No POST and no Activity entry for an event | Event not ticked, fund filtered out, Webhook off for the firm, or the endpoint is Needs reconnecting / Disconnected | Events tab; section 4; **Reconnect** |
| Contract `an unsigned message is refused` fails with `status 200, expected 401` | The sandbox receiver doesn't check signatures (a request bin) | Use the script above |
| Contract fails with `body is object, expected string` | The receiver answers with a JSON body | Answer with an empty or plain-text body |
