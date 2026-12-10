# A LibreOffice conversion is time-limited (DocumentGeneratorBase.run_libreoffice). Before this,
# soffice was run with no limit: LibreOffice 24.2.7.2 hung on commitment template 126711 in prod
# (Dec 2026) and held a Sidekiq thread and a CPU for hours until it was killed by hand.
# A fake `soffice` that never finishes (test/fixtures/hanging_soffice) stands in for the hang.
@doc_gen @documents
Feature: A LibreOffice conversion that never finishes is stopped and reported

Scenario Outline: A hung conversion is stopped after the limit, reported, and the next one works
  # LOT-E1 — Edge case: soffice never finishes → stopped after the limit; the error email says so
  # LOT-E3 — Edge case: soffice's child (soffice.bin in prod) is stopped too; nothing left running
  # LOT-E2 — Edge case: the next generation after a timeout gets a fresh profile and succeeds
  Given Im logged in as a user "<user>" for an entity "<entity>"
  Given the user has role "company_admin"
  Given there is an existing investor "entity_type=Family Office"
  Given there is an existing investor entity "entity_type=Investor Advisor" with employee "first_name=Advisor"
  Given there is a fund "name=Test fund" for the entity
  And another user is "<given>" fund advisor access to the fund
  And the access right has access "<crud>"
  Given the user has role "<role>"
  Given the fund has capital commitments from each investor
  And each Investor has an approved Investor Kyc
  Given the fund has "2" capital call
  Given the capital calls are approved
  Given the fund has "2" capital distribution
  Given the capital distributions are approved
  Given the fund has a template "Commitment Agreement Template2" of type "Commitment Template"
  Given LibreOffice hangs on every conversion, with a 2 second limit
  And we Generate Commitment Agreement for the first capital commitment
  Then we get the email with error "<timeout_error>"
  And no stopped LibreOffice process is left running
  Given LibreOffice works again
  Then we Generate Commitment Agreement for the first capital commitment again
  Then the "Commitment Agreement Template2" is successfully generated

  Examples:
    |user	    |entity                         |role       |given  |access | crud |timeout_error|
    |  	        |entity_type=Investment Fund  |investor   |yes   |show,edit,update,destroy     | create,read,update,destroy |LibreOffice did not finish converting|
