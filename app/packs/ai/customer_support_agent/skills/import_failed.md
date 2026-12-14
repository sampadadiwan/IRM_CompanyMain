# Import failed, or only some rows came in

Use this guide for "my upload failed", "some rows are missing after the import", "the import says Completed but
nothing is there", "what does this import error mean".

## Step 1 — find the upload

`list_import_uploads`, sorted by "created_at desc". Match the name or the type to what the user uploaded. If the
page the user asked from is an import, start from it.

## Step 2 — judge it by the rows, not the status

| What you see | What it means |
|---|---|
| Failed rows is 0, processed equals total, status Completed | Everything came in |
| Failed rows is more than 0, even if the status says Completed | Those rows did not come in; the others did |
| Nothing failed, but the status is some other message | Every row came in, and the message is a warning: tell the user what it says |
| No status, uploaded today | Still queued or running. Wait for it to finish |
| No status, older than a day, or fewer rows processed than the total with none failed | It stopped part way. Escalate |

Rows that succeeded stay saved. Only the failed rows need another upload.

## Step 3 — what the message means

| Message | Meaning | What to do |
|---|---|---|
| Column(s) not found: … | The whole file was refused; nothing was saved | Add those columns, spelled as in the sample file, and upload again |
| Duplicate columns found … | Two columns have the same heading; nothing was saved | Rename or remove one, and upload again |
| The first sheet is blank or the first row is empty | Only the first sheet is read, and its first row must be the headings | Move the data to the first sheet |
| Import stopped: row N failed; remaining rows skipped | This type of import stops at the first bad row, because later rows may depend on it | Correct row N, then upload row N and the rows after it |
| Form Tag not specified | There are several forms and none is the default | Fill in the Form Tag column with one of the tags the message lists |
| Error - the row could not be saved … | Something the row refers to was not found | Check that the investor, fund, folio or call named in the row exists and is spelled the same |
| Error followed by a message | The row broke a rule | Explain that message in plain words and say which cell to correct |

Only the first few row errors are in your lookup. The full list is in the results file: the import's page ›
Results. It is the user's own sheet with Success, Success with warnings or Error at the end of each row. There is no results
file when the whole file was refused.

## Step 4 — uploading again

- Use a sheet with only the failed rows, corrected. Do not advise uploading the whole sheet again: what happens to a
  row that is already saved differs by type of import.
- "Success with warnings" means the row was saved but part of it was skipped. The next column says what.

For the columns of one import type, use `search_user_guides` and give only what it returns.

## How to answer

- Lead with the count: how many rows came in and how many failed.
- Group the failures by reason. Do not repeat the same error row by row.
- Say exactly what to change in the sheet, with the import as a link.
