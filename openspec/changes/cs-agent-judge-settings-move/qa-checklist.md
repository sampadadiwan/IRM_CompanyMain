# Move CS Agent Judge Settings to Agent Level — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match the design's worked examples (H/E/X) and UI journeys
> (J), so a failure maps straight to the automated test that should have caught it.

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey
step · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | Staging URL |
| Accounts | Entity admin (company_admin role) on Entity A; entity admin on Entity B (different entity) |
| Second entity | Entity B — for tenant isolation checks |
| Seed data | Entity A has a Customer Support Agent with judge previously configured at entity level; ensure migration has run |
| Background work | ResponseJudgeJob runs in Sidekiq :low queue — trigger by sending a chat message to the CS Agent |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H1 | Admin can configure judge on CS Agent page | CS Agent exists for entity | 1. Go to Support Agents 2. Click CS Agent → Edit 3. Scroll to "Response Quality Judge" section 4. Check "Enable LLM-as-Judge" 5. Select a model from "Judge Model" dropdown 6. Click Save | Flash: "Support agent was successfully updated"; re-opening edit page shows the toggle checked and model selected | | |
| ☐ | H2 | Entity page no longer shows judge section | Migration has run | 1. Go to Entity edit page 2. Scroll through all sections | No "CS Agent — Response Quality Judge" section visible. Go to Entity show page — no "CS Agent Judge" row. | | |
| ☐ | H3 | Judge runs using agent-level config | CS Agent has judge enabled with a model selected | 1. Open CS Agent chat 2. Ask a question 3. Wait 30 seconds for background job | Response appears. After ~30s, check Feedback Reviews dashboard — the response should have judge scores (Completeness, Grounding, Actionability). | | |
| ☐ | H4 | Existing settings preserved after migration | Entity had judge enabled at entity level before upgrade | 1. Open CS Agent edit page 2. Check the judge section | "Enable LLM-as-Judge" is checked; "Judge Model" shows the previously configured model (or "Default" if none was set) | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E1 | Per-agent independence | Entity has two CS Agents | 1. Open CS Agent A → Edit → enable judge 2. Open CS Agent B → Edit → disable judge 3. Save both 4. Send a message to Agent A 5. Send a message to Agent B | Agent A's response gets judge scores; Agent B's response has no judge scores | | |
| ☐ | E2 | Entity edit and show pages clean | After migration | 1. Open Entity edit page — scroll through completely 2. Open Entity show page — scroll through completely | Neither page contains any mention of "CS Agent Judge", "LLM-as-Judge", or "Judge Model" in the entity settings area | | |
| ☐ | E3 | Default model fallback | CS Agent has judge enabled but no model selected (blank / "Default") | 1. Open CS Agent → Edit 2. Enable judge, leave model as "Default" 3. Save 4. Send a chat message | Response is judged using the default model (shown in the dropdown placeholder text) | | |
| ☐ | E5 | Multiple CS Agents get migration values | Entity has two CS Agents, entity-level judge was enabled with "gpt-4o" | 1. Check both CS Agents' edit pages | Both show judge enabled and model "gpt-4o" (inherited from entity-level migration) | | |
| ☐ | E7 | Other entity user blocked | Logged in as admin of Entity B | 1. Try to navigate directly to Entity A's CS Agent edit URL (`/support_agents/<id>/edit`) | Access denied — should not see the page or the judge config | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result (message, who is alerted) | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X1 | No judging when disabled | CS Agent has judge disabled | 1. Send a chat message to the CS Agent 2. Wait 30 seconds 3. Check Feedback Reviews | Response appears but has NO judge scores — only user feedback (if any) is shown | | |

---

## UI Journeys

| ☐ | ID | Screen | Do | Expect to see | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | J1.1 | CS Agent edit page | Open the edit page | All existing fields (name, description, category, enabled, chat, model) PLUS a new "Response Quality Judge" section with toggle and dropdown below the AI Model field, separated by a horizontal rule | | |
| ☐ | J1.2 | CS Agent edit page — judge section | Check "Enable LLM-as-Judge" | Checkbox becomes checked; Judge Model dropdown is visible and functional | | |
| ☐ | J1.3 | CS Agent edit page — model dropdown | Click the Judge Model dropdown | Shows a list of available LLM models grouped by provider, plus a "Default (model-name)" blank option | | |
| ☐ | J1.4 | CS Agent edit page — save | Click Save with judge configured | Flash: "Support agent was successfully updated"; page redirects to show or index | | |
| ☐ | J1.5 | CS Agent edit page — re-open | Re-open the edit page after saving | Previously saved judge settings are pre-filled (toggle checked, model selected) | | |
| ☐ | J2.1 | Non-CS Agent edit page | Open edit page for a KYC Doc Extractor agent | No "Response Quality Judge" section visible — form looks exactly as before | | |

---

## Role Sweep

| ID | Screen / action | Company Admin (own entity) | Support | Company Admin (other entity) |
|---|---|---|---|---|
| R1 | View CS Agent edit page with judge section | ✓ Sees judge config | ✓ Sees judge config | ✗ Access denied |
| R2 | Save judge config changes | ✓ Can save | ✓ Can save | ✗ Access denied |
| R3 | Entity edit page — no judge section | ✓ No judge section visible | ✓ No judge section visible | ✗ Cannot access this entity |

---

## Cross-cutting Checks

| ☐ | ID | Check | Expected | Pass / Fail | Notes |
|---|---|---|---|---|---|
| ☐ | C1 | Emails / alerts sent by this feature arrive | N/A — this change sends no emails or alerts | | |
| ☐ | C2 | Dates on changed screens | N/A — no date fields added or changed | | |
| ☐ | C3 | Narrow / mobile width | CS Agent edit page with judge section renders without horizontal scroll on mobile width | | |
| ☐ | C4 | Tenant isolation | A user in Entity B cannot see or edit Entity A's CS Agent judge config, even with a direct URL | | |
| ☐ | C5 | Regression on modified screens | CS Agent edit page still saves name, description, category, enabled, chat, model correctly. Entity edit page still saves all other settings correctly (MCP, enable_support, etc.) | | |
| ☐ | C6 | Empty states | N/A — no new lists or panels | | |
| ☐ | C7 | Looks like the rest of CapHive | Judge section matches the visual style of other config sections on the same page (CashFlow config, KYC config) — same spacing, fonts, form field styles | | |
| ☐ | C8 | No full page reloads for small actions | Saving the form follows the existing form submit pattern — no unexpected full page reloads | | |
| ☐ | C9 | Explains itself | Judge section has a descriptive subtitle ("Automatically score every response using an LLM judge...") and help text under each field | | |
| ☐ | C10 | Speed on a large entity | CS Agent edit page loads in under ~2s, even with many available LLM models in the dropdown | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
