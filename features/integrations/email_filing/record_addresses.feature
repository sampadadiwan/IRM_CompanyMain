@email_filing @integrations
Feature: Email to this record: a private address for each record
  Rules: openspec/changes/smart-email-filing/business-rules.md#4-record-addresses--phase-3

  Background:
    Given Acme Capital files its email with the name "acme"

  # H9 — Happy path: from the "+" menu to the Emails tab
  Scenario: H9 Ravi gets the KYC's address from the + menu and Meera's email lands on the KYC
    When Ravi picks "Email to this record" in the + menu of "KYC Meera Shah"
    Then the popup shows the address of "KYC Meera Shah"
    When "meera@shah.in" emails the address of "KYC Meera Shah" about "My signed form"
    Then the email is filed on "KYC Meera Shah" with its file
    And the Emails tab of "KYC Meera Shah" lists "My signed form"

  # E18 — Edge case: every record type works the same way
  Scenario Outline: E18 The menu, the address and the Emails tab of <record>
    When Ravi picks "Email to this record" in the + menu of "<record>"
    Then the popup shows the address of "<record>"
    When "meera@shah.in" emails the address of "<record>" about "A note"
    Then the email is filed on "<record>" with its file
    And the Emails tab of "<record>" lists "A note"

    Examples:
      | record                   |
      | Meera Shah               |
      | commitment of Meera Shah |
      | Fund I                   |

  # E19 — Edge case: one email to two records
  Scenario: E19 An email to two addresses is filed on both
    When "meera@shah.in" emails the addresses of "KYC Meera Shah" and "commitment of Meera Shah" about "Both"
    Then the email "Both" is on "KYC Meera Shah" and on "commitment of Meera Shah"

  # E20 — Edge case: a replaced address stops filing
  Scenario: E20 Ravi gets a new address and the old one waits
    When Ravi picks "Email to this record" in the + menu of "KYC Meera Shah"
    And they replace the address of "KYC Meera Shah"
    Then the popup shows a new address for "KYC Meera Shah"
    When "meera@shah.in" emails the old address about "To the old one"
    Then the email waits because "old_address", suggesting "KYC Meera Shah"

  # E21 — Edge case: an address that can be guessed
  Scenario: E21 An old-style address waits
    When "meera@shah.in" emails the old-style address of "KYC Meera Shah" about "Old style"
    Then the email waits because "old_address", suggesting "KYC Meera Shah"

  # E22 — Edge case: the investor sees none of it
  Scenario: E22 Meera sees no menu item, tab or filed files on her own KYC
    When "ravi@acmecap.com" emails the address of "KYC Meera Shah" about "Internal note"
    And Meera opens the page of "KYC Meera Shah"
    Then they see no email address, Emails tab or filed file

  # E27 — Edge case: filing is not switched on for the site
  Scenario: E27 The menu item is greyed out and says why
    Given incoming email is not verified on this site
    When Ravi opens the + menu of "Meera Shah"
    Then "Email to this record" is greyed out with "Automatic filing is not switched on for this site yet"

  # X9 — Error case: another firm asks for the address directly
  Scenario: X9 Brian is refused the address
    When Brian asks for the address of "KYC Meera Shah" directly
    Then they are refused and no address was made
