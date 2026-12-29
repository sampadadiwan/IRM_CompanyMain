@security
# Check now is for people who can edit the template, in the template's own firm
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md (X5, X6)
Feature: Template Check authorization
  Only a user who may edit a template can start its check. A view-only user gets no button and a crafted
  request is refused; another firm's user cannot reach the template at all.

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Golden Angels;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=Alpha AIF I" for the entity
  Given the fund has the template "FATCA check" made from "fatca_broken"

# X5 — Error case: a view-only employee sees no Check now button, and a direct POST is refused
Scenario: View-only Check now
  Given "Arjun" is an employee of my firm who can only view the fund
  When "Arjun" opens the template "FATCA check"
  Then there is no Check now button
  When "Arjun" posts Check now for the template "FATCA check" directly
  Then the direct request was refused

# X6 — Error case: another firm's company admin posting Check now for this template is refused
Scenario: Other firm
  Given "Omar" is a company admin of another firm "Northwind"
  When "Omar" posts Check now for the template "FATCA check" directly
  Then the direct request was refused

# X14 — Security: a fix reference made in another chat is refused; nothing changes
@support_assistant
Scenario: Fix reference from another chat
  Given the Support Assistant is on for my firm
  And the model will preview a fix of the template "FATCA check"
  And the model's next turn starts afresh
  And the model will apply a fix reference for "FATCA check" made in another chat
  When Meera asks the Support Assistant "yes, overwrite"
  Then the lookup "fix_document_template" returned "made in another chat or by another user"
  And there is no before-fix copy of "FATCA check"

# X15 — Security: another firm's template id reads as not found; nothing is prepared
@support_assistant
Scenario: Fix another firm's template
  Given the Support Assistant is on for my firm
  And another firm has the template "Blue FATCA" made from "fatca_broken" and a commitment from "Zeta LLP"
  And the model will preview a fix of the other firm's template
  When Meera asks the Support Assistant "Fix the Blue FATCA template"
  Then the lookup "fix_document_template" returned "not found or no access"
  And the answer shows no overwrite warning

# X18 — Security: CapHive support signed in as the firm gets the Support Assistant, but it is never given the
# template fix, so support cannot overwrite the client's template
@support_assistant
Scenario: Support session cannot fix
  Given the Support Assistant is on for my firm
  And Meera is signed in as CapHive support
  And the model will answer "I can explain the problems, but not change the template."
  When Meera opens her dashboard
  Then the dashboard offers the Support Assistant
  When Meera asks the Support Assistant "Fix the FATCA check template"
  Then the Support Assistant answers "I can explain the problems, but not change the template."
  And the model was not offered "fix_document_template"
  And there is no before-fix copy of "FATCA check"

# X19 — Security: an apply in the same turn as its preview is refused; only the warning is shown
@support_assistant
Scenario: Apply in the preview turn
  Given the Support Assistant is on for my firm
  And the model will preview a fix of the template "FATCA check"
  And the model will apply the fix it previewed for "FATCA check"
  When Meera asks the Support Assistant "fix it"
  Then the lookup "fix_document_template" returned "only after the user replies"
  And the answer shows the overwrite warning for "FATCA check"
  And there is no before-fix copy of "FATCA check"
