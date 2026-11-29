# Post-deploy steps — xero-statements-funds

None — statements mode uses the region's existing Xero app and the redirect URI added by `xero-fund-ledger-sync`
(see its post-deploy steps). No migration: the mode lives in the connection's settings, set only for new connections,
so existing ledger connections are unchanged. No flag, credential or cron job.
