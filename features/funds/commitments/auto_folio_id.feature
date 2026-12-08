@funds
Feature: Auto-assigned folio IDs
  A fund can assign folio IDs to new commitments automatically (Fund features: auto_folio_id).
  It is set per fund: funds without the switch keep hand-entered folio IDs.
  Every user action below runs end to end in the browser — the fund settings form, the New Commitment
  form and the import upload page — so client-side behaviour (the commitment form's client-side
  validations) is exercised along with the server.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users

Scenario: The fund settings form switches auto-assign on with a prefix
  Given there is a fund "name=SAAS Fund" for the entity
  When I switch on auto-assign folio IDs with prefix "SF-" on the fund form
  Then the fund should auto-assign folio IDs with prefix "SF-"

# Edge case: the staging bug — the form's client-side validations refused a blank Folio Id in the
# browser ("can't be blank"), so the save never reached the server that assigns the folio ID.
Scenario: Commitments saved from the form without a folio ID are numbered from the default prefix
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When I open the New Commitment form for the fund
  Then the Folio Id field should say it is assigned automatically as "F-0001"
  When I save a commitment for the first investor on the form with folio ID ""
  When I save a commitment for the last investor on the form with folio ID ""
  Then the fund's folio IDs should be "F-0001,F-0002"

Scenario: Numbering continues after the highest folio ID with the fund's prefix
  Given there is a fund "name=SAAS Fund" for the entity
  Given the investors are added to the fund
  Given there is a capital commitment of "folio_id=SF-0007;fund_close=First Close" for the last investor
  Given the fund auto-assigns folio IDs with prefix "SF-"
  When I save a commitment for the first investor on the form with folio ID ""
  Then the last capital commitment's folio ID should be "SF-0008"

Scenario: A folio ID typed on an auto-assign fund is kept
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When I save a commitment for the last investor on the form with folio ID "LEGACY-12"
  Then the last capital commitment's folio ID should be "LEGACY-12"

Scenario: A fund without the switch still needs a folio ID
  Given there is a fund "name=SAAS Fund" for the entity
  Given the investors are added to the fund
  When I try to save a commitment for the last investor on the form without a folio ID
  Then the form should refuse the blank Folio Id and save nothing

Scenario: The other funds of the entity are unaffected
  Given there is a fund "name=Auto Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given there is a fund "name=Manual Fund" for the entity
  Given the investors are added to the fund
  When I try to save a commitment for the last investor on the form without a folio ID
  Then the form should refuse the blank Folio Id and save nothing

Scenario: A commitment import row with a blank Folio No gets the next folio ID
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When I upload a commitments file for the last investor with Folio No "" and Update Only "No"
  Then the upload should succeed with 1 row
  Then the last capital commitment's folio ID should be "F-0001"

Scenario: An Update Only import row must name its folio
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When I upload a commitments file for the last investor with Folio No "" and Update Only "Yes"
  Then the commitments upload should fail its row with "Folio No is required for Update Only rows"
  Then There should be "0" capital commitments created
