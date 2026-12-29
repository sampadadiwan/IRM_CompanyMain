@ckyc-http @kyc
Feature: The CKYC / KRA data form, as the user sees it

  The form behind Re-fetch, Edit and New CKYC / KRA Data: what it asks for per KYC type, where it explains saving,
  and what its button says.
  Rules and worked examples: openspec/changes/ckyc-data-form-fixes/design.md

  Background:
    Given an entity with a fund and an investor exists

  # H3 — the individual's CKYC form has no banner, the OTP button, and the explanation in the icon
  @ckyc
  Scenario: The individual's CKYC form explains saving in an icon beside the button
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has CKYC data with mobile "9820012345"
    When I open the data form of the KYC's CKYC data
    Then the data form shows no information banner
    And the data form button reads "Save & send OTP"
    And the icon beside the button says "Saving fetches the CKYC record again (a new OTP is sent to the mobile). Changing the PAN or mobile clears the data fetched earlier."

  # H4 — the KRA form too, with its button unchanged
  @ckyc @kra
  Scenario: The KRA form explains saving in an icon beside the button
    Given CKYC and KRA are enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has KRA data
    When I open the data form of the KYC's KRA data
    Then the data form shows no information banner
    And the data form button reads "Fetch KRA data"
    And the icon beside the button says "Saving fetches the KRA record again. Changing the PAN or date of birth clears the data fetched earlier."

  # H5 — Re-fetch on a company whose date was refused opens a form with the date, not the mobile
  @ckyc
  Scenario: Re-fetch after a wrong date asks for the date of incorporation
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And CERSAI's CKYC company download answers "Download failed. Auth Factor does not match that registered in the KYC record"
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    When I open the CKYC step of that KYC
    Then I should see the message "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F."
    When I click on "Re-fetch CKYC Data"
    Then the data form asks for "Date of incorporation" and no mobile
    And the date on the data form is "1987-03-14"
    And the data form button reads "Save & fetch CKYC"
    And the data form has no "Save & send OTP" button
    And the icon beside the button says "Saving fetches the CKYC record again, checked against the date of incorporation (no OTP is sent). Changing the PAN or date of incorporation clears the data fetched earlier."

  # H6 — New CKYC Data for a company starts with the KYC's date
  @ckyc
  Scenario: New CKYC data for a company is asked with the KYC's date of incorporation
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And CERSAI answers the company download with the record "Kumar Traders Pvt Ltd"
    When I open New CKYC Data for the KYC
    Then the data form asks for "Date of incorporation" and no mobile
    And the date on the data form is "1987-03-24"
    When I fill in kyc data "PAN" with "AAACK1234F"
    And I click the "Save & fetch CKYC" button
    Then I should see the message "CKYC Data found for PAN: AAACK1234F"
    And CERSAI was asked for the company record "INHELN17011111" with the date of incorporation "24-03-1987"

  # E7 — the review page's Re-fetch names the fields of the company form
  @ckyc
  Scenario: The review page's Re-fetch tooltip names the date of incorporation
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    And the KYC has CKYC data with no record
    When I open the review page of the KYC's CKYC and KRA data
    Then the Re-fetch CKYC Data button says "Check the PAN and date of incorporation and fetch CKYC again"

  # X8 — a cleared date is refused before anything is saved or sent
  @ckyc
  Scenario: A company's CKYC form submitted without its date is refused
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    And the KYC has CKYC data with no record
    When the data form is submitted with the date empty
    Then I should see the message "Date of incorporation is required: CKYC checks it against the company's record."
    And the CKYC data's date is still "1987-03-14"
    And CERSAI was not called

  # X9 — a date CKYC refuses brings the user back to the same form
  @ckyc
  Scenario: A date CKYC refuses again leaves the user on the form
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And CERSAI's CKYC company download answers "Download failed. Auth Factor does not match that registered in the KYC record"
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    And the KYC has CKYC data with no record
    When I open the data form of the KYC's CKYC data
    And I set the date on the data form to "1987-03-25"
    And I click the "Save & fetch CKYC" button
    Then I should see the message "The date of incorporation doesn't match CKYC's record for PAN AAACK1234F. Check it against the company's documents, correct it and try again."
    And the data form asks for "Date of incorporation" and no mobile
    And CERSAI was asked for the company download with the date of incorporation "25-03-1987"
