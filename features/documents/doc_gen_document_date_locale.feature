# DocumentGeneratorBase#document_date: the dates printed in a generated document follow the site's default
# locale - "December 29, 2026" on the US site, "29 December 2026" elsewhere
@documents @doc_gen @site_locale
Feature: Date format of generated documents

  Background:
    Given Im logged in as a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
    And the user has role "company_admin"
    And there is a fund "name=Horizon Growth Fund II" for the entity
    And the fund has a commitment from "Farah Ali" whose KYC is "verified"

  Scenario Outline: An investor statement prints today and its period in the site's format
    Given the site's default locale is "<locale>"
    And the fund has a "Investor Statement Template" template "Date Page" showing the fields "date, format_start_date, format_end_date"
    When I generate the statement "Date Page" for 2020-01-01 to 2020-12-31 from "Farah Ali"'s commitment page
    Then "Farah Ali"'s generated document is dated today as "<format>"
    And the generated document shows "format_start_date: <start>"
    And the generated document shows "format_end_date: <end>"

    Examples:
      | locale | format     | start           | end               |
      | en-US  | %B %-d, %Y | January 1, 2020 | December 31, 2020 |
      | en     | %d %B %Y   | 01 January 2020 | 31 December 2020  |

  Scenario Outline: A commitment agreement prints today in the site's format
    Given the site's default locale is "<locale>"
    And the fund has a "Commitment Template" template "Date Page" showing the fields "date"
    When I click Generate All Documents on "Farah Ali"'s commitment
    Then "Farah Ali"'s generated document is dated today as "<format>"

    Examples:
      | locale | format     |
      | en-US  | %B %-d, %Y |
      | en     | %d %B %Y   |
