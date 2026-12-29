@documents
Feature: Address fields in investor documents
  A commitment agreement, an investor statement and a KYC document can show the KYC's addresses with each word
  capitalised and the hyphens kept, using address_format_address and address_format_corr_address. The KYC itself keeps the
  text it was given.

Background:
  Given Im logged in as a user "" for an entity "entity_type=Investment Fund"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is a fund "name=Test fund" for the entity
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  And the KYC addresses are "SURESH CHANDRA, 12 MG ROAD, PALI - 306116" and "JEAN-PAUL NAGAR, C/O RAMESH, JAIPUR - 302001"

Scenario: H1 A commitment agreement shows the addresses with each word capitalised
  Given the fund has a template "Address Page" showing the fields "investor_kyc.address_format_address, investor_kyc.address_format_corr_address"
  When the commitment document is generated from the template "Address Page"
  Then the generated document shows "investor_kyc.address_format_address: Suresh Chandra, 12 Mg Road, Pali - 306116"
  And the generated document shows "investor_kyc.address_format_corr_address: Jean-Paul Nagar, C/O Ramesh, Jaipur - 302001"
  And the KYC addresses are still "SURESH CHANDRA, 12 MG ROAD, PALI - 306116" and "JEAN-PAUL NAGAR, C/O RAMESH, JAIPUR - 302001"

Scenario Outline: <id> A <document> shows the addresses with each word capitalised
  Given the fund has a template "Address Page" showing the fields "investor_kyc.address_format_address, investor_kyc.address_format_corr_address"
  When the <document> is generated from the template "Address Page" for "2026-07-01" to "2026-09-30"
  Then the generated document shows "investor_kyc.address_format_address: Suresh Chandra, 12 Mg Road, Pali - 306116"
  And the generated document shows "investor_kyc.address_format_corr_address: Jean-Paul Nagar, C/O Ramesh, Jaipur - 302001"
  And the KYC addresses are still "SURESH CHANDRA, 12 MG ROAD, PALI - 306116" and "JEAN-PAUL NAGAR, C/O RAMESH, JAIPUR - 302001"

  Examples:
    | id | document           |
    | H2 | investor statement |
    | H3 | KYC document       |

Scenario: E1 A KYC with no correspondence address shows it blank
  Given the KYC has no correspondence address
  And the fund has a template "Address Page" showing the fields "investor_kyc.address_format_address, investor_kyc.address_format_corr_address"
  When the commitment document is generated from the template "Address Page"
  Then the generated document shows "investor_kyc.address_format_address: Suresh Chandra, 12 Mg Road, Pali - 306116"
  And the generated document shows "investor_kyc.address_format_corr_address:"
