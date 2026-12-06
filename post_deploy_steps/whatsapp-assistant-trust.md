# Post-deploy steps — whatsapp-assistant-trust

The WhatsApp assistant now answers only users whose own **Whatsapp enabled** switch is on (My Profile), pools
every login on a number, applies the Support Assistant's limits to the LP Assistant, saves every bot message,
and adds a read-only **WhatsApp Conversations** tab for company admins. The users index migration runs with the
deploy. Design: `openspec/changes/whatsapp-assistant-trust/design.md#post-deploy-steps`.

## staging_in

### wa-trust-test-users — Switch WhatsApp on for the staging test logins
The assistant no longer answers a number whose logins all have WhatsApp off. For each staging test login used
on WhatsApp, open **My Profile**, turn on **Whatsapp enabled** and save.
Done when "hi" from the test phone gets the assistant's welcome, not "WhatsApp is turned off in your CapHive
profile".

### wa-trust-qa-checklist — Run the QA checklist
Run `openspec/changes/whatsapp-assistant-trust/qa-checklist.md` (or its archived copy) on the staging WATI
number and record the sign-off.

## production

### wa-trust-migration — Confirm the users index migration ran
In the deploy log, find `AddIndexUsersOnCallCodeAndPhone` under `db:migrate`.
Done when it shows as migrated. If it is missing, run `bin/rails db:migrate:status | grep 20261206130000`
on the primary app server and tell the developer.

### wa-trust-smoke — Smoke-test the live number
From an internal test login with **Whatsapp enabled** on, message the live WATI number "hi", then ask one
question. As a company admin of that fund manager, open the LP Assistant's **WhatsApp Conversations** tab.
Done when the welcome ends "<fund manager> can see this conversation.", the question is answered, and the
conversation is listed with its messages.
