# Jarvis Console (Phase 1) — Low-Level Design

> **Audience:** The developer who reviews the implementation plan before coding starts.
> **Companion documents:** [Design](design.md) · [Spec](specs/ai/jarvis-voice/spec.md) · [Business rules](business-rules.md) · [Tasks](tasks.md)

> **Planning phase — no code changes.** Adds to [design.md](design.md); links rather than repeats.

---

## Contents

- [Review Summary](#review-summary)
- [File Map](#file-map)
- [Schema Detail](#schema-detail)
  - [Redis keys](#redis-keys)
- [Method Contracts](#method-contracts)
  - [Tool argument shapes](#tool-argument-shapes)
  - [Algorithms](#algorithms)
- [Controllers, Params and Responses](#controllers-params-and-responses)
- [Queries and Indexes](#queries-and-indexes)
- [Transactions, Locking and Concurrency](#transactions-locking-and-concurrency)
- [Background Jobs](#background-jobs)
- [External Integrations](#external-integrations)
- [Error Mapping and Logging](#error-mapping-and-logging)
- [Security Review](#security-review)
- [Configuration and Rollout](#configuration-and-rollout)
- [Test Plumbing](#test-plumbing)
- [Pattern Conformance](#pattern-conformance)
- [Security Detail](#security-detail)
- [Project Rules Checklist](#project-rules-checklist)
- [Sign-off](#sign-off)

---

## Review Summary

- **Cache grows from 50 to 500 rows per entry**, bounded by 256 KB and 12 entries per session — see [Redis keys](#redis-keys) (design D12, risk R8).
- **`documents (entity_id, created_at)` index on a very large table**, built online — see [Schema Detail](#schema-detail) (D17, R9).
- **Two new GP screens with new access rules** (activity: admins all, users own; house rules: admins only, "Login as" refused) — see [Security Detail](#security-detail) (D21, D22).
- **House-rule preferences are firm-written text placed in the model instruction** — flattened, capped, after fixed rules ([Algorithms](#algorithms), R7).
- **Reconnect rebuilds old house rules from audits** (`rules_at(version)`) — one audit query on reconnect only.
- **`JarvisResultCache::MAX_ROWS` is split** into `MAX_CACHED_ROWS` (500) and `JarvisAnswerTable::MAX_SHOWN_ROWS` (50); Phase 0 E8 must stay green.
- **No design open question to resolve**; R10 (Live text input) is settled by a manual task.

---

## File Map

| Boundary | File | New / Modified | Responsibility |
|---|---|---|---|
| ① Panel | `app/packs/ai/jarvis/views/jarvis/_panel.html.erb` | Modified | Slots (tiles, table, chart, evidence), text box, Speak answers toggle, "My activity" link |
| ① Panel | `app/javascript/controllers/jarvis_controller.js` | Modified | Slot swap, clear on new turn, text send, mute, timing marks, `input_mode` |
| ① Panel | `app/javascript/custom/gemini_live_client.js` | Modified | `sendText(text)` |
| ① Panel | `app/javascript/jarvis_test/fake_live_client.js` | Modified | Receives text; counts played audio chunks |
| ① Panel | `app/assets/stylesheets/custom/jarvis.scss` | Modified | Two-column answer row; stack under 768 px |
| ② Session | `app/packs/ai/jarvis/config/jarvis_instruction.md.erb` | Modified | Honesty, resolve, pivot/chart/tiles, spoken money, explain rules; house rules block |
| ② Session | `app/packs/ai/jarvis/services/jarvis_instruction.rb` | Modified | `house_rule:` local; flatten preferences |
| ② Session | `app/packs/ai/jarvis/controllers/jarvis_sessions_controller.rb` | Modified | Snapshot `house_rules_version`; reconnect uses `rules_at` |
| ③ Voice | `app/packs/ai/jarvis/services/jarvis_tool_declarations.rb` | Modified | `SHOW_TABLE` + pivot; `SHOW_CHART`, `SHOW_KPIS`, `EXPLAIN_LAST_ANSWER`; Jarvis read tool declarations |
| ④ Lookups | `app/packs/ai/jarvis/config/jarvis_tools.yml` | Modified | `jarvis_tools:` section (resolve_investor, resolve_fund, resolve_portfolio_company, what_changed) |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_tool_allowlist.rb` | Modified | Merge Jarvis tools with MCP tools; `names` includes both |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_tool_runner.rb` | Modified | Dispatch new tools; spoken money; `server_ms`, `for_model_bytes`; screen slots |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_name_resolver.rb` | New | Candidates, scoring, one/several/none |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_name_fold.rb` | New | Folding (Devanagari, titles, suffixes, numbers, spellings) |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_briefing.rb` | New | Window, four kinds, counts + 5 newest |
| ④ Lookups | `app/packs/ai/jarvis/services/jarvis_spoken_money.rb` | New | Spoken form in style/decimals |
| ⑤ Cache | `app/packs/ai/jarvis/services/jarvis_result_cache.rb` | Modified | 500 rows, 256 KB, 12-entry list |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_answer_table.rb` | Modified | `pivot:`; `MAX_SHOWN_ROWS` |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_pivot.rb` | New | Pivot cells, caps, Change, totals, notes |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_period_order.rb` | New | Time / natural order |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_answer_chart.rb` | New | Chart.js config, caps, refusals |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_kpi_tiles.rb` | New | Tiles from the cache |
| ⑥ Screen | `app/packs/ai/jarvis/services/jarvis_evidence.rb` | New | Previous turn's lookups card |
| ⑥ Screen | `app/packs/ai/jarvis/views/jarvis/_pivot_table.html.erb`, `_answer_chart.html.erb`, `_kpi_tiles.html.erb`, `_evidence.html.erb` | New | Partials (copies named in design Screen standards) |
| ⑦ Records | `app/packs/ai/jarvis/models/jarvis_turn.rb`, `jarvis_lookup.rb`, `jarvis_session.rb` | Modified | New columns, validations |
| ⑦ Records | `app/packs/ai/jarvis/controllers/jarvis_turns_controller.rb` | Modified | `create` params; new `index`, `show` |
| ⑦ Records | `app/packs/ai/jarvis/services/jarvis_spoken_number.rb` | New | Words/digits/units/hedges → figures |
| ⑦ Records | `app/packs/ai/jarvis/services/jarvis_figure_check.rb` | Modified | Uses `JarvisSpokenNumber`; returns check + notes |
| ⑧ Activity | `app/packs/ai/jarvis/policies/jarvis_turn_policy.rb` | New | index?/show? + Scope |
| ⑧ Activity | `app/packs/ai/jarvis/services/jarvis_turn_filter.rb` | New | Permitted filters, retention clamp |
| ⑧ Activity | `app/packs/ai/jarvis/views/jarvis_turns/index.html.erb`, `_filter`, `_grid_stats`, `_turn`, `show.html.erb` | New | Screens |
| ⑨ Rules | `app/packs/ai/jarvis/models/jarvis_house_rule.rb` | New | Model, Trackable, `for`, `version`, `rules_at` |
| ⑨ Rules | `app/packs/ai/jarvis/controllers/jarvis_house_rules_controller.rb` | New | edit/update |
| ⑨ Rules | `app/packs/ai/jarvis/policies/jarvis_house_rule_policy.rb` | New | admin + `AiSelfGpUser` |
| ⑨ Rules | `app/packs/ai/jarvis/views/jarvis_house_rules/edit.html.erb`, `_history.html.erb` | New | Form + history |
| All | `app/packs/core/base/views/layouts/modernize/_company_menus.html.erb` | Modified | "Jarvis activity", "Jarvis house rules" entries (policy-guarded) |
| All | `app/packs/core/entities/models/entity.rb` | Modified | `has_one :jarvis_house_rule, dependent: :destroy` |
| All | `config/routes.rb` | Modified | `resources :jarvis_turns, only: %i[index show]`; `resource :jarvis_house_rules, only: %i[edit update]` |
| All | `db/migrate/*_add_jarvis_console.rb`, `db/migrate/*_add_entity_created_at_index_to_documents.rb`, `db/schema.rb`, `db/schema_test.rb` | New / Modified | Tables, columns, indexes |
| All | `app/packs/core/base/services/dev_pii_scrubber.rb` | Modified | Blank `jarvis_turns.figure_notes` |
| Score | `app/packs/ai/jarvis/config/jarvis_console_questions.yml` | New | Console set + targets |
| Score | `app/packs/ai/jarvis/services/jarvis_spike_score.rb`, `lib/tasks/jarvis.rake` | Modified | `SET=` option; "offered an action" check |
| Seed | `app/packs/ai/jarvis/services/jarvis_demo_seed.rb` | Modified | 3 portfolio companies, quarterly Revenue/EBITDA, investors Arora Family Trust etc. |
| Docs | `docs/user_guides/jarvis_voice_user_guide.md`, `docs/modules/ai/jarvis/jarvis_voice_design.md` | Modified | Guide sections + FAQ; "Phase 1 — built" |

**Reviewer checks**
- [ ] Every class in design's class diagram has a file here, and nothing here is missing from it
- [ ] No new pack folder (all under `app/packs/ai/jarvis/`); new view subfolders are under the already registered `jarvis` views path

---

## Schema Detail

**`jarvis_house_rules`** (new)

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `entity_id` | Added | bigint | — | no | — | FK, unique | One per firm; `attr_readonly` |
| `amount_style` | Added | string | 15 | no | "by_currency" | — | `by_currency` / `indian` / `international` |
| `spoken_decimals` | Added | integer | 0–2 | no | 1 | — | Spoken money |
| `answer_in_english` | Added | boolean | — | no | false | — | Instruction line |
| `preferences` | Added | json | ≤ 10 × 200 chars | no | `[]` | — | Instruction lines |
| `updated_by_id` | Added | bigint | — | yes | — | FK users | Shown on the form |
| `created_at`, `updated_at` | Added | datetime | — | no | — | — | Standard |

**`jarvis_sessions`**

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `house_rules_version` | Added | integer | — | yes | — | — | Rules in force (E128, E164) |

**`jarvis_turns`**

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `input_mode` | Added | string | 5 | no | "voice" | — | voice / text |
| `first_tool_ms` | Added | integer | 0–120,000 | yes | — | — | Split timing |
| `tools_ms` | Added | integer | 0–120,000 | yes | — | — | Split timing |
| `after_tools_ms` | Added | integer | 0–120,000 | yes | — | — | Split timing |
| `figure_notes` | Added | json | ≤ 20 items | yes | — | — | Figure check detail |
| `(entity_id, created_at)` | Index | — | — | — | — | composite | Activity list |

**`jarvis_lookups`**

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `server_ms` | Added | integer | — | yes | — | — | Server time |
| `for_model_bytes` | Added | integer | — | yes | — | — | Payload size |

**`documents`**

| Column | Change | Type | Limit | Null | Default | Index / FK | Why it's needed |
|---|---|---|---|---|---|---|---|
| `(entity_id, created_at)` | Index | — | — | — | — | composite, `algorithm: :inplace, lock: :none` | Briefing documents count + 5 newest |

- Migration safety: new table empty; added columns nullable or with defaults on small tables (`jarvis_*` hold days of rows); the `documents` index is a separate migration (`disable_ddl_transaction!`) so a slow build doesn't hold the others; all reversible; both schema files updated (local drift rule: restore, hand-insert, `db:clean_schema`).

### Redis keys

| Key | Value | TTL | Why |
|---|---|---|---|
| `jarvis:result:<sid>:<ref>` | JSON `{tool, args, columns, rows (≤ 500), total, cut, fetched_at}` ≤ 256 KB | session time left | Source for ⑥ (changed: 50 → 500 rows) |
| `jarvis:results:<sid>` | List of refs, oldest first, ≤ 12 | session time left | Eviction order (new) |
| `jarvis:chart:<sid>:<turn_seq>` | "1" | session time left | `replace_chart` (E118) (new) |
| `jarvis:lookups:<user_id>`, `jarvis:reconnects:<sid>` | — | — | Phase 0, unchanged |

**Reviewer checks**
- [ ] Every new column and index has a "why"
- [ ] Every FK indexed; `jarvis_house_rules.entity_id` unique index enforces "one per firm"
- [ ] Column limits match validations (timings 0–120,000; preferences 10 × 200; decimals 0–2)
- [ ] The `documents` index migration is online and separate

---

## Method Contracts

| Class | Method | Arguments | Returns | Raises | Side effects | Idempotent? |
|---|---|---|---|---|---|---|
| `JarvisPeriodOrder` | `.sort(values)` | Array<String> | `[ordered, :time \| :natural]` | — | — | Yes |
| `JarvisPivot` | `.build(entry, rows:, across:, value:)` | cache entry, names | `Result(headers, body, totals, change?, notes, html_locals)` or `Refusal(message)` | — | — | Yes |
| `JarvisAnswerTable` | `.render(session:, call_ref:, columns:, title:, pivot: nil)` | — | Phase 0 hash + `notes:` | — | — | Yes |
| `JarvisAnswerChart` | `.render(session:, call_ref:, x:, y:, series:, kind:, title:, turn_seq:)` | — | `{html:, notes:, replace:}` or `{refusal:}` | — | sets chart key | Yes per turn |
| `JarvisKpiTiles` | `.render(session:, items:)` | ≤ n items | `{html:, notes:}` | — | — | Yes |
| `JarvisEvidence` | `.render(session:, turn_seq:)` | — | `{html:}` or `{refusal:}` | — | 1–2 queries | Yes |
| `JarvisNameResolver` | `.call(user:, kind:, name:)` | kind ∈ investor/fund/portfolio_company | `{status:, matches: [{id, name, score}], nearest: [...]}` | `ArgumentError` (blank / > 100) → runner error | ≤ 3 queries | Yes |
| `JarvisNameFold` | `.fold(text)` / `.tokens(text)` | String | String / Array | — | — | Yes |
| `JarvisBriefing` | `.call(user:, since: nil, previous_session_at:)` | — | `{since:, clamped:, kinds: [{kind, count, total?, names}]}` | `ArgumentError` (future / unreadable) | ≤ 14 queries | Yes |
| `JarvisSpokenMoney` | `.say(amount, currency, style:, decimals:)` | BigDecimal, ISO code | "4.2 crore rupees" | — | — | Yes |
| `JarvisResultCache` | `.write(session, ref, data)` | — | Boolean | — | Redis list trim | Yes per ref |
| `JarvisSpokenNumber` | `.scan(text)` | String | `[{phrase, value, unit, hedged}]` | — | — | Yes |
| `JarvisFigureCheck` | `.call(turn)` | JarvisTurn | `[check, notes]` | — | — | Yes |
| `JarvisTurnFilter` | `#apply(scope)`, `#clamped?`, `#to_params` | permitted params, entity | Relation | — | — | Yes |
| `JarvisHouseRule` | `.for(entity)` | Entity | record or unsaved defaults | — | 1 query | Yes |
| `JarvisHouseRule` | `#version` | — | Integer (audits count) or nil | — | 1 query (memoised) | Yes |
| `JarvisHouseRule` | `#rules_at(version)` | Integer | frozen copy with that version's values | — | 1 audits query | Yes |
| `JarvisInstruction` | `.render(user:, entity:, page_ref:, house_rule:)` | — | String | — | — | Yes |

- Constants: `JarvisResultCache::MAX_CACHED_ROWS = 500`, `MAX_ENTRY_BYTES = 262_144`, `MAX_ENTRIES = 12`; `JarvisAnswerTable::MAX_SHOWN_ROWS = 50`; `JarvisPivot::MAX_ACROSS = 12`; `JarvisAnswerChart::MAX_SERIES = 8`, `MAX_X = 24`, `KINDS = %w[line bar stacked_bar]`; `JarvisKpiTiles::MAX = 4`, `LABEL_MAX = 30`; `JarvisNameResolver::ONE = 0.90`, `GAP = 0.05`, `SEVERAL = 0.75`, `NEAREST = 0.60`, `MAX_CANDIDATES = 20_000`, `PREFILTER_LIMIT = 2_000`, `NAME_MAX = 100`; `JarvisBriefing::MIN_WINDOW = 24.hours`, `DEFAULT_MAX = 7.days`, `EXPLICIT_MAX = 31.days`, `NEWEST = 5`; `JarvisHouseRule::MAX_PREFERENCES = 10`, `PREFERENCE_MAX = 200`; typed question 500 chars (browser).

### Tool argument shapes

| Tool | Arguments (JSON schema, Gemini subset) | Answer `for_model` |
|---|---|---|
| `show_table` | `call_ref`, `columns[]`, `title?`, `pivot?: {rows: string[1..2], across: string, value: string}` | "table shown" + notes, or refusal |
| `show_chart` | `call_ref`, `x`, `y`, `series?`, `kind` (enum), `title?` | "chart shown" / "chart replaced" + notes, or refusal |
| `show_kpis` | `items[]: {label, call_ref, column?, pick (enum total/count/value), match?: {column, equals}}` | "tiles shown" + notes |
| `explain_last_answer` | none | "evidence shown" or "no lookups in the previous answer" |
| `resolve_investor` / `resolve_fund` / `resolve_portfolio_company` | `name` (1–100) | `{call_ref, data: {status, matches, nearest}}` |
| `what_changed` | `since?` (YYYY-MM-DD) | `{call_ref, data: {since, clamped, kinds}, summary}` |

### Algorithms

**Pivot (H101 arithmetic)**
- Group: `cells[[labels…], across] << value`.
- Order across by `JarvisPeriodOrder`; keep `last(12)` if `:time`, else `first(12)`; note dropped count.
- Rows: label tuples sorted case-insensitively; `first(50)`; note "and N more".
- Change: `b − a` with `BigDecimal`; % = `(b − a) / |a| × 100`, `round(1, half: :up)`; a = 0 or nil → "—".
- Example: Saffron 47.5 − 42.0 = 5.5; 5.5 / 42.0 × 100 = 13.095… → 13.1.

**Period parse** — for each value try `Date.iso8601`, `Date.strptime(v, I18n.t("date.formats.default"))`, `Date.strptime(v, "%b %Y")`, `"%B %Y"`; all succeed → `:time`. Natural sort key: split into digit/non-digit runs, digits as integers.

**Spoken money**

| Style | Currency | Rule | Example (decimals 1) |
|---|---|---|---|
| `by_currency` / `indian` | INR (or any, for `indian`) | ≥ 1 crore → crore; ≥ 1 lakh → lakh; ≥ 1,000 → thousand; else rupees | 4,20,00,000 → "4.2 crore rupees"; 8,50,000 → "8.5 lakh rupees"; 75,000 → "75 thousand rupees" |
| `by_currency` / `international` | non-INR (or any, for `international`) | ≥ 1 bn → billion; ≥ 1 mn → million; ≥ 1,000 → thousand | $1,100,000 → "1.1 million dollars"; ₹4.2 Cr → "42.0 million rupees" |

- Decimals 0 → integer rounding; trailing ".0" kept only when decimals ≥ 1 and the style asks (E123 "42.0"). Thousand values drop decimals ("75 thousand").
- Currency word from `Money::Currency` name map (INR rupees, USD dollars, EUR euros, GBP pounds; else ISO code).

**Spoken number** — tokenise; number words (zero … ninety, hundred, thousand, lakh/lac, crore, million, billion, "point", "and a half", "a" before a unit) build a value with Indian or western scales; digits with commas or decimals; unit after; hedge if one of the hedge phrases is within 3 tokens before; stated unit = the smallest scale word used × 10^(−decimals stated). Only values ≥ 10,000 or with a unit or grouped digits count (Phase 0 rule).

**Name fold** — NFKD + strip marks; Devanagari → Latin by a fixed table (consonants with inherent "a", matras, halant drops the vowel, nukta ignored, anusvara → "n"); lower; `&` → "and"; drop titles (mr, mrs, ms, dr, shri, smt, sri, m/s, kum); drop legal suffixes (pvt, private, ltd, limited, llp, inc, llc); Roman numerals I–XX and number words one–twenty → digits; spelling folds (aa→a, ee→i, oo→u, w→v, ph→f, th→t, dh→d, bh→b, kh→k, gh→g, sh→s, z→j, double letters → single, trailing y → i).

**Name score** — `max(JaroWinkler(folded_query, folded_name), token_score)` where `token_score` = mean over query tokens of the best JaroWinkler against name tokens (a 1-token query matching a whole name token exactly scores ≥ 0.95).

**Reviewer checks**
- [ ] Every raised error is handled by the runner (`outcome: error`, not counted) or listed in Error Mapping
- [ ] Anything a retry can repeat is idempotent (tool calls by `call_ref`, turns by `turn_seq`, chart replace by turn key)
- [ ] Folding is applied to candidates once per request (memoised), not per comparison

---

## Controllers, Params and Responses

| Action | Permitted params | Policy method | Success response | Failure response |
|---|---|---|---|---|
| `JarvisToolCallsController#create` | unchanged (`call_ref, name, turn_seq, args: {}`) | unchanged | 200 `{for_model, screen_html?, slot?, replace_chart?}` | unchanged |
| `JarvisTurnsController#create` | + `input_mode, first_tool_ms, tools_ms, after_tools_ms` | unchanged | 201 `{id, figure_check}` | 422 incl. "Input must be voice or text" |
| `JarvisTurnsController#index` | `from, to, user_id (admins only, checked against scope), figure_check, lookups, input_mode, q (≤ 100), page` | `index?` + `policy_scope(JarvisTurn)` | 200 HTML | redirect with access denied |
| `JarvisTurnsController#show` | `id` | `show?` on scoped find | 200 HTML | 404 |
| `JarvisHouseRulesController#edit` | — | `edit?` on `JarvisHouseRule.for(current_user.entity)` | 200 HTML | access denied |
| `JarvisHouseRulesController#update` | `jarvis_house_rule: {amount_style, spoken_decimals, answer_in_english, preferences_text}` | `update?` | redirect `edit` + flash "House rules saved. They apply from the next Jarvis session." | 422 re-render with errors |

- `preferences_text` (textarea) is split on newlines, blank lines dropped, into `preferences`.
- Breadcrumbs: `{ Settings: nil, 'Jarvis activity': nil }`, show adds `"Turn #{turn_seq}"`; house rules `{ Settings: nil, 'Jarvis house rules': nil }`.
- HTML pages; no Turbo streams (no row actions).

**Reviewer checks**
- [ ] No action without `authorize` / `policy_scope`
- [ ] Permitted params can't set `entity_id`, `user_id`, `figure_notes`, `server_ms`, `house_rules_version`, `updated_by_id`
- [ ] `user_id` filter is honoured only when it names a user in the scope's firm and the viewer is an admin
- [ ] Turbo-stream rule: N/A — no row actions

---

## Queries and Indexes

| Where | Query shape | Index used | Rows expected | Preload / batching |
|---|---|---|---|---|
| Activity scope | `JarvisTurn.where(entity_id:)` (+ `user_id:`) + `created_at` range | `(entity_id, created_at)` | days × turns | — |
| Activity cards | `scope.group(:figure_check).count`; turns with refused/error lookups via `JarvisLookup.where(outcome: %w[refused error]).select(:jarvis_session_id, :turn_seq)` join | lookups `(jarvis_session_id, turn_seq)` | — | 2 queries |
| Median first word | `scope.where.not(first_word_ms: nil).order(:first_word_ms).offset(n/2).limit(1).pick(:first_word_ms)` + count | `(entity_id, created_at)` | 1 | 2 queries |
| Page lookup counts | `JarvisLookup.where(jarvis_session_id: ids).group(:jarvis_session_id, :turn_seq).count` | `(jarvis_session_id, turn_seq)` | ≤ 25 groups | 1 query |
| Text search | `heard_text LIKE ? OR spoken_text LIKE ?` with `sanitize_sql_like` | range first | bounded by range | — |
| Resolver candidates | `policy_scope(Investor).pluck(:id, :investor_name)` (limit 20,001 to detect overflow) | entity FK | ≤ 20,000 | — |
| Resolver prefilter | `… .where("investor_name LIKE ? OR …", stems).limit(2000)` | scan within entity | ≤ 2,000 | only above 20,000 |
| Briefing calls | `policy_scope(CapitalCall).where(created_at: since..)` count + `order(created_at: :desc).limit(5).pluck(:name)` | entity FK | small | 2 queries |
| Briefing payments | `policy_scope(CapitalRemittancePayment).where(payment_date: since.to_date..)` count, `sum(:amount_cents)`, 5 newest with investor name via `joins` | `payment_date` | small | 3 queries |
| Briefing KYCs | `policy_scope(InvestorKyc).where(updated_at: since..)` count + 5 newest names | entity FK | modest | 2 queries |
| Briefing documents | `policy_scope(Document).where(created_at: since..)` count + 5 newest `pluck(:name)` | **new** `(entity_id, created_at)` | bounded | 2 queries |
| Evidence | `JarvisLookup.where(jarvis_session_id:, turn_seq: n - 1)` | `(jarvis_session_id, turn_seq)` | ≤ 10 | 1 query |
| Previous session | `JarvisSession.where(user_id:).where.not(id: current).order(created_at: :desc).pick(:created_at)` | `(user_id, created_at)` | 1 | 1 query |

**Reviewer checks**
- [ ] Every query is scoped by `entity_id`/`user_id` or runs through `policy_scope` as the session's user
- [ ] No N+1; no unbounded loads (`pluck` capped; `limit(5)`)
- [ ] No `present?`/`blank?` on a relation (`IRM/RelationBlankPresent`); `exists?` for "firm holds sessions"
- [ ] The phase's features run clean under Prosopite

---

## Transactions, Locking and Concurrency

| Operation | Transaction scope | Lock | Race it prevents | Idempotency key |
|---|---|---|---|---|
| House rules save | single row | none (last write wins, audited) | — | — |
| House rules first save | `create_or_find_by!(entity_id:)` then update | unique index | Two admins creating twice | `entity_id` unique |
| Cache write + evict | Redis `MULTI` | — | Two lookups evicting the same ref | ref |
| Chart replace flag | `SET NX` returns whether a chart existed | — | Two charts in one turn both "first" | `(sid, turn_seq)` |
| Tool call / turn report | Phase 0 | Phase 0 | — | `call_ref` / `turn_seq` |

**Reviewer checks**
- [ ] No external HTTP inside a transaction
- [ ] Lock order unchanged (user before session)

---

## Background Jobs

N/A — no new job. `JarvisRetentionJob` (Phase 0) deletes turns and lookups by age; new columns go with their rows. House rules are not deleted by retention (configuration, not activity).

**Reviewer checks**
- [ ] Retention still deletes turns carrying `figure_notes` (same rows)

---

## External Integrations

| Call | Method + path | Auth | Timeouts | Rate limit handling | Error → exception |
|---|---|---|---|---|---|
| Gemini Live text turn | Live socket message `realtimeInput: { text }` (fallback `clientContent: { turns: [{role: "user", parts: [{text}]}], turnComplete: true }`) | session token | browser | — | socket error → Phase 0 reconnect path |

- R10 resolved 2026-12-18: typed questions use `realtimeInput.text` (see design.md › Changed during the build).
- No server-side integration changes; no new gem (Jaro–Winkler from Ruby's bundled `did_you_mean`).

**Reviewer checks**
- [ ] Only `gemini_live_client.js` knows the message shape

---

## Error Mapping and Logging

| Exception | Raised in | Handled by | User sees | Logged / alerted |
|---|---|---|---|---|
| `ArgumentError` (blank/long name, bad `since`) | resolver / briefing | runner → `outcome: error`, not counted | Jarvis says the message | info log with session, call_ref |
| `StandardError` in resolver/briefing | same | runner → "lookup failed" | "That lookup failed — try again" | error log; no email (expected path, as MCP tools) |
| `StandardError` in pivot/chart/tiles/evidence | builders | runner → `for_model` "no table shown" / "no chart shown" | nothing drawn | `ExceptionNotifier` (a builder bug) |
| `Redis::BaseError` | cache list ops | Phase 0 rule | possibly no table | warn log |
| `ActiveRecord::RecordInvalid` | house rules | controller re-render | field errors | — |

**Reviewer checks**
- [ ] No bare `rescue => e` without logging
- [ ] Log lines carry entity_id, session id, call_ref; never transcript text

---

## Security Review

| Concern | Decision |
|---|---|
| Authorization | `JarvisTurnPolicy`, `JarvisHouseRulePolicy`; every action authorizes |
| Tenant isolation | Scopes by `entity_id` (+ `user_id`); house rule from `current_user.entity`; read tools via `policy_scope` as `session.user` |
| Secrets | None new |
| Input / output sanitisation | `textContent` for captions/typed text; ERB-escaped partials; chart JSON in an escaped attribute; preferences flattened |
| Mass assignment | Explicit permits (above) |

**Reviewer checks**
- [ ] A user from another firm cannot reach any turn, lookup, house rule or cache entry through any route
- [ ] A non-admin cannot see a colleague's turn through index filters or show URLs

---

## Configuration and Rollout

| Item | Value / location |
|---|---|
| Credentials / env vars | None new |
| Feature flag | `enable_jarvis` (Phase 0), unchanged |
| Defaults | House rules defaults in `JarvisHouseRule::DEFAULTS`; caps as constants (above) |
| Deploy order | migrations (columns, then the online documents index) → code |
| Rollback | Code rollback leaves extra nullable columns and an extra index (harmless); `jarvis_house_rules` can stay |

**Reviewer checks**
- [ ] Safe to deploy with Jarvis off everywhere, and safe to roll back

---

## Test Plumbing

| Feature file | Stubs / fixtures | Factories | New step definitions |
|---|---|---|---|
| `jarvis_comparison_table.feature` | Redis; KPI and remittance fixtures | `:kpi`, `:kpi_report` (existing) | `When Jarvis shows a comparison of "<ref>" by "<rows>" across "<across>" of "<value>"`; `Then the comparison reads:` (table) |
| `jarvis_chart.feature` | as above | — | `When Jarvis draws a <kind> chart of …`; `Then the chart has datasets:` (parses the JSON attribute) |
| `jarvis_tiles.feature` | as above | — | `When Jarvis shows tiles:` (table) |
| `jarvis_house_rules.feature` | — | `:jarvis_house_rule` | `Given Demo Capital's house rules are:`; form steps |
| `jarvis_spoken_money.feature` | — | — | `Then the lookup result for the model has "<path>" = "<text>"` |
| `jarvis_instruction.feature` | token stub | — | `Then the instruction given to Gemini contains "<text>"` (exists in any-page steps; reuse) |
| `jarvis_name_resolution.feature` | investors, funds | — | `When Jarvis resolves the <kind> "<name>"`; `Then the match is …` |
| `jarvis_briefing.feature` | time travel; briefing records | existing call/payment/KYC/document factories | `When Jarvis asks what changed[ since "<date>"]` |
| `jarvis_figure_check.feature`, `jarvis_turn_timings.feature` | — | `:jarvis_turn`, `:jarvis_lookup` | `When the browser reports turn … with timings …` |
| `jarvis_activity.feature` | turns fixtures | `:jarvis_turn` | navigation + filter steps |
| `jarvis_console_panel.feature` (@javascript) | fake Live client (+ `sendText`, played-chunk counter) | — | `When Meera types "<text>" into Jarvis`; `When Meera switches Speak answers off` |
| `jarvis_console_score.feature` | YAML fixture sessions | `:jarvis_turn` | reuse Phase 0 score steps with `SET` |
| `features/security/jarvis_console_isolation.feature` | — | — | reuse tenant-isolation steps |

---

## Pattern Conformance

| Class | Pattern | Pack | Public interface | Modelled on |
|---|---|---|---|---|
| `JarvisTurnsController#index/#show` | Controller | ai/jarvis | index, show | `SecurityEventsController` |
| `JarvisHouseRulesController` | Controller | ai/jarvis | edit, update | singular settings forms (`FormCard`) |
| `JarvisTurnPolicy`, `JarvisHouseRulePolicy` | Policy | ai/jarvis | index?/show?, edit?/update? + Scope | `SecurityEventPolicy`, `JarvisSessionPolicy` |
| `JarvisTurnFilter` | Service | ai/jarvis | apply, clamped?, to_params | `SecurityEventFilter` |
| `JarvisHouseRule` | Model | ai/jarvis | for, version, rules_at | `EntitySetting` (Trackable) |
| `JarvisPivot`, `JarvisPeriodOrder`, `JarvisAnswerChart`, `JarvisKpiTiles`, `JarvisEvidence` | Services (module_function) | ai/jarvis | build / render / sort | `JarvisAnswerTable`, `ReportBuilderChartSuggestion` |
| `JarvisNameResolver`, `JarvisNameFold` | Services | ai/jarvis | call / fold | `DealStakeholderMatcher`, `BankNameMatch` |
| `JarvisBriefing`, `JarvisSpokenMoney`, `JarvisSpokenNumber` | Services | ai/jarvis | call / say / scan | `JarvisFigureCheck` |

## Security Detail

| Action / job / call | Policy method | Loaded through | Permitted params | Tenant checks | Security scenario |
|---|---|---|---|---|---|
| GET `/jarvis_turns` | `index?` | `policy_scope(JarvisTurn)` | filter keys | scope (entity, + user for non-admins) | X126, X127, X129 |
| GET `/jarvis_turns/:id` | `show?` | `policy_scope(JarvisTurn).find` | id | scope | X125, X128, X130 |
| GET/PATCH `/jarvis_house_rules` | `edit?` / `update?` | `JarvisHouseRule.for(current_user.entity)` | 4 fields | own entity only | X112, X113, X114 |
| POST `tool_calls` `resolve_*` | Phase 0 `create?` | session scope | args | `policy_scope(...)` as `session.user` | X116, X117 |
| POST `tool_calls` `what_changed` | same | same | args | same | X119, X121 |
| POST `tool_calls` `show_*` / `explain_last_answer` | same | same | args | cache key carries session id | X102, X107, X108 |
| POST `turns` | Phase 0 `create?` | same | + 4 fields | — | X124 |

| Item | Helper / rule used | File | Covered by |
|---|---|---|---|
| 13 Stored paths | N/A — column names matched with `Array#&` / `include?` against cached keys | `jarvis_pivot.rb`, `jarvis_answer_chart.rb`, `jarvis_kpi_tiles.rb` | X101, X105 |
| 15 Hosts and URLs | Route helpers only (`jarvis_turn_path`) | `jarvis_evidence.rb` | H117 |
| 16 Endpoint | Menu entries call `policy(JarvisTurn).index?` / `policy(JarvisHouseRule).edit?` | `_company_menus.html.erb` | X112, X126 |
| 17 Impersonation | `AiSelfGpUser.allowed?` in both policies | policies | X114, X127 |
| 20 Security events | N/A — reason in design Security #20 | — | — |
| 21 PII | `DevPiiScrubber` blanks `jarvis_turns.figure_notes` | `dev_pii_scrubber.rb` | Phase 0 E12 |
| 23 Front end | `textContent`; ERB escaping; `data-chart-renderer-spec-value` via `to_json` in ERB | `jarvis_controller.js`, partials | X108, X130, X131 |

## Project Rules Checklist

| Rule | Applies? | How it is met |
|---|---|---|
| No `blank?`/`present?` on relations | Applies | `exists?`, `count`, `pick` |
| Dedup in SQL, batch bulk operations | Applies | No bulk ops; resolver `pluck` of two columns, capped |
| Large tables: select only needed columns; no speculative `includes` | Applies | Briefing `count` + `limit(5).pluck`; documents index; no `account_entries` |
| Doc-generation contexts | N/A | No templates |
| Screen dates via `l(...)`; emails `Mon dd, yyyy` | Applies (screen) | Activity dates, pivot headers, briefing "since" via `l`; no emails |
| JS dates via `locale_date_format.js` | Applies | Panel shows no client-formatted dates (server renders) |
| Date inputs via `f.date_field` / `date_field_tag` | Applies | Activity From/To |
| MCP surfaces from the ontology | Applies | No MCP tool added; Jarvis tools declared in the Jarvis pack (D15) |
| Every query entity-scoped; Pundit everywhere | Applies | Security Detail |
| Cucumber only; `TEST_ENV_NUMBER=$RANDOM`; Redis up | Applies | tasks.md |
| Rubocop incl. `IRM/RelationBlankPresent` | Applies | tasks.md |
| Prosopite clean | Applies | per phase |
| Toggles are `.ios-toggle`; forms in NewCard + FormCard; reuse app styles | Applies | design Screen standards |

## Sign-off

| Reviewer | Date | Decision | Notes |
|---|---|---|---|
| | | | |
