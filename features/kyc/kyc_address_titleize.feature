@kyc
Feature: KYC addresses in title case, and the verification badges stay inside the page
  Addresses that come in as capitals are written in title case when the KYC is saved, and a backfill document does the
  same for earlier KYCs. A long verification message wraps inside its badge instead of running off the page.

  Background:
    Given an entity with a fund and an investor exists
    And the investor has an unverified KYC with PAN "ABCDE1234F" born on "16/08/1985"

  # A1 — Happy path: capitals become title case on save
  Scenario: A1 Both addresses are title-cased on save
    When the KYC is saved with address "12 MG ROAD, ANDHERI EAST, MUMBAI 400069" and correspondence address "FLAT 4B, 2ND FLOOR, SHANTI NIVAS"
    Then the KYC address is "12 Mg Road, Andheri East, Mumbai 400069"
    And the KYC correspondence address is "Flat 4B, 2nd Floor, Shanti Nivas"

  # A2 — Edge case: capitals mixed with normal words — only the capitals change
  Scenario: A2 Words that already have lower case are left alone
    When the KYC is saved with address "SURESH CHANDRA JAYANTILAL 89, SUBASH ROAD FALNA Falna, Opp Sankeshwar Darshan Building, Pali - 306116, Pali, Rajasthan, India" and correspondence address ""
    Then the KYC address is "Suresh Chandra Jayantilal 89, Subash Road Falna Falna, Opp Sankeshwar Darshan Building, Pali - 306116, Pali, Rajasthan, India"

  # A2b — Edge case: C/O, state codes and flat numbers keep their capitals
  Scenario: A2b Acronyms and flat numbers keep their capitals
    When the KYC is saved with address "C/O RAO, FLAT 4B, LUCKNOW, UP 226001" and correspondence address "c/o rao, nagpur"
    Then the KYC address is "C/O Rao, Flat 4B, Lucknow, UP 226001"
    And the KYC correspondence address is "C/O Rao, Nagpur"

  # A2c — Edge case: any state code and the country code keep their capitals; English words do not
  Scenario: A2c State and country codes keep their capitals
    When the KYC is saved with address "BERA NAVODA, JAITARAN - 306302, PALI, RJ, IN" and correspondence address "NEAR TEMPLE IN VILLAGE OR TOWN, KOCHI, KL 682001"
    Then the KYC address is "Bera Navoda, Jaitaran - 306302, Pali, RJ, IN"
    And the KYC correspondence address is "Near Temple In Village Or Town, Kochi, KL 682001"

  # A2d — Edge case: short capitals in normally typed text are initials or codes, typed on purpose
  Scenario: A2d Initials in a normally typed address keep their capitals
    When the KYC is saved with address "12 MG Road, Bengaluru 560001" and correspondence address "620 Mignon Lakes, Oberbrunnerside, NJ 20000"
    Then the KYC address is "12 MG Road, Bengaluru 560001"
    And the KYC correspondence address is "620 Mignon Lakes, Oberbrunnerside, NJ 20000"

  # A2e — Edge case: US state codes in an address typed in capitals; the same letters elsewhere are words
  Scenario: A2e US state codes keep their capitals
    When the KYC is saved with address "620 MAIN STREET, NEWARK, NJ 07102" and correspondence address "CALL ME HOUSE, PORTLAND, ME, USA"
    Then the KYC address is "620 Main Street, Newark, NJ 07102"
    And the KYC correspondence address is "Call Me House, Portland, ME, Usa"

  # A3 — Edge case: lower case, a dash, an apostrophe and a blank second address
  Scenario: A3 Dashes and apostrophes survive and a blank address stays blank
    When the KYC is saved with address "b-12/a, o'neil nagar, ram's colony" and correspondence address ""
    Then the KYC address is "B-12/A, O'neil Nagar, Ram's Colony"
    And the KYC correspondence address is blank

  # A4 — Happy path: the backfill fixes earlier KYCs and is safe to run twice
  Scenario: A4 The backfill titles earlier addresses and a second run changes nothing
    Given the KYC was stored earlier with address "12 MG ROAD, ANDHERI EAST" and correspondence address "FLAT 4B, SHANTI NIVAS"
    When the address backfill script is run as a dry run
    Then the KYC address is still "12 MG ROAD, ANDHERI EAST"
    When the address backfill script is run for real
    Then the KYC address is "12 Mg Road, Andheri East"
    And the KYC correspondence address is "Flat 4B, Shanti Nivas"
    When the address backfill script is run for real
    Then the backfill reports no KYC that would change

  # A5 — Edge case: a verified KYC keeps its verified mark through the backfill
  Scenario: A5 The backfill does not unverify a KYC
    Given the KYC was stored earlier with address "12 MG ROAD" and correspondence address ""
    And the KYC is marked verified
    When the address backfill script is run for real
    Then the KYC address is "12 Mg Road"
    And the KYC still has its verified mark

  # B1 — Happy path: a long bank or PAN verification message wraps inside its badge
  Scenario: B1 Long verification messages wrap
    Given the KYC has a bank verification message "Invalid Name needs review: the bank has 'ASEEM ASIF KHAN SOMEONE VERY LONG NAME' but the KYC has 'A KHAN'"
    And the KYC has a PAN verification message "Invalid Name needs review: the registry has 'ASEEM ASIF KHAN SOMEONE VERY LONG NAME'"
    Then the bank and PAN verification badges wrap their text
