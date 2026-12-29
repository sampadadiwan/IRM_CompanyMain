# Jarvis review templates — a firm shapes its reviews in its own words

Owner decision, Dec 19, 2026: "1. But as a template which is free text?" — then "Looks good", "Do it".

## The problem

Every firm got the same review: the same cut-offs (a KYC is flagged 60 days before it expires, six names per line, a company
holding 25% of the portfolio is mentioned), the same sections, tiles and tables. A firm could not say "flag KYCs 90 days out" or
"leave out the Notices section" or "open with the call's purpose".

Free text alone cannot drive a review: the model never does the sums (every figure is worked out in Ruby and checked), so a rule
like "flag anyone owing more than ₹1 cr" has to become a number the Ruby code reads.

## The flow (worked example: Demo Capital 2's capital call template)

1. **Settings › Jarvis house rules → Review templates → Capital call.** The box starts with today's defaults, one per line:
   `Investors named in one line before the rest are counted: 6`, `How far an investor's fee share may be from the typical one…: 25`.
2. The admin edits it:
   ```
   Investors named in one line before the rest are counted: 10
   Leave out the Notices section.
   Open with the call's purpose.
   Show each investor's IRR.
   ```
3. **Check template** — one Gemini Flash call on the firm's key (`JarvisReviewTemplateReader`) sorts each line into
   setting / hide / wording / cannot. Ruby then checks every item against the catalogue (`JarvisReviewTemplate.check`): an unknown
   key, a value out of range, a name the review does not have or a wording line that recommends an investment becomes "can't do"
   with the reason. The page shows:
   - Will apply: Investors named in one line… **10** (default 6)
   - Will leave out: the section "Notices"
   - Wording only: "Open with the call's purpose." (changes how it is written, not what is found)
   - Can't do: "Show each investor's IRR": the call review doesn't read IRR.
4. **Apply template** — the items travel back through the page and are **checked again** before they are stored
   (`JarvisHouseRule#apply_review_template`), so a crafted post can only store catalogue values. Version 1, applied by, when.
5. The next capital call review (`JarvisReviewPack.build` → `shaped`):
   - names up to 10 investors per line (`setting(:names_per_line)` in the pack);
   - has no Notices section: its flags are dropped before the writer sees them, so nothing about notices is written or spoken;
   - the writer gets the wording line as `firm_wording_preferences`, below its fixed rules (rule 8: only where rules 1–7 allow);
   - the card's "How I know" says "Shaped by the firm's review template, version 1, applied Dec 19, 2026".
6. **Reset to defaults** removes the kind's template; reviews read exactly as a firm without one.

## Pieces

| Piece | What it does |
|---|---|
| `config/jarvis_review_settings.yml` | Per review kind: the settings (label, type, default = the pack's old constant, min, max) and the sections / tiles / tables that may be hidden. Adding a cut-off to a template means adding it here and reading it with `setting(:key)` in the pack. |
| `JarvisReviewSettings` | `for(entity, kind)`: the firm's applied value or the default; `hidden?`, `wording`, `summary`. |
| `JarvisReviewTemplate` | The check. Nothing the reader model says is trusted. |
| `JarvisReviewTemplateReader` | The one model call, on Check only. Never at review time. |
| `JarvisReviewPack::Configurable` | Included into each pack: `setting(key)`, `named_limit`. |
| `JarvisHouseRule#review_templates` | JSON column, one entry per kind: text, items, settings, hidden, wording, version, applied_at, applied_by_id. Audited with the record. |

## Rules that hold

- A firm without a template gets exactly the review it got before (the defaults equal the old constants; checked on dev for all
  eight kinds on Dec 19, 2026).
- A template moves a cut-off or hides a part; it never adds a figure, a check the pack does not do, or a recommendation.
- Only house-rules editors (company admins of the firm, as themselves, with Jarvis on) can check, apply or reset.
- "What changed since your last review" still compares problems by their key, so a template change shows as problems gone or new,
  not as a broken comparison.

## Not done yet

- Fund-level overrides (one fund stricter than the firm) — per firm only for now.
- Severity cut-offs by amount ("high above ₹1 cr owed") — not in the catalogue; such a line is "can't do" today.
