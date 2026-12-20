# Jarvis code review: 20 Dec 2026

The review covers branch `jarvis-late`, including the uncommitted changes. It reads the whole answer path:

- the browser relay (`jarvis_controller.js`);
- `JarvisToolRunner` and page scope;
- the result cache, tiles, table, pivot and auto-table;
- the MCP bridge, `ApplicationMcpTool::AsUser`, `McpArgumentCheck` and `McpModelFilters`;
- the data managers (`perform_aggregation`, `CutList`, `bounded_limit`).

**How each finding was checked:**

- **Confirmed (dev):** a read-only `rails runner` script against the dev DB showed it, with user 445 and funds 366/367 ("Demo Capital 2 Fund I/II").
- **Confirmed (unit):** calling the helper directly in `rails runner` showed it.
- **Code:** found by reading the code only.

The findings are ranked by likelihood × damage. Each one gives: the question, what Jarvis does, what is true, why, and the smallest fix.

---

## 1. On a fund page, a question about another fund is answered with this page's fund. Confirmed (dev)

**Where:** `jarvis_page_scope.rb:120-137` (`names_other_record?`), `:197-206` (`merge`); `fund_assistant_data_manager.rb:395, 448, 502, 565, 611, 655, 758, 842` (`ransack_query[:fund_id_in] = Array(fund_ids)`).

**Question:** On Fund I's page, with "This page" on, the user asks: "Who is late in Fund II?"

**What Jarvis does:** The model sends `query: {"fund_id_in": [367]}, scope: "late"`. The page scope forces `fund_ids: [366]`. The data manager then **overwrites** `fund_id_in` with `[366]`, so the lookup returns Fund I's 4 late rows.

- The header reads "Capital remittances · Fund I · fund id in [367] · late · This page: Fund I".
- The model says the names as Fund II's late investors.

With `fund_id_eq: 367` instead, both conditions apply and the lookup returns 0 rows. Jarvis says "nobody in Fund II", even though Fund II has 4 remittances. Run on dev: `a1 rows=4 funds=[366]`, `a2 rows=0`.

**What is true:** The lookup should have been refused with "that asks about a record other than Fund I".

**Why:**

- When the forced filter is a parameter (`named_param` → `fund_ids`), `names_other_record?` only looks at the forced `args` keys. Its query loop walks `forced[:query]`, which is empty, so it never looks at `query.fund_id_*`. `merge` strips query keys only when `forced[:query]` is non-empty.
- Outside page scope the same overwrite happens when the model passes both `fund_ids` and `query.fund_id_in`.
- `ListFundUnitsTool` was fixed for exactly this today. The fund-level tools were not.

**Fix:**

- In `names_other_record?`, for every forced arg `<base>_ids` / `<base>_id`, also check the query keys `<base>_id_eq` / `<base>_id_in`.
- In the data managers, refuse when `fund_ids` and `query.fund_id_eq/_in` disagree, instead of assigning over the query. Use the `ListFundUnitsTool` pattern.

## 2. Table "Total" rows and tile totals add different currencies together. Confirmed (unit)

**Where:** `jarvis_answer_table.rb:164-171` (`money_total`). It is used by the table Total row (`:59`), `JarvisKpiTiles` `pick: total` (`jarvis_kpi_tiles.rb:103`) and `figures_of`.

**Question:** "Show me commitments across my funds", for a firm with INR and USD funds (on dev: 104 INR, 24 USD, 3 THB funds overall).

**What Jarvis does:** The table's Total row reads `₹…`, the sum of rupee and dollar amounts. A "Total committed" tile shows the same figure.

- `JarvisAnswerTable.money_total(["₹1,000.00","$500.00"])` returns `"₹1,500.00"`.
- `spoken_totals` refuses mixed prefixes, so speech gives no total while the screen shows a wrong one. Screen and speech disagree.

**What is true:** There is a ₹ total and a $ total, never one figure.

**Why:** `money_total` checks that every value is money but labels the sum with `matches.first[:prefix]`.

**Fix:** Return nil when `matches.map { _1[:prefix] }.uniq.size > 1`, as `spoken_totals` and `JarvisPivot#money?` already do.

## 3. Group-by aggregates can't be drawn, charted, put in a tile or spoken, and their keys are raw ids. Confirmed (dev)

**Where:** `jarvis_tool_runner.rb:341-348` (`rows_of`) keeps only scalar keys of a Hash result. `perform_aggregation` (`fund_assistant_data_manager.rb:923-949`) returns `{groups: [...]}` / `{totals_by_currency: [...]}`.

**Question:** "Outstanding by call for Fund I". The instruction (line 29) tells the model to use `aggregate group_by` for chart totals.

**What Jarvis does:**

- The cached rows are `[{"currency"=>"INR"}]`; the groups are dropped. On dev the result was `{"groups":[{"group":1297,...},{"group":1300,"total":24269191.73,...}],"currency":"INR"}`, which reached the cache as `[{"currency" => "INR"}]`.
- `show_table` and `show_chart` answer "group not available". A tile can't read a group.
- `with_spoken_fields` only processes top-level keys, so there are no `_spoken` words. The instruction says to read amounts only from `_spoken` or summary totals, so the model either says "it's on screen" when the screen is empty, or reads `total_display` raw.
- Group keys are ids (`1297`, `1300`), so the model has to guess which call is "1300".
- `figures_of` never records the group totals, so a correct spoken figure is flagged "mismatch" by `JarvisFigureCheck`.

The same applies to `totals_by_currency`: a multi-currency sum is never spoken or drawn.

**What is true:** There is one row per call, with names and amounts.

**Fix:**

- In `rows_of`, when the data is a Hash holding a `groups` / `totals_by_currency` Array of Hashes, use that array as the rows, carrying the top-level `currency` into each row.
- In `perform_aggregation`, name the group key for `*_id` group fields: look the names up through the user's scope, as `holding_group_names` already does for holdings.

## 4. The model's free-text title can describe different records from the rows under it. Code

**Where:** `jarvis_tool_runner.rb:470-487`, `_answer_table.html.erb:5-7` ("Jarvis: <title>").

**Question:** "Who is late on Call 5?" The model skips the `capital_call_id_eq` filter or passes the wrong `call_ref`.

**What Jarvis does:** It shows "Jarvis: Late investors on Call 5" over a whole-fund table. The server header says otherwise, in small muted text above the title.

**Why:** The server never checks the title or the chosen `call_ref` against the question. This is the "table and its title cover different records" complaint.

**Fix:** Drop the model title, or show it only when it does not name a record. At minimum, render the server header as the title and the model's text as a muted subtitle.

## 5. `pick: count` on an aggregate lookup always shows "1". Code

**Where:** `jarvis_kpi_tiles.rb:87-93`.

**Question:** "How many investors have committed?" The model follows the instruction ("for how many, call with aggregate count"), then calls `show_kpis` with `pick: "count"` on that `call_ref`.

**What Jarvis does:** The tile reads **1**, because the cache holds one row, `{count: 42}`. Meanwhile the speech says 42.

**Fix:** When `entry["args"]["aggregate"]` is present, refuse `count` / `count_distinct` with "use pick value, column count/total". Alternatively, map `count` to the row's `count` value.

## 6. The page scope can't catch a different record named in `query`, and the header leaves out several narrowing arguments. Code

**Where:** `jarvis_filter_label.rb:16-37`.

The header (the "lookup's own words") ignores these:

- `folio_ids`
- `portfolio_company_id` (holdings, cashflows, KPIs)
- top-level `capital_call_id`, `commitment_id`
- `record_type/record_id`, `owner_type/owner_id`
- `limit`

**Question:** "Holdings of Saffron Foods"

**What Jarvis does:** The header reads just "Portfolio holdings · 20 Dec 2026 10:02". It looks like the whole portfolio, and the owner can't tell from the screen what was filtered.

**What is true:** The rows cover one company.

**Fix:**

- Add `portfolio_company_id`, `capital_call_id`, `commitment_id` and `folio_ids` to `ID_ARGS` / `ID_FIELDS`, with the matching `McpRecordLookup` types.
- Print `_in` lists of ids as names, as `_eq` already does.
- Print `limit` as "first N".

## 7. Errors become "lookup failed" and are never reported. Code

**Where:** `mcp_tool_bridge.rb:110-115`, `jarvis_tool_runner.rb:318-324`.

**What happens:**

- Any exception inside a tool is logged and turned into `{error: "lookup failed"}` (a SQL error, `only_full_group_by`, nil, a missing method).
- There is **no `ErrorReport.notify`**, so a lookup that always fails in production is invisible. The holdings `only_full_group_by` failure fixed today "failed outside the tests" for exactly this reason.
- A tool result that isn't JSON is also turned into "lookup failed".
- `AsUser`'s own comment notes that the model then retries **without the filter**, and that wider result is presented as the answer.

**Fix:**

- Add `ErrorReport.notify(e, source: "McpToolBridge##{name}")` in the rescue.
- Tell the model "the lookup broke; do not retry with fewer filters; say it could not be looked up".

## 8. `limit` has no upper bound. Code

**Where:** `fund_assistant_data_manager.rb:182-184`, `portfolio_assistant_data_manager.rb:137-139`, `mcp_list_tool_support.rb` (`results.limit(limit.presence || …)`).

**What happens:**

- The schema advertises `maximum: 500`, but nothing enforces it: neither `McpToolBridge` nor `validate_call` checks it. `limit: 100000` loads and serialises every row, which breaks the large-table rules in CLAUDE.md.
- The whole payload goes back to Gemini in `for_model` (up to 50 rows with spoken words, beyond that only word replacements).
- The cache trims the rows silently by bytes (finding 11).

**Fix:** `relation.limit([[limit.to_i, 1].max, DEFAULT_QUERY_LIMIT].min)` in the three places.

## 9. "The three largest" is picked by the model, from rows that may be cut and aren't sorted. Code

**Where:** `jarvis_instruction.md.erb:22`.

**Question:** "Who owes the most?" The model lists remittances with `limit: 20` and no `sort`.

**What Jarvis does:** It names the "three largest" of 20 rows in id order. The real largest may not be among them.

**Why:** The instruction makes the model rank the rows, which is the model doing a calculation. `CUT_NOTE` forbids counting and adding up rows, but not ranking them.

**Fix:**

- Add to `CUT_NOTE`: "never call any of these the largest or smallest unless the lookup was sorted by that column".
- Better: the server adds `summary.top` (the three largest by the first money column) only when the list is not cut, or the sort is on that column.

## 10. A replayed `call_ref` whose cache entry was evicted reads as an empty answer. Code

**Where:** `jarvis_tool_runner.rb:414-424`.

**What happens:**

- After 12 lookups the oldest entry is evicted (`JarvisResultCache::MAX_ENTRIES`). The 15-minute TTL also expires entries.
- A browser retry of an "ok" lookup then returns `{"data": [], "repeated": true}`. The model hears that nothing matched and says "no investors are late".

**Fix:** When `entry` is nil and the lookup was "ok", answer "that result is no longer held; look it up again". Do not return `data: []`.

## 11. A pivot drops its Total-row guard when the cache was cut for size. Code

**Where:** `jarvis_pivot.rb:191-193`. It checks `@entry["truncated"]`, but not `@entry["cut"]`.

**What happens:** A list under 500 rows with wide columns is cut by `MAX_ENTRY_BYTES` (`jarvis_result_cache.rb:79-92`), which sets `cut: true` but not `truncated`.

- The pivot draws "Total (n)" over part of the rows.
- `built_from` adds a note, but the Total row stays.
- Meanwhile `for_model_of` spoke a total over **all** rows, so the screen total and the spoken total differ.

**Fix:** Use `!@entry["cut"]` (which covers `truncated` too).

## 12. Summary totals add up columns that are balances, not flows. Code

**Where:** `jarvis_tool_runner.rb:302-315`. It totals every money column; the instruction (line 31) says to say amounts only from `_spoken` or summary totals.

**Question:** "Fund NAV / valuations over the last four quarters", or a list of fund snapshots or holdings over time.

**What Jarvis does:** `summary.totals.fmv` is the sum of four quarterly values, about 4× the real figure. The model is pushed to say it ("total valuation ₹…").

**Fix:** Total only columns listed as additive, for example via the ontology field flag `aggregatable: true` with a measure. Never total a list whose rows carry a date column the list runs across. Also label the totals "sum of rows" in the summary.

## 13. Page scope "through" a fund uses names. Code (low)

**Where:** `jarvis_page_scope.rb:92-95`.

**What happens:**

- `investor_name_in` with every LP name of the fund is sent as a filter. Two investor records in one firm can share a name (for example an LP and a portfolio company record, both `Investor`), and then the other record's rows come in too.
- The header prints every name: `JarvisFilterLabel` has no cap on `_in` values, so on a fund with 200 LPs it is a wall of text.

**Fix:**

- Use an id-based condition (`id_in` / `investor_id_in`) where the entity has one.
- Cap `_in` in the label ("in 200 names").

## 14. Some currency symbols map to the wrong currency. Confirmed (unit)

**Where:** `jarvis_answer_table.rb:126-131`.

**What happens:** `currency_for("£")` returns **FKP** and `"¥"` returns **CNY**.

- A GBP fund is then reformatted, totalled and spoken as Falkland pounds; a JPY fund as yuan.
- `"$"` is always USD, so CAD/AUD/SGD would read as US dollars whenever Money formats them as bare `$`. On dev, CAD is "CA$" and SGD is "S$", so those are safe today.

No dev fund is GBP/JPY today, so likelihood is low.

**Fix:** Pin a priority map, `{ "$"=>"USD", "£"=>"GBP", "€"=>"EUR", "¥"=>"JPY", "₹"=>"INR" }`. Better, carry the ISO code from the data manager (rows already have `currency` for holdings and valuations) instead of guessing from the symbol.

## 15. A reused `call_ref` replays the old answer, whatever the arguments. Code (low)

**Where:** `jarvis_tool_runner.rb:73-74`.

**What happens:** The `call_ref` is Gemini's function-call id, relayed by the browser. Any repeat inside the session, such as a reconnect or resumption that restarts ids, returns the earlier lookup's rows for a different question.

**Fix:** Store the args digest on `JarvisLookup`. Replay only when it matches, and otherwise refuse with "duplicate reference".

## 16. False "mismatch" flags hide real ones. Code

**Where:** `jarvis_tool_runner.rb:361-376`, `jarvis_figure_check.rb`.

**What happens:**

- `figures_of` keeps the first 100 numbers only, and leaves out group totals (finding 3). Correct figures from row 60, or from a group, are flagged "mismatch".
- In the other direction, any spoken number within 1% of **any** number in the turn passes, so a figure taken from the wrong row passes too.

**Fix:**

- Put totals and grouped totals first.
- Raise the cap for aggregates.
- Record which column each figure came from, and match the spoken figure against that column's values.

## 17. The deep run stores results cut at 64 KB, while the model sees them in full. Code (low)

**Where:** `jarvis_call_refs.rb:111`.

**What happens:** The evidence check of phase 5 reads the cut copy. A correct figure from past 64 KB can't be verified, and the deep answer falls back to "Here's what I found."

**Fix:** Cut what is given to the model at the same size (`cite`), or keep the parsed figures separately.

## 18. Account-entry sums are not limited to one reporting date. Code

**Where:** `fund_assistant_data_manager.rb:828-857`.

**Question:** "What is Fund I's NAV?"

**What Jarvis does:** The model calls `aggregate: sum` with `entry_type_eq: "NAV"` and no `reporting_date`, and gets the sum of every quarter's NAV.

**Fix:** For point-in-time entry types, require `reporting_date_eq`, or answer with the latest date per fund. At minimum, return `dates_covered` with the sum so the model can see it.

---

## Checked and found sound

- **Session isolation:** `JarvisSession` is reached only through `policy_scope` (same user and entity). Cache keys carry the session id, and tool calls run as `session.user` through Pundit scopes. No cross-firm read path was found.
- **Custom-field ransackers:** registered under a mutex per entity, so no cross-firm leak.
- **`McpArgumentCheck`:** blank, uncastable and empty-list conditions are refused; Ransack would otherwise drop them silently.
- **`CutList`:** a true count is given only when no permission filter hid rows. Tiles, tables and speech all refuse totals and counts on a cut list.
- **Tiles:** a `match` is refused for total and count (the Call 5 tile bug fixed today).
- **The late scope:** a single definition shared by the row field `outstanding`, the SQL in `DERIVED_MONEY_FIELDS` and the ransacker.
- **JS auto table:** held back until the end of the answer, and dropped when a later lookup or Jarvis's own table follows. Edge case: a list lookup made last only to name things (after the answer's lookup) becomes the auto table under the answer. Consider drawing the auto table of the lookup that the spoken figures came from, not the last one.

## Not reviewed in depth

- Review packs (`jarvis_review_pack/*`), the deck builder, Outbox tools and briefing kinds were only skimmed.
- `gemini-helium` is the new default in `config/jarvis_models.yml`. Per `llm_models.rb` it needs the registry refresh. If the RubyLLM registry on a server lacks it, deep runs and the router fail on every firm without a pin. Check this before deploy.
