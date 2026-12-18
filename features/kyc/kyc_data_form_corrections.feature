@ckyc-http @kyc
Feature: What a correction on the CKYC / KRA data form does to the KYC

  A corrected date is the KYC's date, like a corrected PAN, so the next lookup keeps it. A verified KYC keeps its PAN and
  date of birth / incorporation, on the data form and on the lookup form.
  Rules and worked examples: openspec/changes/ckyc-data-form-fixes/design.md

  Background:
    Given an entity with a fund and an investor exists

  # H1 — the company's date corrected on the form is saved on the KYC and CKYC is asked with it
  @ckyc
  Scenario: A company's corrected date of incorporation is saved on the KYC
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    And the KYC has CKYC data with no record
    And CERSAI accepts only the date of incorporation "24-03-1987"
    When I open the data form of the KYC's CKYC data
    And I set the date on the data form to "1987-03-24"
    And I click the "Save & fetch CKYC" button
    Then I should see the message "CKYC Data found for PAN: AAACK1234F"
    And the KYC's date of incorporation is "24/03/1987"
    And CERSAI was asked for the company download with the date of incorporation "24-03-1987"

  # H2 — a KRA date of birth corrected on the form is saved on the KYC and KRA is asked with it
  @kra
  Scenario: A corrected date of birth for KRA is saved on the KYC
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC has KRA data
    And KRA returns the found record only for date of birth "16/08/1985"
    When I open the data form of the KYC's KRA data
    And I set the date on the data form to "1985-08-16"
    And I click the "Fetch KRA data" button
    Then the KYC's date of birth is "16/08/1985"
    And the KRA request date of birth is "16/08/1985"

  # E1 — the next lookup keeps the correction instead of copying the old date back
  @ckyc
  Scenario: The next CKYC lookup of the company keeps the corrected date
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "14/03/1987"
    And the KYC has CKYC data with no record
    And CERSAI accepts only the date of incorporation "24-03-1987"
    When I open the data form of the KYC's CKYC data
    And I set the date on the data form to "1987-03-24"
    And I click the "Save & fetch CKYC" button
    Then I should see the message "CKYC Data found for PAN: AAACK1234F"
    When I open the CKYC step of that KYC
    Then the CKYC data status is "Success"
    And the CKYC data's date is still "1987-03-24"
    And CERSAI was asked for the company download with the date of incorporation "24-03-1987"

  # E2 — data for another PAN of the KYC: its own date changes, the KYC's does not
  @kra
  Scenario: A date changed on data for another PAN leaves the KYC's date alone
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC has KRA data for the PAN "ABCDE1234X"
    And KRA answers that the record is not found
    When I open the data form of the KRA data for the PAN "ABCDE1234X"
    And I set the date on the data form to "1985-08-16"
    And I click the "Fetch KRA data" button
    Then the KRA data for the PAN "ABCDE1234X" has the date "16/08/1985"
    And the KYC's date of birth is still "16/08/1958"

  # E3 — the lookup form with the PAN and date the verified KYC already holds goes on as before
  @kra
  Scenario: The lookup form with unchanged values proceeds for a verified KYC
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC is verified
    And KRA returns the found record
    When the lookup form is posted for the KYC with PAN "abcde1234f" and date "1958-08-16"
    Then the KRA registry was called 1 time
    And I should not see the text "This KYC is verified"

  # E4 — a re-fetch with nothing changed is allowed on a verified KYC
  @kra
  Scenario: A KRA re-fetch with the same PAN and date proceeds for a verified KYC
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC has KRA data
    And the KYC is verified
    And KRA returns the found record
    When I open the data form of the KYC's KRA data
    And I click the "Fetch KRA data" button
    Then the KRA registry was called 1 time
    And I should not see the text "This KYC is verified"

  # E5 — a person's mobile can still be corrected, the OTP goes to the new number
  @ckyc
  Scenario: The mobile of a verified person's CKYC data can be corrected
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has CKYC data with mobile "9820012345"
    And the KYC is verified
    And the CKYC registry has one record for the PAN
    When I open the data form of the KYC's CKYC data
    And I fill in the mobile on the data form with "9820088888"
    And I click the "Save & send OTP" button
    Then I should be on the OTP entry page
    And the CKYC data's mobile is "9820088888"
    And CERSAI was asked for 1 new OTP

  # E6 — the locked fields are read-only and say why
  @ckyc
  Scenario: A verified company's CKYC form shows its PAN and date read-only
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And the KYC has CKYC data with no record
    And the KYC is verified
    When I open the data form of the KYC's CKYC data
    Then the data form shows the PAN and the date read-only with the reason "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first."

  # X1 — a PAN change on a verified KYC is refused, nothing is saved, no OTP is sent
  @ckyc
  Scenario: A PAN change on a verified person's CKYC form is refused
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has CKYC data with mobile "9820012345"
    And the KYC is verified
    And the CKYC registry has one record for the PAN
    When the CKYC data form is submitted with the PAN "ABCPQ1234Z"
    Then I should see the message "This KYC is verified, so its PAN can't be changed. The KYC has to be marked unverified first."
    And the KYC's PAN is still "ABCDE1234F"
    And CERSAI was asked for 0 new OTPs

  # X2 — a date change on a verified company is refused and keeps the downloaded record
  @ckyc
  Scenario: A date of incorporation change on a verified company's CKYC form is refused
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And the KYC has a downloaded CKYC record
    And the KYC is verified
    When the CKYC data form is submitted with the date "1987-03-25"
    Then I should see the message "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first."
    And the KYC's date of incorporation is "24/03/1987"
    And the CKYC data's date is still "1987-03-24"
    And the CKYC data still holds its downloaded record
    And CERSAI was not called

  # X3 — a date of birth change on a verified KYC is refused on the KRA form
  @kra
  Scenario: A date of birth change on a verified person's KRA form is refused
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC has KRA data
    And the KYC is verified
    And KRA returns the found record
    When the KRA data form is submitted with the date "1958-08-17"
    Then I should see the message "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first."
    And the KYC's date of birth is still "16/08/1958"
    And the KRA registry was called 0 times

  # X4 — New CKYC Data with another date is refused for a verified company
  @ckyc
  Scenario: New CKYC data with a different date is refused for a verified company
    Given CKYC is enabled for the entity with a valid FI code
    And CERSAI's CKYC service is faked
    And the investor has a company KYC "Kumar Traders Pvt Ltd" with PAN "AAACK1234F" incorporated on "24/03/1987"
    And the KYC is verified
    When I open New CKYC Data for the KYC
    And I fill in kyc data "PAN" with "AAACK1234F"
    And I set the date on the data form to "1987-03-25"
    And I click the "Save & fetch CKYC" button
    Then I should see the message "This KYC is verified, so its PAN and date of incorporation can't be changed. The KYC has to be marked unverified first."
    And the KYC has no CKYC data
    And CERSAI was not called

  # X5 — the rule is the same for the investor on their own KYC
  @ckyc @investor
  Scenario: The investor can't change the PAN of their own verified KYC either
    Given CKYC is enabled for the entity with a valid FI code
    And the investor has a verified user with KYC permissions
    And the investor has an unverified KYC with PAN "ABCDE1234F"
    And the KYC has CKYC data with mobile "9820012345"
    And the KYC is verified
    And the CKYC registry has one record for the PAN
    And the signed-in user is the investor
    When the CKYC data form is submitted with the PAN "ABCPQ1234Z"
    Then I should see the message "This KYC is verified, so its PAN can't be changed. The KYC has to be marked unverified first."
    And the KYC's PAN is still "ABCDE1234F"

  # X6 — a direct request to the lookup form with another PAN is refused before anything is saved or asked
  @kra
  Scenario: The lookup form refuses a different PAN for a verified KYC
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC is verified
    And KRA returns the found record
    When the lookup form is posted for the KYC with PAN "ABCPQ1234Z" and date "1958-08-16"
    Then I should see the message "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first."
    And the KYC's PAN is still "ABCDE1234F"
    And the KRA registry was called 0 times

  # X7 — the same for the date
  @kra
  Scenario: The lookup form refuses a different date of birth for a verified KYC
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC is verified
    And KRA returns the found record
    When the lookup form is posted for the KYC with PAN "ABCDE1234F" and date "1958-08-17"
    Then I should see the message "This KYC is verified, so its PAN and date of birth can't be changed. The KYC has to be marked unverified first."
    And the KYC's date of birth is still "16/08/1958"
    And the KRA registry was called 0 times

  # X10 — a date in the future is refused for KRA before the registry is asked
  @kra
  Scenario: A date of birth in the future is refused on the KRA form
    Given only KRA is enabled for the entity
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1958"
    And the KYC has KRA data
    And KRA returns the found record
    When the KRA data form is submitted with the date "2099-01-01"
    Then I should see the message "Date of birth can't be in the future"
    And the KYC's date of birth is still "16/08/1958"
    And the KRA registry was called 0 times
