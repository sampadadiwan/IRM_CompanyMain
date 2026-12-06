# Post-deploy steps — add-support-assistant

The Support Assistant (openspec/changes/add-support-assistant) ships switched off: no firm has the
"Enable Support Assistant" permission until CapHive ticks it. The deploy builds the assistant's copy of
the code on every app box (`support_assistant:build_code_copy`, after `deploy:updated`, non-fatal);
these steps confirm the copy and switch on the pilot.

## all

### code-copy-check — Confirm the Support Assistant code copy on every app box
On each app box, in the current release:
```
RAILS_ENV=<env> bundle exec rake support_assistant:code_copy_status
```
Done when `Current:` is the deployed revision on every box. If a box shows `(none)` or an older revision,
read the deploy log line `Support Assistant code copy …`: `NOT published — secret found in:` names the
files to fix (the previous copy stays in use; super users got a bell alert). Re-run
`RAILS_ENV=<env> bundle exec rake support_assistant:build_code_copy` once fixed.

## production_in

### pilot-switch — Switch the Support Assistant on for the pilot firm
Admin › Entities › <pilot firm> › Permissions: tick **Enable MCP** and **Enable Support Assistant**.
The firm's own admin must also have AI client integration on (Settings) with the pilot users' roles
allowed. Done when a pilot GP user sees **Need help? Ask Customer Support** on the dashboard and gets an
answer with "Based on app version …" under it.

## production_us

### pilot-switch-us — Switch the Support Assistant on for a US pilot firm
None until a US pilot firm is chosen — answer `skip no US pilot yet`. When one is, do the same as
production_in's pilot-switch on production.us (the regions are independent; nothing is shared).

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/add-support-assistant/qa-checklist.md` on staging and record the sign-off.
