# Doc generation on templates whose numbered lists take their levels from a list style
# Worked examples: openspec/changes/fix-docx-preserver-list-style/report.md#verification
@documents
Feature: DOCX formatting preserver and list styles
  Generated documents are post-processed before PDF conversion so LibreOffice keeps the template's list
  indentation. A list pasted in from another Word document often takes its levels from a list style, and
  a numbered item often sets only its left indent. Neither may fail generation or change how Word shows it.

Background:
  Given there is a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Horizon Growth Fund II" for the entity

# H1 — Happy path: a style-linked list whose items set only a left indent is post-processed, and the items keep their partial indent
Scenario: Style-linked list with partial indents
  Given a Word template whose list takes its levels from list style "ImportedStyle26" with level 0 indented left 720 hanging 360
  And the list has items "In managing the aforesaid conflicted transactions" and "The Investment Manager will be transparent" indented left 1134 with no hanging
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And items "In managing the aforesaid conflicted transactions" and "The Investment Manager will be transparent" are still indented left 1134 with no hanging

# H2 — Happy path: a commitment document generates from such a template (the reported Consent failure)
Scenario: Commitment document from a template with a style-linked list
  Given a Word template whose list takes its levels from list style "ImportedStyle26" with level 0 indented left 720 hanging 360
  And the list has items "In managing the aforesaid conflicted transactions" and "The Investment Manager will be transparent" indented left 1134 with no hanging
  And the fund has a "Commitment Template" template "Consent" made from the Word template
  And the fund has a commitment from "Farah Ali" whose KYC is "verified"
  When documents are generated from "Consent" for "Farah Ali"'s commitment
  Then the generation reported no errors
  And "Farah Ali"'s commitment has a document from "Consent"

# E1 — Edge case: an item with no indent of its own gets the hanging indent of the list style's level, not 0
Scenario: Item without its own indent in a style-linked list
  Given a Word template whose list takes its levels from list style "ImportedStyle26" with level 0 indented left 720 hanging 360
  And the list has items "In managing the aforesaid conflicted transactions" and "The Investment Manager will be transparent" indented left 1134 with no hanging
  And the list has an item "All Conflicted Transactions shall be at arms length" with no indent of its own
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And item "All Conflicted Transactions shall be at arms length" is indented left 1134 hanging 360

# E2 — Edge case: an ordinary list (levels defined in place) is handled exactly as before
Scenario: Ordinary list is unchanged
  Given a Word template with an ordinary list whose level 0 is indented left 720 hanging 360
  And the list has items "Clause one" and "Clause two" indented left 1134 with no hanging
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And level 0 of list definition "0" is indented left 1134 hanging 360
  And items "Clause one" and "Clause two" are still indented left 1134 with no hanging

# E3 — Edge case: the list style's shared definition is never written, and the linking definition gets no levels
Scenario: Shared list style definition is left alone
  Given a Word template whose list takes its levels from list style "ImportedStyle26" with level 0 indented left 720 hanging 360
  And the list has items "In managing the aforesaid conflicted transactions" and "The Investment Manager will be transparent" indented left 1134 with no hanging
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And level 0 of list definition "142" is indented left 720 hanging 360
  And list definition "44" still has no levels of its own

# E4 — Edge case: a list level with no indent of its own
Scenario: List level without an indent
  Given a Word template with an ordinary list whose level 0 has no indent
  And the list has items "Clause one" and "Clause two" indented left 1134 with no hanging
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And level 0 of list definition "0" is indented left 1134 hanging 0

# X1 — Error case: a failed generation still reports the same message, and the log now carries the error class and backtrace
Scenario: Generation error is logged with its backtrace
  Given the fund has a "Commitment Template" template "Consent" from "Commitment Agreement Template2.docx"
  And the fund has a commitment from "Farah Ali" whose KYC is "verified"
  And generating a commitment document raises "undefined method '[]' for nil"
  And the Rails log is captured
  When documents are generated from "Consent" for "Farah Ali"'s commitment
  Then the generation reported an error containing "Error generating Consent for Farah Ali"
  And the generation reported an error containing "undefined method '[]' for nil"
  And the Rails log has an error line naming "NoMethodError" with a backtrace

# X2 — Error case: a list style named by the list but missing from the file
Scenario: List style that is not in the file
  Given a Word template whose list takes its levels from list style "MissingStyle" that is not in the file
  And the list has items "Clause one" and "Clause two" indented left 1134 with no hanging
  When the formatting preserver runs on the Word template
  Then the formatting preserver finished without an error
  And items "Clause one" and "Clause two" are still indented left 1134 with no hanging
  And list definition "44" still has no levels of its own
