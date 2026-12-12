@kyc @kyc_new_form_type
Feature: A new KYC is saved on the form it was started on, whichever screen creates it
  As a fund admin creating a KYC
  When I start it from a form's New KYC link - or from a link that names no form
  I want it saved on that form (or on its KYC type's Default form), never on an older shared "InvestorKyc" form.

  Bug (staging, entity 17, KYC 1963): with KRA on, "New KYC > Individual (Default)" opened the KRA lookup form, which
  did not carry the chosen form; the save then looked a form up by the Ruby class (InvestorKyc, not IndividualKyc)
  and put the KYC on the firm's last older shared form. Fixed in two places: the lookup form now carries the
  chosen form (_initial_form.html.erb), and a KYC saved without one gets its own type's Default form
  (InvestorKyc#setup_form_type).

  Background:
    Given an entity with a fund and an investor exists
    And the entity has an Individual KYC form type and a Non Individual KYC form type, each with its own custom field
    # Created last, so it is the "last InvestorKyc form" the old lookup picked - as form type 61 was on staging
    And the entity has an older shared KYC form type with the custom field "shared_only_field"

  # NF-H1 — Happy path: a form's own New KYC link (shown when a KYC type has several forms) puts the KYC on that
  # form through every route that creates a KYC. The registry lookups and the doc-first wizard are their own
  # screens, each posting the chosen form on its own.
  # NF-E1 — Edge case: the chosen form is a tagged one (GIFT / SEBI), not the Default - the lookup must carry the
  # actual choice, not fall back to a default.
  Scenario Outline: From a form's New KYC link, through <route>, the KYC is saved on "<form>"
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    And the entity has another "Non Individual" KYC form type tagged "SEBI" with the custom field "sebi_only_field"
    And new KYCs go through "<route>"
    When I start a new KYC from the "<link>" New KYC link
    And I finish the new KYC through "<route>"
    Then the new KYC is saved as "<kyc type>" on the "<form>" form type

    # The reported bug's route, every form
    Examples: KRA lookup
      | route          | link                     | kyc type       | form           |
      | the KRA lookup | Individual (Default)     | Individual     | individual     |
      | the KRA lookup | Individual (GIFT)        | Individual     | GIFT           |
      | the KRA lookup | Non Individual (Default) | Non Individual | non individual |
      | the KRA lookup | Non Individual (SEBI)    | Non Individual | SEBI           |

    @ckyc-http
    Examples: CKYC lookup, and CKYC with KRA
      | route                   | link                     | kyc type       | form           |
      | the CKYC lookup         | Individual (GIFT)        | Individual     | GIFT           |
      | the CKYC lookup         | Non Individual (Default) | Non Individual | non individual |
      | the CKYC and KRA lookup | Individual (Default)     | Individual     | individual     |
      | the CKYC and KRA lookup | Non Individual (SEBI)    | Non Individual | SEBI           |

    Examples: Doc-first wizard
      | route                | link                     | kyc type       | form           |
      | the doc-first wizard | Individual (GIFT)        | Individual     | GIFT           |
      | the doc-first wizard | Non Individual (Default) | Non Individual | non individual |

    # The Form select posts the choice here; checked so all routes stay covered
    Examples: Full KYC form
      | route         | link                     | kyc type       | form           |
      | the full form | Individual (GIFT)        | Individual     | GIFT           |
      | the full form | Non Individual (SEBI)    | Non Individual | SEBI           |

  # NF-E2 — Edge case: one form per KYC type, so the New KYC links name no form and the full form shows no Form
  # select. Nothing posts a form type, and the save used to pick the older shared form (by Ruby class name) on
  # every route - the full form included. Now the KYC goes on its own type's Default form.
  Scenario Outline: From a New KYC link without a form, through <route>, the KYC goes on its type's Default form
    Given new KYCs go through "<route>"
    When I start a new KYC from the "<link>" New KYC link
    And I finish the new KYC through "<route>"
    Then the new KYC is saved as "<kyc type>" on the "<form>" form type

    Examples:
      | route                | link           | kyc type       | form           |
      | the full form        | Individual     | Individual     | individual     |
      | the full form        | Non Individual | Non Individual | non individual |
      | the KRA lookup       | Individual     | Individual     | individual     |
      | the KRA lookup       | Non Individual | Non Individual | non individual |
      | the doc-first wizard | Individual     | Individual     | individual     |

    @ckyc-http
    Examples:
      | route           | link           | kyc type       | form           |
      | the CKYC lookup | Non Individual | Non Individual | non individual |

  # NF-E3 — Edge case: "Send KYC to Stakeholder" asks which form to send. The KYC goes on that form - not the
  # Default one - and its KYC type comes from the form, so a Non Individual form makes a Non Individual KYC.
  Scenario Outline: Send KYC to Stakeholder puts the KYC on the form picked in the popup
    Given the entity has another "Individual" KYC form type tagged "GIFT" with the custom field "gift_only_field"
    When I send a new KYC to the stakeholder on the "<choice>" form
    Then the new KYC is saved as "<kyc type>" on the "<form>" form type

    Examples:
      | choice            | kyc type       | form           |
      | Individual (GIFT) | Individual     | GIFT           |
      | Non Individual    | Non Individual | non individual |

  # NF-E4 — Edge case: a firm that only has the older shared form (from before the Individual / Non Individual
  # split) keeps getting it - the fallback must not leave the KYC with no form and no custom fields.
  Scenario Outline: A firm with only the older shared form still gets it, through <route>
    Given the entity has no Individual or Non Individual KYC form type
    And new KYCs go through "<route>"
    When I start a new KYC from the "Individual" New KYC link
    And I finish the new KYC through "<route>"
    Then the new KYC is saved as "Individual" on the "shared" form type

    Examples:
      | route          |
      | the full form  |
      | the KRA lookup |
