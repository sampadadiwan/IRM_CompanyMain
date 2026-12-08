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
