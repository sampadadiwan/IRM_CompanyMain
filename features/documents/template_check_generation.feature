# The Template Check at generation: a stopping template is skipped once per run, a warning template generates
# with one warning, a clean one adds nothing
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md#3-generation--phase-2
Feature: Template Check at generation
  Before merging, generation reads each template's stored check (checking it first when there is none).
  The stop/warning decision follows what the merge engine does with the template as written.

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha AIF I" for the entity

# H5 — Happy path: a clean template generates for every commitment with no added message
Scenario: Clean template
  Given the fund has the checked template "Commitment letter" made from "gen_clean"
  And the fund has 3 commitments with verified KYC
  When documents are generated for every commitment of the fund
  Then 3 commitments have a document from "Commitment letter"
  And the generation reported nothing about template checks

# H6 — Happy path: a template with 4 problems that do not stop it generates for all, with one warning
Scenario: Warning template
  Given the fund has the template "Letter with bare fields" made from "gen_warning"
  And the fund has 3 commitments with verified KYC
  When documents are generated for every commitment of the fund
  Then 3 commitments have a document from "Letter with bare fields"
  And the generation reported 1 message containing "Template 'Letter with bare fields' has 4 problems that can put wrong content in documents — open its Template check."

# H7, E28, X8 — Happy path: a stopping template is skipped for every record with exactly one message (toast and
# error email); the clean template in the same run still generates
Scenario: Stop template
  Given the fund has the template "No end" made from "no_end"
  And the fund has the checked template "Commitment letter" made from "gen_clean"
  And the fund has 3 commitments with verified KYC
  When documents are generated for every commitment of the fund
  Then no commitment has a document from "No end"
  And 3 commitments have a document from "Commitment letter"
  And the generation reported 1 message containing "'No end' was not generated: the section starting «investor_kyc.individual?:if» has no end. Open its Template check."
  And the error email lists "'No end' was not generated: the section starting «investor_kyc.individual?:if» has no end"

# H8 — Happy path: a template never checked is checked once at generation and stored; the FATCA file's
# problems do not stop the engine as written (E63), so it generates with one warning
Scenario: Never checked
  Given the fund has the template "FATCA check" made from "fatca_broken"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  And "Dorsey Family Office"'s KYC has the custom field "ubo_no" set to "2"
  When documents are generated for every commitment of the fund
  Then the template "FATCA check" has a stored check from generation
  And "Dorsey Family Office"'s commitment has a document from "FATCA check"
  And the generation reported 1 message containing "Template 'FATCA check' has 7 problems"

# E27 — Edge case: two warning templates give two warnings, one per template
Scenario: Two warning templates
  Given the fund has the template "Letter with bare fields" made from "gen_warning"
  And the fund has the template "Short letter" made from "gen_warning_one"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When documents are generated for every commitment of the fund
  Then the generation reported 1 message containing "Template 'Letter with bare fields' has 4 problems"
  And the generation reported 1 message containing "Template 'Short letter' has 1 problem that"

# E29 — Edge case: a template checked with problems, then given a clean file, generates with no warning
Scenario: File replaced
  Given the fund has the template "Letter" made from "gen_warning"
  And the template "Letter" has been checked
  And the file of the template "Letter" is replaced with "gen_clean"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When documents are generated for every commitment of the fund
  Then "Dorsey Family Office"'s commitment has a document from "Letter"
  And the generation reported nothing about template checks

# E31 — Edge case: a generator used outside a DocGenJob run refuses a stopping template with the plain problem text
Scenario: Generator outside the run loop
  Given the fund has the template "No end" made from "no_end"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When the commitment generator runs "No end" for "Dorsey Family Office"'s commitment on its own
  Then the generator stopped with "'No end' was not generated: the section starting «investor_kyc.individual?:if» has no end"

# X21 — Error case: outside a DocGenJob run, a stored template the check cannot read is left to the engine (as in
# a run, E34): it is not refused as a Template Check stop
Scenario: Unreadable template outside the run loop
  Given the fund has the template "Not Word" made from "not_a_word_file"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When the commitment generator runs "Not Word" for "Dorsey Family Office"'s commitment on its own
  Then the generator did not stop for the template check

# E32 — Edge case: the fixed FATCA template shows the Entity 3 page only where the KYC has 3 controlling persons
Scenario: FATCA fixed end to end
  Given the fund has the checked template "FATCA check" made from "fatca_fixed"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  And the fund has a commitment from "Kestrel Holdings" whose KYC is "verified"
  And "Dorsey Family Office"'s KYC has the custom field "ubo_no" set to "2"
  And "Kestrel Holdings"'s KYC has the custom field "ubo_no" set to "3"
  When documents are generated for every commitment of the fund
  Then "Dorsey Family Office"'s document from "FATCA check" contains "Disclosure on Controlling Persons of the Entity 2"
  And "Dorsey Family Office"'s document from "FATCA check" does not contain "Disclosure on Controlling Persons of the Entity 3"
  And "Kestrel Holdings"'s document from "FATCA check" contains "Disclosure on Controlling Persons of the Entity 3"
  And the generation reported nothing about template checks

# E33 — Edge case: only a rule-10 problem (text on a removed line): generated, one warning
Scenario: Rule 10 only
  Given the fund has the template "Dated letter" made from "rule_10"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When documents are generated for every commitment of the fund
  Then "Dorsey Family Office"'s commitment has a document from "Dated letter"
  And the generation reported 1 message containing "Template 'Dated letter' has 1 problem that"

# E34 — Edge case: a stored file that cannot be opened is treated as not checked; generation fails as it did before
Scenario: Unreadable stored file
  Given the fund has the template "Broken file" made from "not_a_word_file"
  And the fund has a commitment from "Dorsey Family Office" whose KYC is "verified"
  When documents are generated for every commitment of the fund
  Then no commitment has a document from "Broken file"
  And the generation reported 1 message containing "Error generating Broken file"
  And the generation reported nothing about template checks
