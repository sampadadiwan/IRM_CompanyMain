# documents/template-kyc-verification Specification

## Purpose
Lets each template document decide whether documents generated from it need the investor's KYC to be verified, so
documents such as a PPM can reach investors before KYC is done while every other template stays KYC-gated.

## Requirements

### Requirement: KYC setting on every template
Every document marked as a template SHALL have the setting "Generate only when KYC is verified". The setting SHALL be
ticked by default for new templates, and every template that exists when the setting is introduced SHALL have it
ticked. The document form SHALL show the setting only while Template is on, and the document page SHALL show "KYC
verification required: Yes" or "No" for a template.

#### Scenario: New template defaults to ticked
- **WHEN** a fund admin uploads a document and turns Template on
- **THEN** "Generate only when KYC is verified" is ticked

#### Scenario: Existing templates are ticked after the release
- **WHEN** the release is deployed to an entity with existing templates
- **THEN** every existing template shows "KYC verification required: Yes"

#### Scenario: Setting hidden for a non-template
- **WHEN** a user edits a document with Template off
- **THEN** the form does not show "Generate only when KYC is verified"

#### Scenario: Unticking is saved
- **WHEN** a fund admin unticks the setting on the PPM template and saves
- **THEN** the PPM document page shows "KYC verification required: No"

### Requirement: Generation follows the template's setting
When documents are generated from a template for an investor, generation SHALL go ahead for an investor whose KYC is
not verified only when that template's setting is unticked. A ticked template SHALL skip that investor with the same
message each generation path shows today. An investor with no KYC SHALL be skipped for every template, with the
message shown today. A verified KYC SHALL generate as today. This SHALL apply to commitment documents, investor
statements (per commitment and per investing entity, including those started from an allocation run), KYC documents,
capital call notices, distribution notices and EOI documents. Templates are checked one by one, so one run can
generate the unticked templates and skip the ticked ones for the same investor.

#### Scenario: Unticked commitment template for an unverified KYC
- **WHEN** a fund admin generates the unticked PPM template for Farah Ali, whose KYC is not verified
- **THEN** the PPM is generated on Farah's commitment

#### Scenario: Ticked commitment template for an unverified KYC
- **WHEN** a fund admin generates the ticked Contribution Agreement for Farah Ali, whose KYC is not verified
- **THEN** no document is generated and the alert says "Farah Ali is not verified"

#### Scenario: Generate All with mixed templates
- **WHEN** a fund admin clicks Generate All Documents on Farah's commitment, with the PPM unticked and the Contribution Agreement ticked
- **THEN** the PPM is generated and the Contribution Agreement is skipped with "Farah Ali is not verified"

#### Scenario: No KYC is always refused
- **WHEN** documents are generated from the unticked PPM template for a commitment with no KYC
- **THEN** no document is generated and the alert says "No Investor KYC found"

#### Scenario: Unticked statement template
- **WHEN** an investor statement is generated from an unticked statement template for a commitment whose KYC is not verified
- **THEN** the statement is generated

#### Scenario: Unticked statement template per investing entity
- **WHEN** an allocation run generates investor statements per investing entity from an unticked template, and one commitment's KYC is not verified
- **THEN** that commitment's investor gets a statement

#### Scenario: Unticked KYC template
- **WHEN** a fund admin generates an unticked KYC template for a KYC that is not verified
- **THEN** the document is generated on the KYC

#### Scenario: Unticked call notice template
- **WHEN** notices are generated for a capital call whose notice template is unticked, and one investor's KYC is not verified
- **THEN** that investor's remittance gets a notice

#### Scenario: Ticked distribution notice template
- **WHEN** notices are generated for a distribution whose notice template is ticked, and one investor's KYC is not verified
- **THEN** that investor's payment gets no notice and the alert says "Investor Kyc not verified"

### Requirement: Commitment actions offer what can be generated
On a commitment whose KYC is not verified, the Actions menu SHALL show "Generate All Documents" and one "Generate
<template>" entry per unticked commitment template, and SHALL hide the ticked ones. It SHALL show "Generate Investor
Statement" when at least one statement template is unticked, and the statement form SHALL list only the unticked
statement templates. When every applicable template is ticked, these entries SHALL stay hidden, as today. A commitment
with a verified KYC SHALL show every entry, as today. A direct request for a ticked template on an unverified
commitment SHALL generate nothing and report the skip.

#### Scenario: Menu lists only unticked templates
- **WHEN** a fund admin opens Farah's commitment (KYC not verified) with the PPM unticked and the Contribution Agreement ticked
- **THEN** the Actions menu shows "Generate All Documents" and "Generate PPM — Horizon Growth Fund II" but not "Generate Contribution Agreement"

#### Scenario: Nothing unticked keeps the menu hidden
- **WHEN** a fund admin opens a commitment whose KYC is not verified and every commitment template is ticked
- **THEN** the Actions menu shows no generate entries

#### Scenario: Verified commitment with no templates keeps the menu
- **WHEN** a fund admin opens a commitment whose KYC is verified and whose fund has no commitment templates, and clicks Generate All Documents
- **THEN** the entry is shown as today and the alert says "No templates found"

#### Scenario: Statement form lists only unticked templates
- **WHEN** a fund admin opens Generate Investor Statement on a commitment whose KYC is not verified, with one of two statement templates unticked
- **THEN** the template list shows only the unticked one

#### Scenario: Direct request for a ticked template
- **WHEN** a request generates the ticked Contribution Agreement for Farah's unverified commitment, bypassing the menu
- **THEN** no document is generated and the alert says "Farah Ali is not verified"

#### Scenario: Evergreen folio statement form
- **WHEN** a folio with an unverified KYC opens Generate statement, and only the statement template "Early Statement" is unticked
- **THEN** the form offers only "Early Statement", and a request for another statement template is refused with "Template not found"
