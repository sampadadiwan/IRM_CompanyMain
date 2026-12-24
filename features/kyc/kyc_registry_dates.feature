@kyc
Feature: When the investor's record was last updated and created at CKYC and KRA
  A fetched CKYC or KRA record keeps the registry's own "last updated" and "created" dates, from the same fetch,
  and the KYC Data page shows each one on its own row, or "Not available".
  Worked examples: openspec/changes/archive/2026-12-24-kyc-registry-last-updated/design.md#worked-examples

  # H1 — Happy path: KRA's last-modified and created dates are kept and shown; its later status date is not used
  @kra-http @rack_test
  Scenario: H1 A modified KRA record shows when it was last updated and created
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00;APP_STATUSDT=16-10-2026 12:40:00"
    When I open the KRA step for the KYC
    Then the KRA record was last updated on "2025-11-01" and created on "2008-02-14"
    When I open the KRA data page
    Then the record page shows last updated "2025-11-01" and created "2008-02-14"

  # E1 — Edge case: a KRA record never modified has no last-updated date; the created date is not put in its place
  @kra-http @rack_test
  Scenario: E1 A KRA record never modified shows Not available for last updated
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "007"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=21-03-2016 08:38:08;APP_MODDT="
    When I open the KRA step for the KYC
    Then the KRA record was last updated on "" and created on "2016-03-21"
    When I open the KRA data page
    Then the record page shows last updated "Not available" and created "2016-03-21"

  # E3 — Edge case: a KRA answer shown again inside its reuse window keeps its dates, without asking CVL again
  @kra-http @rack_test
  Scenario: E3 A reused KRA answer keeps its dates
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    And I open the KRA step for the KYC
    Then CVL was asked for 1 record
    And the KRA record was last updated on "2025-11-01" and created on "2008-02-14"

  # E4 — Edge case: correcting the PAN drops the record and its dates
  @kra-http @rack_test
  Scenario: E4 A corrected PAN clears the dates
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    And the KRA lookup's PAN is changed to "ABCDE1234G"
    Then the KRA record was last updated on "" and created on ""

  # E5 — Edge case: correcting the date of birth drops the record and its dates
  @kra-http @rack_test
  Scenario: E5 A corrected date of birth clears the dates
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    And the KRA lookup's date of birth is changed to "17/08/1985"
    Then the KRA record was last updated on "" and created on ""

  # E6 — Edge case: a re-fetch after the investor updated their record at KRA shows the newer date
  @kra-http @rack_test
  Scenario: E6 A re-fetch picks up a newer last-updated date
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=05-12-2026 10:00:00"
    And KRA is looked up again, ignoring the reuse window
    Then the KRA record was last updated on "2026-12-05" and created on "2008-02-14"

  # E7 — Edge case: KRA's placeholder dates mean no date
  @kra-http @rack_test
  Scenario: E7 KRA's placeholder dates are treated as no date
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "007"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=01-01-1900 00:00:00;APP_MODDT=00-00-0000 00:00:00"
    When I open the KRA step for the KYC
    Then the KRA record was last updated on "" and created on ""

  # E8 — Edge case: KRA's dates written with "/" are read the same as with "-"
  @kra-http @rack_test
  Scenario: E8 KRA dates with slashes are read
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "007"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14/02/2008 00:00:00;APP_MODDT=16/10/2026 12:40:00"
    When I open the KRA step for the KYC
    Then the KRA record was last updated on "2026-10-16" and created on "2008-02-14"

  # X1 — Error case: a KRA record that is not Validated is recorded as failed, so none of its dates are kept
  @kra-http @rack_test
  Scenario: X1 A KRA record that is not validated keeps no dates
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds a record that is not validated, with status "103"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    Then the KRA lookup's status is not "Success"
    And the KRA record was last updated on "" and created on ""
    When I open the KRA data page
    Then the record page shows last updated "Not available" and created "Not available"

  # X2 — Error case: a re-fetch the fund's KRA account refuses replaces the record; no date comes from the earlier fetch
  @kra-http @rack_test
  Scenario: X2 A refused KRA re-fetch clears the dates of the earlier record
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=01-11-2025 08:10:00"
    When I open the KRA step for the KYC
    And CVL refuses the fetch with "WEBERR-013"
    And KRA is looked up again, ignoring the reuse window
    Then the KRA lookup's status is not "Success"
    And the KRA record was last updated on "" and created on ""

  # X4 — Error case: an impossible date is treated as no date and the lookup still succeeds
  @kra-http @rack_test
  Scenario: X4 An unreadable KRA date is no date
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "007"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=31-02-2025 00:00:00"
    When I open the KRA step for the KYC
    Then the KRA lookup's status is "Success"
    And the KRA record was last updated on "" and created on "2008-02-14"

  # H2 — Happy path: CKYC's Last Updated on and KYC date of the one record found are kept with the download
  @ckyc-http
  Scenario: H2 A downloaded CKYC record keeps its search's dates
    Given a fund with CKYC and a KYC with PAN "ABCDE1234F"
    And CERSAI's search finds "INHELN17011111" created "19-01-2017" and last updated "07-06-2022"
    When the CKYC record of the KYC is downloaded
    Then the CKYC record was last updated on "2022-06-07" and created on "2017-01-19"

  # E2 — Edge case: with several CKYC records, the dates are those of the record the user picked
  @ckyc-http
  Scenario: E2 The picked CKYC record's dates are kept
    Given a fund with CKYC and a KYC with PAN "ABCDE1234F"
    And CERSAI's search finds "INHELN17011111" created "19-01-2017" and last updated "07-06-2022" and "INHELN22222222" created "03-01-2020" and last updated "02-01-2021"
    When the CKYC record "INHELN22222222" of the KYC is picked and downloaded
    Then the CKYC record was last updated on "2021-01-02" and created on "2020-01-03"

  # E16 — Edge case: a later CKYC download that fails leaves the earlier record and its dates in place
  @ckyc-http
  Scenario: E16 A failed CKYC re-download keeps the earlier dates
    Given a fund with CKYC and a KYC with PAN "ABCDE1234F"
    And CERSAI's search finds "INHELN17011111" created "19-01-2017" and last updated "07-06-2022"
    When the CKYC record of the KYC is downloaded
    And CERSAI's search finds "INHELN17011111" created "19-01-2017" and last updated "09-09-2024"
    And CERSAI refuses the next download
    And the CKYC record of the KYC is downloaded again
    Then the CKYC download failed
    And the CKYC record was last updated on "2022-06-07" and created on "2017-01-19"

  # X3 — Error case: a CKYC 2.0 record is not read for dates (CKYC 2.0 is not live)
  Scenario: X3 A CKYC 2.0 record gets no dates
    Given a fund with CKYC and a KYC with PAN "ABCDE1234F"
    When a CKYC 2.0 record is saved for the KYC with a logged search dated "07-06-2022"
    Then the CKYC record was last updated on "" and created on ""

  # H4 — Happy path: the backfill script gives a KRA record fetched before the release its dates, touching nothing else
  @kra-http @rack_test
  Scenario: H4 The backfill fills the dates of an older KRA record
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=18-09-2024 19:03:51"
    And I open the KRA step for the KYC
    And the KRA record was fetched before the release, so it has no dates
    When the registry dates backfill is run as a dry run
    Then the registry dates backfill reports "kra: seen=1 would_change=1 changed=0"
    And the KRA record was last updated on "" and created on ""
    When the registry dates backfill is run for real
    Then the registry dates backfill reports "kra: seen=1 would_change=1 changed=1 failed=0"
    And the KRA record was last updated on "2024-09-18" and created on "2008-02-14"
    And the KRA record's status, answer and last change are as they were

  # E17 — Edge case: running the backfill a second time changes nothing
  @kra-http @rack_test
  Scenario: E17 The backfill run twice changes nothing the second time
    Given a fund with a tested KRA connection and a KYC with PAN "ABCDE1234F" born on "16/08/1985"
    And CVL holds the record with status "107"
    And CVL's inquiry gives the record dates "APP_ENTRYDT=14-02-2008 00:00:00;APP_MODDT=18-09-2024 19:03:51"
    And I open the KRA step for the KYC
    And the KRA record was fetched before the release, so it has no dates
    And the registry dates backfill is run for real
    When the registry dates backfill is run as a dry run
    Then the registry dates backfill reports "kra: seen=1 would_change=0"
