# Post-deploy steps — distribution-payout-files

Payout files (a fund's NACHA or bank-template file, downloaded per distribution) are offered on US servers only
(`CURRENT_SITE=US`). The three new tables and the KYC's `aba_routing_number` column come with the standard deploy's
migrations, so there is nothing to run for them. Design: `openspec/changes/distribution-payout-files/design.md` (*Post-deploy steps*).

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
Customer Success tells US fund admins: fill in each investor's **ABA Routing Number** on their KYC (a built-in KYC
field on US servers, under the IFSC/SWIFT box; KYC imports take an "Aba Routing Number" column), then set up
**Actions → Fund Setup → Payout File Format** on the fund. A saved format is active at once; no second approver.
NACHA formats use the KYC's ABA field by default. ACH needs each investor's 9-digit ABA number, which KYCs did not
hold before. Filling it in on a verified KYC unverifies the KYC until another KYC approver verifies it, and payout
files leave unverified KYCs out, so admins should plan for that second check. Done when CS confirms the message
was sent.

### first-file-check — Validate the first NACHA file with the bank
With the first client: download a NACHA file on a test distribution and run it through the bank's file validator
before any live upload (banks differ in header details). Done when the bank's validator accepts the file.
