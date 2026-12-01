Feature: Commitment template resolver — the same templates from a few queries
  Notice generation (call notices, distribution notices, statements) and the evergreen dealing date page
  ask CapitalCommitment#templates once per commitment, ~4 queries each. CommitmentTemplateResolver answers
  for every commitment of a fund from a few queries; it must return exactly what #templates returns,
  override rules included (see app/packs/funds/capital_commitments/services/commitment_template_resolver.rb).

  Background:
    Given Im logged in as a user "" for an entity "entity_type=Investment Fund;enable_funds=true;currency=INR"
    And the user has role "company_admin"
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is an existing investor "" with "1" users
    And there is a fund "name=Alpha Fund I" for the entity
    And the investors are added to the fund
    And there are capital commitments of "orig_folio_committed_amount_cents=100000000" from each investor
    And the fund and its commitments have template documents for the resolver check

  # TR1 — Happy path + edge cases: commitment 1 overrides one fund template by name, commitment 2 none,
  # commitment 3 overrides with two same-named rows (highest id wins), commitment 4 has a template whose
  # name is not a fund template (ignored); the fund side then includes a tagged non-template and drops a
  # NULL-named one
  Scenario: Each commitment gets the same call templates from the resolver as from #templates
    Then the template resolver returns the same templates as each commitment for "Call Template"
    And the template resolver gives commitment 1 its own "Notice A" template

  # TR2 — Edge case: a list of tags (statements ask for SOA + Investor Statement templates)
  Scenario: A list of tags resolves the same
    Then the template resolver returns the same templates as each commitment for "SOA Template, Investor Statement Template"

  # TR3 — Edge case: name: given - an overriding commitment then gets no fund templates
  Scenario: Narrowed by name resolves the same
    Then the template resolver returns the same templates as each commitment for "Call Template" with name "Notice A"
    And the template resolver returns the same templates as each commitment for "Call Template" with name "Notice B"

  # TR4 — Edge case: id: given - narrows the fund templates but not the overriding commitment's fund side
  Scenario: Narrowed by id resolves the same
    Then the template resolver returns the same templates as each commitment for "Call Template" with the id of fund template "Notice B"

  # TR5 — Edge case: a tag the fund has no template for gives nothing, as #templates does
  Scenario: A tag with no fund template resolves to nothing
    Then the template resolver returns the same templates as each commitment for "Distribution Template"
