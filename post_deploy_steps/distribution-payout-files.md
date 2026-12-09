# Post-deploy steps — distribution-payout-files

Payout files (a fund's NACHA or bank-template file, downloaded per distribution) are offered on US servers only
(`CURRENT_SITE=US`). The three new tables come with the standard deploy's migrations, so there is nothing to run
for them. Design: `openspec/changes/distribution-payout-files/design.md` (*Post-deploy steps*).

## production

### faq-import — Add the Payout Files guide's FAQs to FAQ Manager
```
bin/rails guide_faqs:import_markdown
bin/rails guide_search:reindex
```
Adds the questions from the new Payout Files user guide as published FAQ entries (existing entries, including ones
edited in FAQ Manager, are left alone), then rebuilds the FAQ search index. Done when FAQ Manager lists "Where do I
set up a fund's payout file (bank file) format?".

## production_us

### announce-us — Tell US fund admins how to start
Customer Success tells US fund admins: add an "ABA Routing Number" text field on the KYC form, mark it a bank-code
**Payout field**, then set up **Actions → Fund Setup → Payout File Format** on the fund and have another approver
confirm it. ACH needs each investor's 9-digit ABA number, which KYCs did not hold before. Done when CS confirms the
message was sent.

### first-file-check — Validate the first NACHA file with the bank
With the first client: download a NACHA file on a test distribution and run it through the bank's file validator
before any live upload (banks differ in header details). Done when the bank's validator accepts the file.
