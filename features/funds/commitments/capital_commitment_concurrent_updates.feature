# Commitment updates while another process changes the same commitment
# Worked examples: openspec/changes/remove-capital-commitment-optimistic-lock/design.md#worked-examples
@funds
Feature: Concurrent updates to a capital commitment
  Saving a commitment, or a document on it, does not fail because another user or process
  changed the same commitment after it was loaded

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Advantedge;entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is a fund "name=AFF I" for the entity
  And the fund has a "Commitment Template" template "PPM" from "Commitment Agreement Template2.docx"
  And the fund has a commitment from "Axis Bank Limited" whose KYC is "verified"

# H1 — Happy path: the same PPM generated twice at once; both runs succeed, one PPM remains
Scenario: Same template generated twice at once
  Given a generation run for "Axis Bank Limited"'s commitment has loaded it
  When documents are generated from "PPM" for "Axis Bank Limited"'s commitment
  And the loaded generation run for "PPM" finishes
  Then the generation reported no errors
  And "Axis Bank Limited"'s commitment has exactly one unsigned document from "PPM"

# E1 — Edge case: fund-wide run, one commitment changed mid-run; both generated, no error email
Scenario: Commitment updated while a generation run is in progress
  Given the fund has a commitment from "Anuj and Pooja Kumar" whose KYC is "verified"
  And documents are generated from "PPM" for "Anuj and Pooja Kumar"'s commitment
  And a fund-wide generation run has loaded the fund's commitments
  And "Anuj and Pooja Kumar"'s commitment is changed by another process
  When the loaded fund-wide generation run for "PPM" finishes
  Then the generation reported no errors
  And "Axis Bank Limited"'s commitment has exactly one unsigned document from "PPM"
  And "Anuj and Pooja Kumar"'s commitment has exactly one unsigned document from "PPM"

# E3 — Edge case: unrelated fields saved concurrently; both saves succeed
Scenario: Unrelated fields saved concurrently
  When "Axis Bank Limited"'s commitment is saved twice from separately loaded copies
  Then "Axis Bank Limited"'s commitment keeps both saved values

# E4 — Edge case: document uploaded to a commitment that changed after it was loaded
Scenario: Document uploaded to a commitment that changed after it was loaded
  Given "Axis Bank Limited"'s commitment is loaded
  And "Axis Bank Limited"'s commitment is changed by another process
  When a document is saved against "Axis Bank Limited"'s commitment as it was first loaded
  Then the document is saved and "Axis Bank Limited"'s last-updated time moved forward

# E5 — Edge case: fund ratios calculated for a commitment that changed during the calculation
Scenario: Fund ratios calculated for a commitment that changed during the calculation
  When fund ratios are calculated for "Axis Bank Limited"'s commitment while it is changed by another process
  Then the ratio calculation completed without an error

# E6 — Edge case: Investing Entity statement saved to a commitment that changed during generation
Scenario: Investing Entity statement saved to a commitment that changed during generation
  Given the fund has a "Investor Statement Template" template "ILPA NAV" from "Investor Statement Template.docx"
  When the Investing Entity statement "ILPA NAV" is generated from "Axis Bank Limited"'s commitment while it is changed by another process
  Then the generation reported no errors
  And "Axis Bank Limited"'s commitment's Investor Statements folder has the "ILPA NAV" statement
