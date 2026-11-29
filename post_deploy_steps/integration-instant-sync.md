# Post-deploy steps — integration-instant-sync

None — Instant sync is off for every connection until a firm admin enables it on the connection's Instant sync tab,
which issues that connection's own token. No migration, region credential, flag or cron job. Real CRM setup (a
Salesforce Flow, a HubSpot workflow, a Power Automate flow) is per firm: `docs/modules/integrations/instant_sync.md`.
