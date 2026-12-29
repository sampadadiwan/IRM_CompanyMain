# Granola — real connection: setup and testing

Granola has API keys, not a sign-in, and **no sandbox**. Use a test workspace, never a client's. CapHive only reads.

Overview and rake tasks: [README.md](README.md). Design: `openspec/changes/granola-notes-sync/`.

## 1. What you need

| Item | Notes |
|---|---|
| Granola workspace on **Business** or **Enterprise** | API keys need it; paid |
| A workspace admin | Creates the workspace key |
| Tunnel, app registration, credentials | None |

## 2. Create the key

1. In Granola: **Connect › Workspace API keys** › create a key.
2. Give it access to notes. A "Notes by ID" key connects but lists nothing.
3. Copy the key (`grn_…`).

## 3. Switch it on

Admin › Entities › the firm › Edit: **Enable Integrations**, and under **Enabled integrations** tick **Granola**.

## 4. Connect

Settings › Integrations › Granola › **Connect** › paste the key. Expect "Granola connected" and the last 4 characters.

## 5. Automated checks

```bash
bin/rails "integrations:live:readiness[granola]"
bin/rails "integrations:live:probe[<id>]"      # reads only
```

`integrations:live:contracts[granola]` needs `integrations.granola.sandbox: { credentials: { api_key } }` with the test
workspace's key; otherwise it is skipped.

## 6. Manual tests

| ID | Do this | Expect |
|---|---|---|
| GR-M1 | Connect with a wrong key | "Granola rejected this API key. Check it and try again."; nothing saved |
| GR-M2 | Connect with a good key | Connected; listed in Integrations |
| GR-M3 | Connect again | "Granola is already connected. Reconnect or disconnect it first." |
| GR-M4 | Add an approved investor contact to a meeting in Granola, wait for its summary, **Sync now** | One note on that investor; the connection's **Meetings** tab shows it under Filed |
| GR-M5 | A meeting with contacts of two investors, **Sync now** | Under To review; **Choose…** files it |
| GR-M6 | Change the summary in Granola, **Sync now** | The note follows. Edit the note in CapHive, change Granola again: the note stays |
| GR-M7 | As a partner who isn't an admin: My profile › Granola › **Connect** with their own key | Connected; their private notes are in their notes |
| GR-M8 | Share an old note into a space; edit a note older than 90 days; **Sync now** | Answers open questions 1 and 2 in the design: record what happened there |
| GR-M9 | **Disconnect** | Activity and notes kept |

## 7. Clean up

Disconnect in CapHive, then revoke the key in Granola. CapHive can't revoke it.
