# Post-deploy steps — add-jarvis-outbox

The Agent Outbox (drafts AI agents make for investors, approved by a person with a passkey or two-factor code) ships switched
off for every firm. These steps check passkey configuration and the hourly upkeep, then run the phase exit test on the made-up
Demo Capital firm on staging. Design: `openspec/changes/add-jarvis-outbox/design.md`.

## staging_in

### agent-outbox-demo — Switch on the Outbox for Demo Capital and run "Send five, hold Bluepeak"
Switch on Agent outbox for Demo Capital (Admin › Entities), then:
```
bundle exec rake jarvis:seed_demo
```
Run "Send five, hold Bluepeak" end to end. Done when 5 reminders are sent, 1 is held, and the captured mails have been seen.

### agent-outbox-qa — Run the QA checklist
Run `openspec/changes/add-jarvis-outbox/qa-checklist.md` on the staging build and fill in the sign-off table.

## production

### agent-outbox-webauthn-config — Confirm the passkey host
Passkeys bind to the host. Confirm `BASE_URL` is `https://app.caphive.com` (IN) or `https://app.caphive.us` (US), then in a Rails
console:
```
WebAuthn.configuration.rp_id
```
Done when it prints this region's host.

### agent-outbox-cron — Confirm the hourly upkeep is scheduled
Expiry and withdrawal of drafts must run. In a Rails console:
```
Sidekiq::Cron::Job.find("AgentOutboxUpkeepJob")&.cron
```
Done when it prints `7 * * * *`.

### agent-outbox-prod-off — Confirm the Outbox is still off
Nothing to switch on. Confirm no firm has the Agent outbox permission ticked unless product decided so (Admin › Entities).
