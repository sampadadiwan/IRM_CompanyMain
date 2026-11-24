Feature: Auto-assigned folio IDs
  A fund can assign folio IDs to new commitments automatically (Fund features: auto_folio_id).
  It is set per fund: funds without the switch keep hand-entered folio IDs.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is an existing investor "" with "1" users
  Given there is an existing investor "" with "1" users

Scenario: Commitments saved without a folio ID are numbered from the default prefix
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  Given there are capital commitments of "folio_id=;fund_close=First Close" from each investor
  Then the fund's folio IDs should be "F-0001,F-0002"

Scenario: Numbering continues after the highest folio ID with the fund's prefix
  Given there is a fund "name=SAAS Fund" for the entity
  Given the investors are added to the fund
  Given there is a capital commitment of "folio_id=SF-0007;fund_close=First Close" for the last investor
  Given the fund auto-assigns folio IDs with prefix "SF-"
  Given there is a capital commitment of "folio_id=;fund_close=First Close" for the last investor
  Then the last capital commitment's folio ID should be "SF-0008"

Scenario: A folio ID typed on an auto-assign fund is kept
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  Given there is a capital commitment of "folio_id=LEGACY-12;fund_close=First Close" for the last investor
  Then the last capital commitment's folio ID should be "LEGACY-12"

Scenario: A fund without the switch still needs a folio ID
  Given there is a fund "name=SAAS Fund" for the entity
  Given the investors are added to the fund
  When a capital commitment without a folio ID is created for the last investor
  Then the commitment is refused with "Folio can't be blank"

Scenario: The other funds of the entity are unaffected
  Given there is a fund "name=Auto Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given there is a fund "name=Manual Fund" for the entity
  Given the investors are added to the fund
  When a capital commitment without a folio ID is created for the last investor
  Then the commitment is refused with "Folio can't be blank"

Scenario: A commitment import row with a blank Folio No gets the next folio ID
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When a commitment import row with a blank Folio No is saved for the last investor
  Then the last capital commitment's folio ID should be "F-0001"

Scenario: An Update Only import row must name its folio
  Given there is a fund "name=SAAS Fund" for the entity
  Given the fund auto-assigns folio IDs with prefix ""
  Given the investors are added to the fund
  When a commitment import row with a blank Folio No and Update Only "Yes" is saved for the last investor
  Then the folio import row is rejected with "Folio No is required for Update Only rows"

Scenario: The fund form can switch auto-assign on
  Given there is a fund "name=SAAS Fund" for the entity
  Then the fund form accepts the "auto_folio_id" switch
