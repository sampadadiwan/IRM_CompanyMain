# Spike results — add-support-assistant

Throwaway scripts lived in the session scratchpad; no production code was written.

## 0.1 MCP tool as a RubyLLM tool, in-process (2026-12-05) — ✅ works

**How:** a `RubyLLM::Tool` subclass whose instance sets `name`, `description` and `parameters_schema`
from the MCP class (`tool_name`, `description`, `input_schema.to_h`) and whose `execute(**args)` calls
`mcp_class.call(server_context: {user:, entity:}, **args)` and returns the response's text. Same
pattern as RubyLLM 2.1.1's own `RubyLLM::MCP::Tool`.

| Check | Result |
|---|---|
| Schema sent to OpenAI | Unchanged (OpenAI uses the Responses protocol, `strict: false`) |
| Schema sent to Gemini | Unchanged (`parametersJsonSchema` takes full JSON Schema) |
| `get_commitment_details` own commitment (dev user 413, entity 1972) | Full JSON row |
| Another entity's commitment | `{"error":"Commitment 3594 not found, or you do not have access to it."}` (X13/X14 shape) |
| `list_capital_calls limit: 2` | Two rows |
| Unknown filter `made_up_field_eq` | `` `made_up_field_eq` is not a known attribute of capital call. Filterable attributes: … `` (E13 recovery works) |
| Unknown sort | `` `made_up desc` is not a sortable field … Valid sort values: … `` |
| Unknown top-level argument `bogus:` | **`ArgumentError` from the tool's keyword signature** |

**Design changes from 0.1** (added to lld.md › McpToolBridge):
1. The bridge drops `$schema` from the schema it hands RubyLLM (not needed by any provider; avoids a strict-provider reject).
2. The bridge checks argument names against the schema's `properties` first and returns
   `{error: "unknown argument: bogus. Allowed: …"}` instead of letting `ArgumentError` reach the rescue.

## 0.2 Real question, real model (2026-12-05) — ✅ works

**Setup (user's choice):** dev DB **test** data on 3306 (entity 1972, fund Alpha AIF I, investor
"Mohith2", commitment 3626), dev credentials' key. Model: `gemini-3-flash-preview` (entity default).
Tools: the user's 24 MCP tools through the 0.1 bridge + throwaway `search_code` (grep) and
`read_code` (≤ 300 lines) over `git archive HEAD` minus policies, devise, credentials, keys.

**Question:** "Why is Mohith2's called amount zero in Alpha AIF I?"

| Measure | Value | vs. design cap |
|---|---|---|
| Seconds | **46.1** | 300 s |
| Lookups | **20** (6 data, 14 code: 5 searches, 9 reads) | 25 |
| Tokens in / out / thinking | 94,430 / 3,818 / 2,945 | — |
| Cost at RubyLLM registry prices ($0.50 / $3 per M) | **≈ $0.07** (on the firm's own key) | — |

**Answer quality:** correct. No approved call since the commitment date; "Drawdown 3" is unapproved and
predates the commitment. It used Summary / Key figures / Details / Follow-ups. **No code, paths,
class or method names** were shown.

**Findings → design changes**
1. **Invalid regex looked like "no matches".** `update_columns(call_amount_cents:` is not a valid
   pattern; grep printed an error and the model got nothing. → `search_code` is **literal by default**,
   `regex: true` opt-in, and an invalid pattern returns `invalid pattern: …` (new **E41**).
2. **Finding classes cost lookups.** 4 of the 14 code lookups were `class X` searches plus a wrong-path
   read. `find_definition` over the symbol index (phase 3) replaces these; expect ~14 → ~9.
3. **Dates came out as `30 Nov 2026`.** → The brief passes the locale's `date.formats.default`.
4. **Tokens grow per lookup** (the whole history goes out again on each step): ~94k for 20 lookups.
   At 50 questions a day the worst case is ≈ $3.50 per user per day on the firm's key.
5. **20 of 25 lookups for a simple question** is close to the cap. Finding 2 should bring that down.
   Keep 25, and look again after phase 3 with `find_definition` in place.

## 0.3 Go-ahead — pending
