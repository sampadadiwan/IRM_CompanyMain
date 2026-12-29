# Proposal: KYC registry cleanup

## Why

Six CKYC/KRA changes were archived on 2026-12-24 while some of their work was still open: two logs that write
investor data to the Rails log, Digio-era CKYC connection fields, restore-ckyc-1-0's deploy notes, the real CVL
calls that settle two open assumptions, and the production Elastic IP limit. This change keeps them on the open
list. Each task names the archived change it came from; that change's design, LLD and tasks hold the detail.

## What Changes

- Remove `Ckyc::Cersai::ExchangeLog` and `Kra::Cvl::ExchangeLog` once direct lookups have worked on production for a week.
- Remove the Digio-only fields from the CKYC connection, and write the live CKYC connection's main spec (left out
  when ckyc-2-0-digio and ckyc-direct-cersai-1-3 were archived without syncing).
- Finish restore-ckyc-1-0's post-deploy steps, env-file comments and rubocop pass.
- Run the real CVL connection test and lookup that kra-direct-cvl deferred.
- Raise the production Elastic IP limit.

## Capabilities

None. No behaviour in the specs changes (`skip_specs: true`).
