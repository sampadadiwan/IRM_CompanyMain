# Template Check — sample templates to try by hand

The Word files in `public/sample_uploads/template_check/` each break a known set of the merge engine's rules
(`add-sablon-template-check`). Use them to try every Template Check screen in dev or staging.

```mermaid
flowchart LR
  S["sample .docx"] -->|"Upload (Documents › New, Template on)"| U["refused: problem list in the form"]
  S -->|"rake template_checks:load_samples"| T["stored as a template<br/>card: Not checked yet"]
  T -->|Check now| C["card lists the problems"]
  T -->|Generate documents| G["warning, or 'was not generated'"]
  T -->|"Support Assistant: 'fix the … template'"| F["overwrite warning → 'yes, overwrite' → fixed"]
```

## Two ways in

- **Upload:** add a document with **Template** ticked and choose a sample. Every sample except 02 and 11 is
  refused, and the form lists its problems.
- **Stored past the check** (for Check now, generation and the assistant's fix): the upload refuses these
  files, so they are stored the way templates saved before the release are.

  ```
  FUND_ID=<fund id> bundle exec rake template_checks:load_samples             # dry run: lists what it would store
  FUND_ID=<fund id> EXECUTE=1 bundle exec rake template_checks:load_samples   # stores "Sample - …" templates
  ```

  `USER_ID=<id>` sets the uploader (by default, the firm's first employee). The task refuses to run in production
  and skips samples the fund already has.

## The samples

| File | Problems | Stops generation? | Support Assistant fix | What to look at |
|---|---|---|---|---|
| 01 FATCA broken - 7 problems, all auto-fixable | 7 | No (warning) | 6 changes, none left | The trigger case: "=" on four conditions, two block fields on the "Date: Place:" line |
| 02 FATCA fixed - clean | 0 | — | "no problems to fix" | The same document, fixed by hand |
| 03 Every auto-fixable rule | 7 | **Yes** (1 problem) | 7 changes, none left | One of each rule the fixer handles; after the fix it generates |
| 04 Section with no end - stops generation | 1 | **Yes** | Nothing it can fix | Generation: "'…' was not generated: the section starting «…» has no end" |
| 05 Crossed sections - stops generation | 1 | **Yes** | Nothing it can fix | Two sections that end in the wrong order |
| 06 Partly fixable - one left for a person | 3 | **Yes** | 2 changes, 1 left | The fix saves what it can and names what is left |
| 07 Unless - needs a person | 4 | No | 2 changes, 2 left | `:unless` is not an engine keyword: it has to be rewritten in Word |
| 08 Placeholder fields - bare and spaced names | 2 | No | 1 change, 1 left | A field with no "=" prints its own name; a name with a space can't be fixed automatically |
| 09 Condition in the page header | 3 | No | 3 changes, none left | Problems in the header, not only the body |
| 10 Fifty-one problems - list capped at 50 | 51 | No | 51 changes | The list stops at 50, then "…and 1 more problem" |
| 11 Clean commitment letter | 0 | — | — | Saves; the card shows "✓ No problems found" |

## FAQ

**Q: Why does the upload refuse a sample that I want to try fixing?**
Any template with problems is refused on upload, so nobody can store a new broken one. Templates saved before the
release were never checked. `load_samples` stores the files the same way, so their card starts at
"Not checked yet".

**Q: Which samples generate documents?**
Only those whose "Stops generation?" is No. Their generation finishes with one warning per template. Samples 03,
04, 05 and 06 are skipped for every record, with one message that names the problem.
