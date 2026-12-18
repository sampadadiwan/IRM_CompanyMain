# Passkey sudo window — design note

Status: building (branch `passkey-sudo`, 2026-12-18). Mocks: https://claude.ai/artifact/PXBuBpNmYxriRyyjs39oTt

## The problem

A stolen or unattended signed-in browser can approve a capital call or delete a fund: the only check
today is the "Are you sure?" popup, which proves nothing about who clicked it. Passkeys already exist
(My profile › Passkeys, `WebauthnCredential`, `PasskeyAssertion`) but only confirm Agent Outbox approvals.

## The flow (one user, Priya, firm has the switch on)

1. 10:14 — Priya clicks **Approve** on capital call "Q4 2026 Drawdown" and **Proceed** in the usual popup.
2. The server sees an approve with no open sudo window and does **not** approve. It answers with the
   "Confirm it's you to approve" modal (Immediate Actions cards + **Confirm with passkey**).
3. She touches the fingerprint sensor. The browser signs a one-time challenge; the server verifies it
   (`PasskeyAssertion`), opens a **10-minute sudo window** in her session, and the modal **replays the
   original request** — the call is approved. Header shows "Confirmed · 9:59 left".
4. 10:20 — she deletes a document. Inside the window: the normal popup only, no passkey.
5. 10:26 — another delete. Window closed at 10:24 → the modal again (step 2).
6. Her colleague Ravi has no passkey: the modal says "Add a passkey to approve" and links to My profile ›
   Passkeys. Nothing happens to the record.

## Decisions (owner, 2026-12-18)

| Decision | Why |
|---|---|
| **Passkey only.** Two-factor codes never open the window, even for users who have 2FA. | A code can be phished or read off a hijacked WhatsApp; a passkey is bound to the site and the device. One rule for the whole app (Agent Outbox is being changed to match). |
| **Sudo window, GitHub-style**, 10 minutes from the confirmation, not extended by activity. | Per-action prompts are tedious in an approval session; 10 min (not GitHub's 2 h) because these actions move money or destroy records. |
| **All approvals and all deletes** are gated: every non-GET `destroy*`, `approve*`, `unapprove*` action, and `bulk_actions` whose `bulk_action` is approve/delete. A short exemption list covers personal housekeeping (sign-out, favorites, notifications, grid preferences…). | The owner asked for all; exemptions are only things that touch no business record. |
| **Per-entity switch** `enable_passkey_sudo`, off by default. | Firms enrol staff in passkeys before turning it on; once on, a user without a passkey is blocked. |
| Adding a passkey stays as today (no extra 2FA step). | Owner's call. |
| Login-as (support) can never open a window. | The passkey belongs to the client user, not support staff. |

## Not covered

- Bearer-token API, MCP tools and Jarvis tool calls (no browser, no passkey) — not gated.
- The Administrate admin console (inherits `Administrate::ApplicationController`, not ours).
- GET routes that change data (there should be none; DatabaseSelector blocks writes on GET anyway).

## How it is built

- `WithPasskeySudo` (controller concern, in `ApplicationController`): `before_action` that decides
  "gated?" and, when no window is open, renders the sudo prompt instead of running the action:
  turbo-stream modal for Turbo requests, a full page for plain HTML, JSON 403 for JSON.
- The prompt carries a hidden **replay form** (same method, path and params, minus the CSRF token) that
  the browser re-submits after the passkey check — so all ~190 existing delete/approve buttons work
  unchanged.
- `PasskeySudoController`: `options` (a fresh random challenge kept in the session, 2 minutes),
  `create` (verify → open window → security event), `destroy` (End now).
- Window state lives in the (encrypted cookie) session: until-time + user id + credential id. Sign-out
  resets the session, so it ends the window.
