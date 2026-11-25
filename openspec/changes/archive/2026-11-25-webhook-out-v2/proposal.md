# Event Connections v2 (funds, replay, the message sent): Proposal

> **Audience:** Business team, product, QA, support. **Companions:** [Business rules](business-rules.md) · [Tasks](tasks.md)

## Why

- A firm with a deal team and an accounts team wants **one fund's** events in one channel or system, not every fund's.
- A receiver that was down for a day, or lost data, needs the events of a **date range** again — Retry only covers failures of the last 7 days.
- Support and the firm's developer can't see **what was sent** for an Activity entry.

## What Changes

1. **Funds** (Events tab, Slack, Teams and webhook): All funds, or Only these funds (the firm's own funds; at least one).
   Events of other funds aren't sent and leave no Activity entry.
2. **Replay events…** (Activity, connections that send events): every business event delivered or failed between two
   dates — at most 92 days, 500 events — sent once more as a new entry marked Replay. A webhook keeps the original
   delivery id and adds `X-CapHive-Replay: 1`, so a receiver can choose to process it again or drop it.
3. **Message** on each event entry in Activity: the webhook's JSON (never the signature header); Slack's and Teams's
   sentence as the channel shows it.
4. Fix found on the way: a retried webhook message carried `retry_of` inside `data`; `data` now has the event's fields only.

## Capabilities

### Modified Capabilities
- `integrations/events`: fund filter, replay, message view.
