# Instant sync

Salesforce, HubSpot and Dynamics 365 connections fetch won deals every hour. With **Instant sync** the CRM tells
CapHive when something changes and CapHive fetches within a minute.

## How it works

1. On the connection's **Instant sync** tab, a company admin clicks **Turn on**. CapHive shows a **push address**
   (`https://<your CapHive address>/integrations/push/<connection id>`) and a **token** (`chpush_…`), once.
2. In the CRM, an automation POSTs to the address with the header `X-CapHive-Token: <token>`
   (`Authorization: Bearer <token>` works too). No body is needed; anything sent is ignored.
3. CapHive answers `202` and fetches as it always does, with its own sign-in. A burst of pushes is one fetch now and
   one a minute later.

| CapHive answers | Meaning |
|---|---|
| `202 {"status":"syncing"}` / `{"status":"queued"}` | Fetching now / in under a minute |
| `409 {"status":"not_syncing"}` | The connection is paused, needs reconnecting, or Integrations or this integration is off |
| `401` | Wrong token, Instant sync off, or no such connection |

## Setting it up

- **Salesforce:** a Named Credential for the push address with a custom header `X-CapHive-Token`; a record-triggered
  Flow on Opportunity when IsWon becomes true; an HTTP Callout (POST) to the named credential.
- **HubSpot:** a deal-based workflow enrolled when Deal stage is Closed won; *Send a webhook*, POST, API key in a
  request header named `X-CapHive-Token`.
- **Dynamics 365:** a Power Automate flow on Dataverse "When a row is added, modified or deleted" (Opportunities,
  `statecode eq 1`) with an HTTP action, POST, header `X-CapHive-Token`.

## Security

- The token is shown once; CapHive keeps only its SHA-256. **New token** replaces it at once; **Turn off** removes it.
- The push carries no data CapHive uses: it can only make CapHive fetch sooner, never change what is fetched.
- Only the firm's own company admin turns it on (not CapHive support signed in as them).

## FAQ

**Q: Do I still need the hourly sync?**
Yes, it keeps running. Instant sync only makes changes arrive sooner; if a push is lost, the next hourly sync picks the change up.

**Q: What happens if the token leaks?**
Someone could make CapHive fetch more often — at most about once a minute — and nothing else. Click **New token** and update the CRM.

**Q: Why does a push answer 409?**
The connection can't fetch right now: it is paused, needs reconnecting, or Integrations or this integration is switched off for the firm. Fix that and pushes work again.
