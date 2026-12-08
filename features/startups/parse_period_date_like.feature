@startups
Feature: KPI Period Parsing — is a string date-like
  As a developer
  I want the parse_period method to correctly interpret various period strings
  So that KPI data can be accurately associated with the correct date.


  Scenario Outline: Check if string is date-like
    Given the string "<input>"
    When I check if it is date-like "en"
    Then the result should be <expected>
    When I check if it is date-like "en-US"
    Then the result should be <expected>

    Examples:
      | Q1FY21           | true     |
      | Q1 FY21          | true     |
      | Q1 2021          | true     |
      | Q1 CY21          | true     |
      | Q1 21            | true     |
      | Jan-Mar 2021     | true     |
      | JFM 2021         | true     |
      | Q2FY22           | true     |
      | Q2 FY22          | true     |
      | Q2 CY22          | true     |
      | Q2 2022          | true     |
      | Apr-Jun 2022     | true     |
      | AMJ 2022         | true     |
      | Q3 2021          | true     |
      | Q3 CY21          | true     |
      | Q3 FY2021        | true     |
      | Q3 FY21          | true     |
      | JAS 2023         | true     |
      | jas 2023         | true     |
      | JAS2023         | true     |
      | jas2023         | true     |
      | Oct-Dec 2020     | true     |
      | OND 2020         | true     |
      | Jan 21          | true     |
      | January 2021    | true     |
      | Feb 2022        | true     |
      | February 22     | true     |
      | Sept 2020       | true     |
      | September 20    | true     |
      | Dec 1999        | true     |
      | December 99     | true     |
      | 01-11-2023      | true     |
      | 03-11-2022      | true     |
      | CY2021          | true     |
      | CY21            | true     |
      | FY2021          | true     |
      | FY2020-21       | true     |
      | FY21            | true     |
      | FY 20-21        | true     |
      | CY2020          | true     |
      | CY20            | true     |
      | FY2020          | true     |
      | FY20            | true     |
      | FY99            | true     |
      | CY1999          | true     |
      |  Q1 FY21           | true     |  # leading space
      | Q1   FY21          | true     |  # multiple internal spaces
      | Q1 FY 21           | true     |  # space on both sides of FY
      | Q1FY21             | true     |  # no space
      | Q1 2021            | true     |
      | Q1   2021          | true     |
      | Q1CY21             | true     |
      | Q1 CY21            | true     |
      | Jan  21            | true     |
      |  January  2021     | true     |
      | February22         | true     |
      | February   22      | true     |
      | Sept2020           | true     |
      | September  20      | true     |
      |  Dec 1999          | true     |
      | December99         | true     |
      | 01 - 11 - 2023     | true     |  # with spaces around dashes
      | 03-11-2022         | true     |
      | FY 2020 - 21       | true     |
      | FY2020-21          | true     |
      | FY  21             | true     |
      | CY  2020           | true     |
      | CY2020             | true     |
