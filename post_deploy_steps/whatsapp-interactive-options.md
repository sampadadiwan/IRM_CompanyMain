# Post-deploy steps — whatsapp-interactive-options

The WhatsApp chat now sends its choices (assistant menu, fund menu, options the assistant offers)
as WATI reply buttons and lists. WATI does not document the shape of a tapped reply on its webhook,
so the first live tap is checked by hand. Design:
`openspec/changes/whatsapp-interactive-options/design.md#post-deploy-steps`.

## staging_in

### wa-reply-shape — Confirm a tapped list reply is read correctly
Message the staging WATI number from a test investor with two or more funds, open *Choose fund* and
tap a fund. Then on the staging app server:
```
grep "interactive reply" log/staging.log | tail -5
```
Done when the log shows the `listReply` with the tapped fund's title, and the chat replies
"Great! I'll answer your questions about *<fund>*. What would you like to know?". If the title is
missing from the logged reply, tell the developer: the job reads `title`, then `text`, then `payload`.

### wa-qa-checklist — Run the QA checklist
Run `openspec/changes/whatsapp-interactive-options/qa-checklist.md` (or its archived copy) and record
the sign-off.

## production_in

### wa-smoke — Smoke-test buttons and lists on the live number
From an internal test investor, message the live WATI number: check the fund list opens from
*Choose fund*, a tap selects the fund, and an answer with choices shows buttons under it.
Done when all three work.
