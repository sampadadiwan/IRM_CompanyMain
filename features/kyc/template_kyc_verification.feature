# Template setting "Generate only when KYC is verified"
# Worked examples: openspec/changes/archive/2026-11-28-template-kyc-verification-toggle/design.md#worked-examples
@kyc
Feature: Template KYC verification setting
  A template decides whether its documents need the investor's KYC to be verified

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Horizon Growth Fund II" for the entity

# H1 — Happy path: a new template is ticked by default; unticking it is saved and shown as "No"
Scenario: Untick the setting on a template
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template.docx"
  When I open the edit form of the document "PPM - Horizon Growth Fund II"
  Then the KYC verification toggle is ticked
  When I untick the KYC verification toggle and save the document
  Then the document "PPM - Horizon Growth Fund II" shows KYC verification required "No"

# E1 — Edge case: a template that existed before the setting (column default) shows "Yes"
Scenario: Existing templates are ticked
  Given the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template.docx"
  Then the document "Contribution Agreement" shows KYC verification required "Yes"

# E2 — Edge case: the setting is not offered on a document that is not a template
Scenario: Setting hidden for a non-template
  Given the fund has a non-template document "Fund factsheet" from "Commitment Agreement Template"
  When I open the edit form of the document "Fund factsheet"
  Then the KYC verification toggle is not shown

# H2 — Happy path: an unticked template generates for an unverified KYC
Scenario: Unticked PPM for an unverified KYC
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When documents are generated from "PPM - Horizon Growth Fund II" for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has a document from "PPM - Horizon Growth Fund II"

# H3 — Happy path: Generate All generates the unticked template and skips the ticked one with "<name> is not verified"
Scenario: Generate All with mixed templates
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When all documents are generated for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has a document from "PPM - Horizon Growth Fund II"
  And "Farah Ali"'s commitment has no document from "Contribution Agreement"
  And the generation reported "Farah Ali is not verified"

# H6 — Happy path: an unticked KYC template generates on an unverified KYC
Scenario: Unticked KYC template
  Given the fund has a "KYC Template" template "KYC Welcome Pack" from "KYC Template1.docx"
  And the template "KYC Welcome Pack" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When the KYC template "KYC Welcome Pack" is generated for "Farah Ali"'s KYC
  Then "Farah Ali"'s KYC has a document from "KYC Welcome Pack"

# E3 — Edge case: a verified KYC generates ticked templates as before
Scenario: Verified KYC is unchanged
  Given the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template2.docx"
  And the fund has a commitment from "Omar Khan" whose KYC is "verified"
  When all documents are generated for "Omar Khan"'s commitment
  Then "Omar Khan"'s commitment has a document from "Contribution Agreement"

# E4 — Edge case: a commitment's own override template is judged by its own (ticked) setting
Scenario: Commitment override uses its own setting
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  And "Farah Ali"'s commitment has its own "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  When all documents are generated for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has no document from its own "PPM - Horizon Growth Fund II"
  And the generation reported "Farah Ali is not verified"

# E6 — Edge case: the statement form lists only the unticked statement template, and it generates for an unverified KYC
Scenario: Unticked statement template
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from "Commitment level Investor Statement.docx"
  And the fund has a "Investor Statement Template" template "Annual Statement" from "Commitment level Investor Statement.docx"
  And the template "Quarterly Statement" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  Then the statement form for "Farah Ali"'s commitment lists only "Quarterly Statement"
  When the statement "Quarterly Statement" is generated for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has a document from "Quarterly Statement"

# E8 — Edge case: per-investing-entity statements (allocation runs) honour an unticked template
Scenario: Unticked statement template per investing entity
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from "Commitment level Investor Statement.docx"
  And the template "Quarterly Statement" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When investing-entity statements are generated from "Quarterly Statement" for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has a document from "Quarterly Statement"

# X1 — Error case: no KYC is refused even for an unticked template
Scenario: No KYC is always refused
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Lee Wong" whose KYC is "missing"
  When documents are generated from "PPM - Horizon Growth Fund II" for "Lee Wong"'s commitment
  Then "Lee Wong"'s commitment has no document from "PPM - Horizon Growth Fund II"
  And the generation reported "No Investor KYC found"

# X3 — Error case: another firm's unticked template id does not let an unverified KYC through
Scenario: Another firm's template id
  Given another firm has an unticked statement template "Foreign Statement"
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When investing-entity statements are generated from the other firm's "Foreign Statement" for "Farah Ali"'s commitment
  Then "Farah Ali"'s KYC and commitment have no generated documents

# H4 — Happy path: on an unverified commitment the Actions menu lists only the unticked template
Scenario: Menu lists only unticked templates
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When I open "Farah Ali"'s commitment Actions menu
  Then the Actions menu shows "Generate All Documents"
  And the Actions menu shows "Generate PPM - Horizon Growth Fund II"
  And the Actions menu does not show "Generate Contribution Agreement"

# E5 — Edge case: with every template ticked an unverified commitment shows no generate entries (as today)
Scenario: Nothing unticked keeps the menu hidden
  Given the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template2.docx"
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When I open "Farah Ali"'s commitment Actions menu
  Then the Actions menu shows no generate entries

# E9 — Edge case: a verified commitment with no templates keeps Generate All Documents; the run says "No templates found"
Scenario: Verified commitment with no templates keeps the menu
  Given the fund has a commitment from "Omar Khan" whose KYC is "verified"
  When I click Generate All Documents on "Omar Khan"'s commitment
  Then we get the email with error "No templates found"

# X2 — Error case: a crafted request for a ticked template on an unverified commitment generates nothing
Scenario: Direct request for a ticked template
  Given the fund has a "Commitment Template" template "PPM - Horizon Growth Fund II" from "Commitment Agreement Template2.docx"
  And the fund has a "Commitment Template" template "Contribution Agreement" from "Commitment Agreement Template2.docx"
  And the template "PPM - Horizon Growth Fund II" is set to generate without verified KYC
  And the fund has a commitment from "Farah Ali" whose KYC is "not verified"
  When a request generates "Contribution Agreement" for "Farah Ali"'s commitment, bypassing the menu
  Then "Farah Ali"'s commitment has no document from "Contribution Agreement"
  And we get the email with error "Farah Ali is not verified"
