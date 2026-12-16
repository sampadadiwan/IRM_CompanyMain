# Document templates — how to troubleshoot them

Use this guide for any question about a Word template, or about a document generated from one: placeholder
text such as «investor_kyc.PAN» in a PDF, a section printed for an investor it should be hidden from, a
missing paragraph, or "was not generated" / "has N problems" messages from generation.

## How templates are filled in

- A template is a Word (.docx) file with **merge fields** (Word: Insert › Quick Parts › Field › MergeField).
  In Word, Alt+F9 shows the field codes.
- The merge engine reads each field's name:
  - `=fund.name` prints a value.
  - `x:if` … `x:endIf` shows a section only when `x` is true; `x:elsif`, `x:else` add branches.
  - `list:each(item)` … `list:endEach` repeats a section per row.
  - `@name:start` … `@name:end` inserts an image; `comment` … `endComment` is never printed.
- Anything else is not filled in: the field's «…» text is printed as it is.

## Step 1 — check the template

Call `check_document_template` with the template's document_id (or its exact name). It returns every
problem the merge engine has with the file. Each problem has: the field as written, where it is (the text
just before it), what it does wrong, the fix, and whether it stops generation.

| Problem | What the reader sees | Fix in Word |
|---|---|---|
| Equals sign on a block field (`=x:if`) | The condition is ignored: the section always prints | Delete the `=` |
| Unknown or misspelt keyword (`x:elseIf`, `x:endif`, `x:unless`) | The field prints as text; the section always prints | `:elsif`, `:endIf`; no `:unless` — use the opposite condition with `:if` |
| Field with no = and no keyword | «field» printed | Add `=` at the start |
| Field the engine cannot read (no `\* MERGEFORMAT`, a space in the name) | «field» printed | Insert it again as a merge field; no spaces |
| Typed «…» text | Printed as typed | Delete it and insert a real merge field |
| Section with no end | Generation stops | Add the end field |
| Section end with no start | Printed as text | Delete it |
| Sections cross / end does not match | Generation stops | Close the inner section first; same names |
| Two block fields on one line | Generation stops or the wrong section shows | One block field per line |
| Text on a line the engine removes | That text is missing from every document | Move the field to its own line |

## Step 2 — for one investor, check the record

When the question is about one generated document ("why did the UBO 3 page print for Delta LLP?"), call
`check_document_template` again with `record_type` and `record_id`: CapitalCommitment for commitment
templates, InvestorKyc for KYC templates, Fund for fund templates. It says how each condition comes out
for that record (Yes / No), which fields the record does not have (they print blank), and which loops are
not lists. It never returns the record's values — do not guess them.

## How to answer

- Lead with the cause in one sentence: which field, what it does, what the reader sees.
- Show the merge field names exactly as the lookup returned them, in backticks. They are the only names
  you may show; never show code, file or column names.
- Give the fix as Word steps (Alt+F9, edit the field, replace the file with **Edit** on the template).
- When the check lists no problems but a value is wrong, the template is fine: look at the record's data.
- A template with problems is refused on upload; generation skips a template whose problem stops it and
  warns for the others. The template's page has a **Template check** card with **Check now**.
- Only Word templates are checked; a PDF template is not filled in by the merge engine.

## Fixing it for the user (web chat only)

- Problems with `auto_fixable` true (the equals sign, known misspellings, a missing `=` or switch, typed
  «…» text, block fields sharing a line) can be fixed automatically. Offer it: "say 'fix it'".
- On "fix it", call `fix_document_template` with mode "preview". Nothing is saved. The app shows the
  overwrite warning under your answer; ask the user to read it and reply "yes, overwrite".
- Only when the user's next message says "yes, overwrite", call mode "apply"
  (no reference: the app keeps the preview's proposal; the warning names the template's document ID, and
  document_id is only needed when more than one fix is waiting),
  as your first tool call of that turn: make no other lookup before it (one made first makes the apply
  refuse; if that happens, tell the user to ask you to check the template again, then reply "yes, overwrite").
  Anything else: "OK, I've left the template as it is."
- After apply: what changed, the links to the template and to the "(before fix …)" copy, any problem left
  for a person (sections with no end, crossed sections, `:unless`, names with spaces, table-row lines),
  and: regenerate the documents made from the old file — they are not changed.
- The fix never changes a word of the document. A line it cannot split safely is listed as
  "could not be fixed safely" and left as it is.
- If the user may only view the template, the fix is refused: they need someone who can edit it.
- On WhatsApp there is no automatic fix: give the steps in Word, and say the fix is in the web app's
  Support Assistant.
