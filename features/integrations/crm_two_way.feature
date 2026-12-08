@integrations @notification
Feature: HubSpot and Dynamics 365 two-way read-back — edits put right, accounts gone, resend all
  CapHive owns the figures it sends; each HubSpot or Dynamics 365 sync reads them back and puts right what someone
  edited or deleted in the CRM. A matched company / account that no longer exists is unmatched with one alert.
  Resend all sends everything again. The same rules as Salesforce's (salesforce_two_way.feature).
  Worked examples: openspec/changes/crm-two-way-read-back/business-rules.md

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Alpha Capital;entity_type=Investment Fund;sub_domain=alpha"
    And the user has role "company_admin"
    And the entity has integrations switched on
    And the showcase is prepared
    And Showcase Fund I has an approved call with a remittance per LP

  # H1 — Happy path: a figure edited in the CRM is put right
  @integration_stubs @rack_test
  Scenario Outline: H1 Edited figure put right
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    And "Showcase LP 01"'s <crm> record has its called figure edited to "1"
    When a <crm> sync runs
    Then "Showcase LP 01"'s <crm> record has its called figure as in CapHive
    And the <crm> sync read the sent records back by their CapHive id
    And the newest <crm> pass is "Completed" with 1 written and detail containing "1 edited in <crm>, put right (<called>)"

    Examples:
      | crm          | called     |
      | HubSpot      | called     |
      | Dynamics 365 | cap_called |

  # H2 — Happy path: a record deleted in the CRM is recreated, linked to the LP's company / account again
  @integration_stubs @rack_test
  Scenario Outline: H2 Deleted record recreated
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    And "Showcase LP 02"'s <crm> record is deleted there
    When a <crm> sync runs
    Then "Showcase LP 02"'s <crm> record has its called figure as in CapHive
    And "Showcase LP 02"'s <crm> record is linked to its <crm> account
    And the newest <crm> pass is "Completed" with detail containing "1 deleted in <crm>, put right"

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # H3 — Happy path: nothing drifted, nothing sent
  @integration_stubs @rack_test
  Scenario Outline: H3 Nothing drifted
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    When a <crm> sync runs
    Then the <crm> sync sent no figures
    And the newest <crm> pass has no detail

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # H4 — Happy path: Resend all sends every matched record, unchanged ones too
  @integration_stubs @rack_test
  Scenario Outline: H4 Resend all
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    When I resend all figures on the <crm> connection
    Then the newest <crm> delivery is "Delivered" with 20 sent and 0 skipped

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # H5 — Happy path: an edit made in the simulator console is put right by Sync now
  @integration_stubs @rack_test
  Scenario Outline: H5 Console edit put right on Sync now
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    When I edit "Showcase LP 05"'s <crm> record's committed figure to "7" in the console
    And I note the <crm> API log
    And I click Sync now on the <crm> connection
    Then "Showcase LP 05"'s <crm> record has its committed figure as in CapHive
    And the newest <crm> pass is "Completed" with detail containing "1 edited in <crm>, put right (<committed>)"

    Examples:
      | crm          | committed     |
      | HubSpot      | committed     |
      | Dynamics 365 | cap_committed |

  # E1 — Edge case: numbers compare as numbers (HubSpot answers text, Dynamics money a decimal)
  @integration_stubs @rack_test
  Scenario Outline: E1 Numbers compare as numbers
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    And "Showcase LP 04"'s <crm> record has its committed figure stored with two decimals
    When a <crm> sync runs
    Then the <crm> sync sent no figures
    And the newest <crm> pass has no detail

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # E2 — Edge case: with the switch off, edits and deletes are only counted
  @integration_stubs @rack_test
  Scenario Outline: E2 Switch off
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    And Put right edits is switched off on the <crm> connection
    And "Showcase LP 01"'s <crm> record has its called figure edited to "1"
    And "Showcase LP 02"'s <crm> record is deleted there
    When a <crm> sync runs
    Then "Showcase LP 01"'s <crm> record has its called figure still "1"
    And "Showcase LP 02"'s <crm> record is still deleted
    And the <crm> sync sent no figures
    And the newest <crm> pass is "Completed" with 0 written and detail containing "1 edited, 1 deleted in <crm>, not corrected (off)"

    Examples:
      | crm          |
      | HubSpot      |
      | Dynamics 365 |

  # E3 — Edge case: a matched company / account deleted in the CRM is unmatched, with one alert in the CRM's word
  @integration_stubs @rack_test
  Scenario Outline: E3 Company or account gone
    Given my entity has a simulated <crm> connection
    And all showcase LPs are matched to their <crm> accounts
    And all <crm> figures were sent
    And "Showcase LP 03"'s <crm> account is deleted there
    When a <crm> sync runs
    Then "Showcase LP 03" is not matched on the <crm> connection
    And "Meera" gets 1 "accounts_gone" alert
    And an email "<subject>" was sent to Meera
    And the newest <crm> pass is "Completed" with detail containing "<detail>"
    When a <crm> sync runs
    Then "Meera" gets 1 "accounts_gone" alert
    And the newest <crm> pass has no detail

    Examples:
      | crm          | subject                                  | detail                                  |
      | HubSpot      | 1 HubSpot Company to match again         | 1 matched Company gone from HubSpot      |
      | Dynamics 365 | 1 Dynamics 365 Account to match again    | 1 matched Account gone from Dynamics 365 |

  # E4 — Edge case: a Dynamics 365 account merged into another (deactivated, not deleted) counts as gone
  @integration_stubs @rack_test
  Scenario: E4 Dynamics account merged
    Given my entity has a simulated Dynamics 365 connection
    And all showcase LPs are matched to their Dynamics 365 accounts
    And all Dynamics 365 figures were sent
    When I mark "Showcase LP 06"'s Dynamics 365 account merged in the console
    And a Dynamics 365 sync runs
    Then "Showcase LP 06" is not matched on the Dynamics 365 connection
    And "Meera" gets 1 "accounts_gone" alert
    And the newest Dynamics 365 pass is "Completed" with detail containing "1 matched Account gone from Dynamics 365"
