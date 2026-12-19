# Deleted documents lookup ("who deleted it?")

## Problem

Clients often ask whether any documents were deleted (a remittance notice, anything in a data room) and who
deleted them. The answer already existed on the Deleted Documents screen (`/documents/show_deleted`, "Deleted By"
column), but only to someone who knew to open it, and it could not be asked of Jarvis or an AI client over MCP.

## Flow (example)

Meera asks Jarvis: "Were any documents deleted from the Fund 1 data room last month, and who deleted them?"

1. Jarvis calls `list_deleted_documents` with `folder_name: "Fund 1 Data Room"`, `deleted_from: 2026-11-01`,
   `deleted_to: 2026-11-30`, then `show_table`.
2. The tool finds the folder (exact name; several matches come back as a list to ask about), takes the folder and
   every folder below it, and returns the newest deletions first:
   `Call Notice Anil.pdf | /Fund 1 Data Room | CapitalRemittance | Anil Kulkarni | 10 Nov 2026 | Arjun Rao | 203.0.113.7`.
3. Jarvis says one sentence ("Two documents, both by Arjun Rao, on the 10th") and the table card shows the rows and a
   link, "Deleted records with Restore", to `/documents/show_deleted?folder_id=..&deleted_from=..&deleted_to=..`.
   The link is never read aloud. Restoring is done on that screen by a person; there is no restore tool.

## What and why

| Piece | What | Why |
|---|---|---|
| `DeletionAudit` (`core/base/services`) | `users_for(model, ids)` gives `{id => {user, at, ip}}` in ONE query on the `(auditable_type, auditable_id, version)` index, selecting only the columns it needs; `deleted_by` filters on it. | `audits` is huge. The screen's "Deleted By" and the tool read the same function so they cannot disagree. A deletion with no signed-in user (job, import, cascade) has no user and reads "System". Soft-deleted users are still named. |
| `DeletedRecordFilters` (`core/documents/services`) | folder (+ subfolders, deleted ones too), owner / fund / call / investor, deleted from-to (inclusive), deleted by. | The tool and the screen apply the very same filters, so the link opens exactly the rows counted. |
| `DeletedDocumentAccess` | Firm scope (`policy_scope`), then, for non-admins, only what they could open before the deletion: public, or owner visible and folder not private. Folders: private ones hidden. | `DocumentPolicy.openable_by_firm_staff` builds on default scopes that hide deleted folders, which is exactly the "whole data room folder removed" case, so the rule is restated with `with_deleted`. A user must not learn that a document they could never open existed. |
| `list_deleted_documents` (`deleted_document.yml` + `ListDeletedDocumentsTool`) | `kind: documents` (default) or `folders`; filters above plus `name_contains`; at most 50 rows, `total_matching` on each. | One tool with a kind flag, not two, so a data-room question is one call. Surface (name, params, caveats) is generated from the YAML like every MCP tool. Unreadable dates are refused, never ignored, because an ignored filter looks like a filtered answer. Only `pluck` of the page's columns; at most 5000 candidates are checked for a non-admin or a "deleted by" filter. |
| Link | Every answer carries `deleted_list_link` (documents or folders screen) with the same filters. Jarvis draws it under the table (`JarvisAnswerTable`, only `/documents|folders/show_deleted` paths) and the instruction tells it not to read it out. | Restore lives on that screen. |

`deleted_at` is ISO 8601 in the tool result; Jarvis's table formats it with `l(...)`.

## Not covered

Restore (by design), and the `show_deleted` screen itself still shows every deleted row the firm scope allows
(the narrower access rule applies to the tool). Under a Jarvis "This page" limit the lookup is narrowed to the
page's record: `fund_id`, `capital_call_id` or `investor_id` on those pages, and `owner_type` + `owner_id` on any other record
page (a remittance, a commitment), so it lists what was filed on that record. A folder page has no page record, so no limit applies there.

Tests: `features/ai/jarvis/deleted_documents.feature`; drift guard `features/ai/mcp_server/mcp_ontology.feature`.

## Cap on the "deleted by" search

Who deleted a record lives in `audits`, so a `deleted_by` filter looks at the newest 5,000 deleted records that
pass the other filters (`DeletionAudit::MAX_FILTER_CANDIDATES`). When the firm has more, the answer carries
`searched_latest: 5000` and a `note` ("Searched the latest 5,000 deletions only ... give deleted_from and
deleted_to to look further back") for the model to say. Dates are applied before the cap, so a date range
reaches older rows. 

For non-admins, when more than 5,000 deleted documents have to be access-checked, the answer carries
`access_checked_latest: 5000` and a note ("narrow by folder or dates to look further back"); it is never truncated silently.
