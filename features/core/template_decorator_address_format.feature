@core
Feature: Template decorator shows an address with each word capitalised
  address_format_<field> shows the field with each word capitalised and the hyphens kept. The stored text is not changed.

  Scenario: H1 Capitals become title case and hyphens stay
    Given a decorated address of "SURESH CHANDRA, 12 MG ROAD, PALI - 306116, JEAN-PAUL NAGAR"
    Then its address_format_address is "Suresh Chandra, 12 Mg Road, Pali - 306116, Jean-Paul Nagar"
    And the stored address is still "SURESH CHANDRA, 12 MG ROAD, PALI - 306116, JEAN-PAUL NAGAR"

  Scenario: E1 A blank address shows blank
    Given a decorated address of ""
    Then its address_format_address is ""
