# Privilege escalation, Login as, and signed links — review and fixes (brief for the coding agent)

- **Source:** review on 2026-12-06 of three areas: gaining rights you should not have, support signing in as a client, and links that carry a signed id.
- **Method:** code reading only. Nothing was run, and no live box was checked. Each finding says what to confirm first.
- **Earlier reviews already hardened these areas** (2026-07, 2026-10, 2026-11). The list under "What already holds" is their work; do not redo it. The findings below are what is still open.
- **You are fixing nine findings.** Nothing is coded yet.

## Key terms

| Term | What it is | Where |
|---|---|---|
| Support user | CapHive staff with the `support` role | `User#support?` |
| Super user | CapHive staff with the `super` role; manages mappings and the admin panel | `User#super?` |
| Support mapping | A row that lets one support user into one client firm until an end date | `SupportClientMapping` |
| Switch | The support user moves into the mapped firm and gains `company_admin` there | `SupportClientMapping#switch` |
| Login as | The support user's session becomes a named client user's session | `UsersController#login_as` |
| Login-as allowlist | The mapping's `enable_user_login` flag and `user_emails` list that permit Login as | `SupportClientMapping#allow_login_as` |
| Acting session | A session where support is signed in as a client (`session[:support_user_id]`); `User#support?` is true in it | `with_authentication.rb:55` |
| Admin panel | `/admin`, the Administrate screens, open to support and super users | `Admin::ApplicationController` |
| Signed link | A URL carrying a signed, expiring token instead of a login | table in the SG section |

## How support reaches a client account today

```mermaid
flowchart TB
    SU["Super user"] -- "creates mapping (firm, end date, login-as allowlist)" --> M["Support mapping"]
    M --> SW["Switch: support becomes company admin in the firm"]
    M --> LA["Login as: support becomes one client user"]
    LA -- "gate: UserPolicy#login_as? + allowlist + own 2FA" --> CS["Acting session"]
    M --> AD["Admin panel: users of mapped firms"]
    AD -. "LA2: set password / email / roles, no allowlist" .-> CS
    LA -. "LA1: target may be a super or support user" .-> SUP["Super rights"]
    CS -. "PE1: edit any user in any firm" .-> ANY["Any user's profile"]
```

## Findings

| # | Severity | Finding | Main files |
|---|---|---|---|
| LA1 | High | Login as accepts a target who holds the `support` or `super` role | `user_policy.rb:131` |
| LA2 | High | In the admin panel a support user can set a client user's password, email, roles and firm, with no allowlist check | `user_dashboard.rb:86`, `Admin::UsersController` |
| PE1 | High | A support user, or an acting session, can edit **any** user in **any** firm | `user_policy.rb:40`, `users_controller.rb:609` |
| PE2 | Medium | Support can reset the two-factor method of any user, including super users | `user_policy.rb:113` |
| LA3 | Medium | The magic-link door has fewer checks than Login as when a support user opens a client's link | `users_controller.rb:206` |
| PE3 | Low | `User#enable_support` is user-editable but does nothing; `User#update_support` is dead code | `user.rb:413`, `users_controller.rb:624` |
| SG1 | Medium | KYC and KPI shared links stay valid after the recipient loses access | `application_record.rb:234` |
| SG2 | Low | The approval answer link accepts a deactivated user and does not re-check the recipient | `approval_responses_controller.rb:133` |
| SG3 | Low | Shared links are signed with the raw app secret through hand-built verifiers | `application_record.rb:219`, `doc_share_token_service.rb:9` |

Do them in this order: LA1, PE1, LA2, PE2, LA3, SG1, SG2, SG3, PE3.

---

## LA1 — Login as accepts a support or super user as the target

**What is wrong**
- `UserPolicy#login_as?` checks the **actor** (role, own two-factor, mapping, allowlist). It never looks at the **target's** roles.
- The mapping is looked up by the target's `entity_id`. A support or super colleague who has switched into a client firm has that firm's `entity_id`.
- Login as skips the target's two-factor on purpose.

**Worked example (before)**
- Setup: Golden Angels (entity 18). Asha (support) has a mapping to it with Login as allowed. Vikram (super, also support) has his own mapping and is switched into Golden Angels.
- Asha opens Vikram's user page and clicks Login as. The policy finds her mapping for entity 18 and allows it.
- Asha's session is now Vikram's. `current_user.has_role?(:super)` is true, so `/admin` and mapping management are open to her.

**Fix**
1. In `UserPolicy#login_as?`, refuse when the target holds `support` or `super` (use `has_cached_role?` on `record`), whatever the mapping says.
2. Also refuse when `record.id == user.id`.
3. Hide the Login as button for such targets (`admin/users/show.html.erb`, `users/show.html.erb`) using the same policy call.

**Same example (after)**
- Asha sees no Login as button on Vikram's page; a direct `POST /users/<vikram>/login_as` gets "Access Denied" and no session change.

**Tests** (`features/security/login_as_targets.feature`, through the real button; the direct post under `features/api/` style steps already used for X6/X7)
- LA1-X1 — Edge case: support cannot Login as a switched-in super user.
- LA1-X2 — Edge case: support cannot Login as a switched-in support user.
- LA1-H1 — Happy path: support with an allowed mapping still logs in as a client employee, and `support.signed_in_as` is recorded.

---

## PE1 — A support user or acting session can edit any user in any firm

**What is wrong**
- `UserPolicy#update?` ends with `|| support?`. `support?` is true for every support user **and** for every acting session, with no check on the target's firm.
- `UsersController#set_user` is `User.find(params[:id])` — not scoped.
- `user_params` lets a non-admin send `first_name`, `last_name`, `phone` and `call_code` (when the target has no number), `whatsapp_enabled`, `two_factor_enabled`, `signature`, `dept`, `tag_list`, `properties`.
- `show?`, `view_two_factor?` have the same `|| support?`.

**Worked example (before)**
- Asha is mapped only to Golden Angels. She sends `PATCH /users/9001` where user 9001 is Blue Peak's finance head, who has no phone on file: `phone: 9800000000, call_code: 91, whatsapp_enabled: true`.
- The update is allowed. Blue Peak never granted support access.
- That number now identifies user 9001 on WhatsApp (`WhatsappAgentJob` finds the user by phone), and WhatsApp becomes an offered two-factor channel for them (`whatsapp_otp_enabled?`).
- **Confirm first:** whether a WhatsApp login link can still be requested for that user (`LlmChat#get_login_link`, `WhatsappChatJob`). If yes, this is an account takeover; if no, it is still a cross-firm write.

**Fix**
1. In `UserPolicy`, replace the bare `support?` in `show?`, `update?`, `view_two_factor?` with a rule that needs the target's firm: the support user's **own role** (`has_cached_role?(:support)`) **and** an enabled mapping to the target's firm whose firm has `enable_support` — the same test `BaseScope#resolve_admin` uses. Put it in one private method.
   - For an advisor target, use `advisor_entity_id` as `login_as?` does (R5).
2. An **acting session** gets the acted-as user's own rights only: do not treat `support_user_id` as support in `UserPolicy`.
3. A support or super target may be edited only by themselves or a super user.
4. `create?` and `new?`: keep `support?` only together with the same mapping test on `record.entity_id`.
5. Do not change `user_params`; the policy is the gate.

**Same example (after)**
- Asha's `PATCH /users/9001` is refused; user 9001 is unchanged. Her edit of a Golden Angels employee still works.

**Tests** (`features/security/support_user_edit_scope.feature`)
- PE1-X1 — Edge case: support cannot open or edit a user of a firm they are not mapped to.
- PE1-X2 — Edge case: an acting session (support as a plain employee) cannot edit another user.
- PE1-X3 — Edge case: support cannot edit a super user.
- PE1-H1 — Happy path: support edits a user of a mapped firm.

---

## LA2 — The admin panel lets support take over a client user without the allowlist

**What is wrong**
- `/admin` is open to support and super users. `Admin::UsersController` has no overrides.
- `UserDashboard::FORM_ATTRIBUTES` includes `entity`, `email`, `password`, `password_confirmation`, `phone`, `active`, `advisor_entity`, `roles`, `regions`, `permissions`.
- Administrate authorises with `UserPolicy#update?` (true for support) and scopes with `BaseScope#resolve_admin` (users of mapped firms).
- So a support user with **any** enabled mapping can set a client user's password or email and sign in as them. The login-as allowlist is not consulted and no `support.signed_in_as` event is written.
- `forbid_bad_role` blocks adding `super`, but not `support` or `company_admin`.
- The scope includes colleagues switched into the firm, so their password and email are editable too.

**Worked example (before)**
- Golden Angels' mapping for Asha has Login as **off**. Asha opens Admin › Users › Meera › Edit, sets a new password, signs out and signs in as Meera. Nothing records that support entered Meera's account.

**Fix**
1. Add `UserPolicy#admin_update?` (and `admin_create?`): super users only. Make `Admin::UsersController` authorise `create`, `update`, `destroy` with it; support keeps read-only index and show.
2. For super users, remove `password`, `password_confirmation` and `roles` from the form unless there is a real need; **ask the user** which of these super users still use before removing. `entity` stays out for everyone (the S3 rule: a user never moves firm from a form).
   - Decided 2026-12-11: super users keep **Roles** on both the new and edit admin forms (`User#forbid_bad_role` still refuses `super`). Password stays on the new form only.
3. Check the other admin controllers that change access and apply the same super-only rule where support can edit: `roles`, `access_rights`, `investor_accesses`, `entities` (permissions), `entity_settings`. List what you find before changing them.

**Same example (after)**
- Asha can view Meera in Admin › Users; Edit is not offered and a direct `PATCH /admin/users/<meera>` is refused.

**Tests** (`features/security/admin_users_super_only.feature`)
- LA2-X1 — Edge case: a support user cannot change a client user's password in the admin panel.
- LA2-X2 — Edge case: a support user cannot add a role to a user in the admin panel.
- LA2-H1 — Happy path: a super user can still edit the fields left on the form.

---

## PE2 — Support can reset any user's two-factor method

**What is wrong**
- `UserPolicy#reset_two_factor?` ends with `|| support?`, with no firm or role check on the target.
- Resetting clears the method; the user picks a new one at next sign-in. Combined with LA2 (password) this defeats two-factor on any account, including a super user's.

**Fix**
1. Use the PE1 mapping rule: support may reset only for users of a mapped firm, and never for a support or super target (only that user or a super user may).
2. Not in an acting session.
3. Confirm a `SecurityEvents` row is written for a reset by someone other than the user; add one if missing.

**Tests** (add to the two-factor reset feature)
- PE2-X1 — Edge case: support cannot reset two-factor for a user of an unmapped firm.
- PE2-X2 — Edge case: support cannot reset a super user's two-factor.

---

## LA3 — The magic-link door has fewer checks than Login as

**What is wrong**
- `UsersController#no_password_login`, when a signed-in support user opens a client's magic link, checks only the mapping allowlist against `@user.entity_id`.
- `login_as?` also has: the actor's own two-factor (D7), the advisor home-firm rule (R5), and — after LA1 — the target-role rule. The link door has none of these.
- A signed-in `super` user without the `support` role is not treated as support there at all (`has_cached_role?(:support)` only), so the link signs them in as the client with **no** `support_user_id` and no `support.signed_in_as` event.

**Fix**
1. When a user is already signed in and opens a magic link for a **different** user, decide with `UserPolicy.new(current_user, @user).login_as?` — one rule for both doors. Refused → the existing "Login delegation not permitted" path and event.
2. Treat a signed-in super user the same as support here.
3. A signed-out visitor is unchanged (the owner's own email link, with their two-factor).

**Tests** (beside the existing E8 / E29 scenarios)
- LA3-X1 — Edge case: a signed-in support user without a verified two-factor method cannot use a client's magic link.
- LA3-X2 — Edge case: a signed-in super user opening a client's link is recorded as support access or refused, never signed in silently.

---

## SG1 — KYC and KPI shared links outlive the recipient's access

**What is wrong**
- `ApplicationRecord.find_by_signed_id_for_user` checks the signature, the purpose, the model allow-list, and that the email belongs to an **active** user. Nothing else.
- Lifetimes: KYC 30 days, KPI 15 days. The links are not single-use.
- The policies then trust the flag: `KpiReportPolicy#show?` / `#create?`, `InvestorKycPolicy#extract_docs_data?` / `#edit?` start with `return true if signed_id_access?`.
- So a link keeps working after the firm removes that person's investor access, re-assigns the KYC, or soft-deletes the record.

**Worked example (before)**
- 1 Dec: Ravi's assistant gets the "Fill in KYC" link. 3 Dec: Golden Angels removes the assistant's investor access. 20 Dec: the link still opens Ravi's KYC with his details and accepts edits.

**Fix**
1. In `find_by_signed_id_for_user` (or a model hook it calls), after loading the record, also require that the recipient is **still entitled**:
   - `InvestorKyc`: an approved `InvestorAccess` for that email on the KYC's investor, and the KYC not deleted.
   - `KpiReport`: the user is still a user of the report's portfolio company (the rule `portfolio_company_user?` uses), and the report not deleted.
   - Implement as a per-model method (for example `shared_link_allowed_for?(user)`), so the allow-list of models and the entitlement rule sit together.
2. A failed check is refused. KPI links show the same "This link has expired or is invalid" page; KYC links say "Your access to this KYC is switched off" (since 29 Dec 2026), because the same link works again once access is approved.
3. Do not shorten lifetimes or make the links single-use without asking the user (investors return to the form many times).

**Tests** (`features/security/shared_link_revocation.feature`)
- SG1-X1 — Edge case: a KYC link stops working once the recipient's investor access is removed.
- SG1-X2 — Edge case: a KPI link stops working once the recipient leaves the portfolio company.
- SG1-H1 — Happy path: both links still work for an entitled recipient, including the direct-upload step.

---

## SG2 — The approval answer link does not re-check the recipient

**What is wrong**
- `ApprovalResponsesController#record_email_response` uses `User.find_by(email: params[:email])`: a deactivated user still answers.
- The link is bound to the response and the email (good), but nothing checks that this email is still one of the responding investor's approved users.

**Fix**
1. Use `User.active`, and require that the user still has approved investor access to the response's investor (or is the response's own user) — the same entitlement the in-app `ApprovalResponsePolicy#approve?` gives. Reuse the policy rather than writing a second rule.
2. Refused → "Failed to register response: Invalid link."

**Tests** (beside the existing email-response scenarios)
- SG2-X1 — Edge case: a deactivated user's link is refused.
- SG2-X2 — Edge case: a user whose investor access was removed is refused.

---

## SG3 — Shared links signed with the raw app secret

**What is wrong**
- `ApplicationRecord.signed_id_for_user` builds `ActiveSupport::MessageVerifier.new(Rails.application.secret_key_base)` (default digest).
- `DocShareTokenService` and `WorkflowMagicLinkAction` build verifiers from `credentials["SECRET_KEY_BASE"]` directly.
- These are kept apart only by their `purpose:` strings. Rails' `Rails.application.message_verifier(:name)` derives a separate key per name, so a mistake in one purpose string cannot make a token valid somewhere else.

**Fix**
1. Mint new tokens with `Rails.application.message_verifier(<name>)`: `:shared_access`, `:doc_share`, `:workflow_magic_link`.
2. **Links already sent must keep working until they expire:** verify with the new verifier first, then fall back to the old one. Leave a dated comment saying the fallback can go after 30 days (the longest lifetime).
3. Do not touch `User#signed_id` (magic link), `ApprovalResponse#signed_id` or `InvestmentOpportunity#signed_id`: Rails' own signed ids already derive their key and bind the model and purpose.

**Tests**
- SG3-H1 — Happy path: a link minted before the change still opens (mint with the old verifier in the step).
- SG3-X1 — Edge case: a doc-share token is refused as a workflow link, and the reverse.

---

## PE3 — `enable_support` on the user is editable but does nothing

**What is wrong**
- Any user can send `enable_support` for themselves (`user_params` scalar fields). It writes a `support_access.enabled` security event.
- Nothing reads the user's flag for access: scopes use the **firm's** `enable_support` permission and the mapping's `enabled`.
- `User#update_support`, which would flip every mapping of the firm, is not called from anywhere. If someone wires it up, any employee could re-enable a mapping a super user disabled, and it uses `update_all`, which skips the forced switch-back in `SupportClientMapping#disable_support`.

**Fix**
1. Delete `User#update_support`.
2. Remove `enable_support` from `user_params` and from the user form. Keep the column and the firm-level switch.
3. If the user form's switch is how firms are told to grant support access today, **stop and ask the user** before removing it.

**Tests**
- PE3-X1 — Edge case: a user submitting `enable_support` on their profile changes nothing and no security event is written.

---

## What already holds — do not change

- Login as needs an authenticated support or super actor, an enabled mapping, the allowlist, and the actor's own two-factor; it records `support.signed_in_as`.
- Switch and revert: only the mapped user; a disabled or expired mapping forces a switch-back; revert never replays cached roles.
- Mappings are created and edited by super users only.
- The `super` role cannot be added through the app (`forbid_bad_role`). Company admins can grant only `company_admin`, `approver`, `employee`.
- `entity_id` is never accepted from the user form; a firm's `permissions` are support-only.
- Turning two-factor off is refused except by the user themselves outside an acting session.
- Password reset without the current password and the cross-region hand-off are refused in an acting session.
- Magic links: dedicated purpose, 10 minutes (WhatsApp: 2 minutes), same response for unknown emails, no caller-supplied redirect.
- Approval answer links: opening (GET) only shows a confirm card; the answer is saved by POST.
- Investment opportunity share links re-check `shareable` on every open.

## Ground rules

- **Cucumber only**; every When-step through the real screen. Each scenario carries `# ID — Edge case: …`; the code path names the same ID.
- **Access rules live in Pundit policies**, reusing existing patterns. No controller concerns or param guards.
- **Comment the steps inside method bodies.**
- **Ask before changing an existing model** (SG1's per-model method is additive; anything beyond that, ask).
- **Do not run Cucumber until all edits are done**; then one `pcuc -n 4` run in the background with a random `TEST_ENV_NUMBER`.
- **Do not commit.** The working tree also holds uncommitted Support Assistant changes from another task; leave them alone.
- These rules change what CapHive support can do day to day. **Before coding LA2 and PE1, list for the user every support action that will stop working**, and wait for a yes.

## Done when

- [ ] LA1–LA3, PE1–PE3, SG1–SG3 coded with inline comments naming the IDs.
- [ ] All scenarios above added and green; the existing support-mapping, two-factor, security-events, KYC and KPI features still green.
- [ ] `rubocop` and `brakeman` clean on touched files.
- [ ] `docs/user_guides/user_role_management_user_guide.md` ("Support staff can log in as a user…") updated if any user-visible rule changed.

## Report back with

- For PE1: whether the WhatsApp login link is still reachable for a user found by phone.
- For LA2: every admin controller where support could edit access, and what you did with each.
- Support actions that no longer work, as shown to the user.
- The test run's result and anything you could not verify.
