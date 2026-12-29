@funds @notification
Feature: Onboard Stakeholder
  One wizard (InvestorOnboardingsController / InvestorOnboard) that creates the stakeholder, its
  user, a blank KYC, a commitment and an investor advisor, then sends the KYC email.
  All or nothing: a failure in any part leaves nothing behind.

# No browser login here: most scenarios call the service, and logging in visits a page, which starts
# Puma and Chromium (headed under BROWSER=1) for every scenario. The scenarios that drive the wizard
# or fetch one of its pages add "I am signed in as the current user".
Background:
  Given there is a user "" for an entity "entity_type=Investment Fund;enable_funds=true"
  Given the user has role "company_admin"
  Given there is a fund "name=Onboard Fund" for the entity

Scenario: Onboard a stakeholder through the wizard with a commitment and an advisor
  Given I am signed in as the current user
  Given there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  When I onboard "Zed Capital" with email "zed@example.com" through the wizard with a commitment and the advisor "ada@vise.com"
  Then I should see the onboarding notice "Stakeholder, user, KYC, commitment, and investor advisor created."
  And the stakeholder "Zed Capital" should have an approved user "zed@example.com"
  And the stakeholder "Zed Capital" should have a blank "Individual" KYC
  And the stakeholder "Zed Capital" should have a commitment of 0 in the fund linked to its KYC
  And "ada@vise.com" should be an investor advisor of "Zed Capital" in the fund
  And "zed@example.com" should receive the KYC required email
  And "ada@vise.com" should receive the KYC required email

Scenario: Pick which of the company's KYC required notifications the wizard sends
  Given I am signed in as the current user
  Given the company has a KYC required notification "Please complete your GIFT KYC"
  And the company has a KYC required notification "Please complete your Mauritius KYC"
  And there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And in the wizard I pick the KYC required notification "Please complete your GIFT KYC"
  When I onboard "Pick LP" with email "pick@example.com" through the wizard with a commitment and the advisor "ada@vise.com"
  Then I should see the onboarding notice "The KYC email is being sent."
  And "pick@example.com" should receive an email with subject containing "Please complete your GIFT KYC"
  And "pick@example.com" should not receive an email with subject containing "Please complete your Mauritius KYC"

Scenario: A KYC required notification that isn't the company's is refused
  When I onboard "Stray LP" with "add_user=true;kyc_required_notification_id=999999"
  Then the onboarding should fail with "KYC required notification must be one of your company's KYC required notifications"

Scenario: Onboard only the stakeholder and its KYC
  When I onboard "Solo LP" with "add_user=true;kyc_type=Non Individual;add_commitment=false;send_notification=false"
  Then the onboarding should succeed
  And the stakeholder "Solo LP" should have a blank "Non Individual" KYC
  And the stakeholder "Solo LP" should have no commitments
  And "solo-lp@example.com" should not receive the KYC required email

Scenario: Send the fund's ad-hoc KYC notification
  Given the fund has an ad-hoc KYC notification "Welcome - please complete your KYC"
  When I onboard "Adhoc LP" with "add_user=true;add_commitment=true;notification_kind=adhoc"
  Then the onboarding should succeed
  And "adhoc-lp@example.com" should receive an email with subject containing "Welcome - please complete your KYC"
  And "adhoc-lp@example.com" should not receive the KYC required email

Scenario: A failure in the commitment saves nothing
  Given the fund has a commitment with folio id "F-TAKEN"
  When I onboard "Clash LP" with "add_user=true;add_commitment=true;folio_id=F-TAKEN"
  Then the onboarding should fail with "Commitment: Folio has already been taken"
  And there should be no stakeholder "Clash LP"
  And there should be no user "clash-lp@example.com"

Scenario: The KYC email needs someone to send it to
  When I onboard "Nobody LP" with "add_user=false;send_notification=true"
  Then the onboarding should fail with "KYC email needs someone to send it to"
  And there should be no stakeholder "Nobody LP"

Scenario: The advisor step prefills only advisors the company already works with
  Given I am signed in as the current user
  Given there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And there is an investor advisor "otto@elsewhere.com" named "Otto" "Else" at "Elsewhere Advisors"
  When I onboard "Known LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=ada@vise.com"
  Then the onboarding should succeed
  When I look up the advisor "ada@vise.com" in the onboarding wizard
  Then the advisor lookup should return "Ada" "Vise" at "Vise Advisors"
  When I look up the advisor "otto@elsewhere.com" in the onboarding wizard
  Then the advisor lookup should return nothing
  When I look up the advisor "nobody@nowhere.com" in the onboarding wizard
  Then the advisor lookup should return nothing

# Investor keeps both the name and the primary email unique in the firm; the wizard checks before Onboard
Scenario Outline: A stakeholder name or primary email already in the firm is refused
  When I onboard "Old LP" with "add_user=false;add_commitment=false;send_notification=false"
  Then the onboarding should succeed
  When I onboard "<name>" with "add_user=false;add_commitment=false;send_notification=false;primary_email=<email>"
  Then the onboarding should fail with "<error>"
  And "Old LP" should be the only stakeholder onboarded

  Examples:
    | name   | email               | error                                                                     |
    | New LP | old-lp@example.com  | Primary email is already the primary email of a stakeholder in your firm |
    | Old LP | fresh@example.com   | Stakeholder name is already the name of a stakeholder in your firm       |

Scenario: The Stakeholder step flags a primary email already in the firm and holds Next
  Given I am signed in as the current user
  When I onboard "Old LP" with "add_user=false;add_commitment=false;send_notification=false"
  Then the onboarding should succeed
  When I start onboarding "New LP" with the email "old-lp@example.com"
  And I click Next on the Stakeholder step
  Then the Stakeholder step should say the primary email belongs to "Old LP"
  And the wizard should still be on the Stakeholder step
  When I change the primary email to "new-lp@example.com" and click Next
  Then the wizard should be on the User step

# The advisor's firm: picked from the firms the company already works with, or a name typed under "Other".
# A typed name joins an advisor firm of that name on the platform, but never a company of another type
# (CreateInvestorAdvisorEntity once matched any entity, putting the new advisor's login inside a fund manager).
Scenario: A new advisor firm typed under Other never joins another company of the same name
  Given another company called "Acme Partners" is on CapHive
  When I onboard "Typed LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=new-adv@acme.com;advisor_entity_id=other;advisor_entity_name=Acme Partners"
  Then the onboarding should succeed
  And the advisor "new-adv@acme.com" should belong to a new firm "Acme Partners", not to that company

Scenario: The advisor firm list is the firms the company already works with
  Given there is an investor advisor "ada@vise.com" named "Ada" "Vise" at "Vise Advisors"
  And there is an investor advisor "otto@elsewhere.com" named "Otto" "Else" at "Elsewhere Advisors"
  Then the onboarding wizard's advisor firms should be ""
  When I onboard "Known LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=ada@vise.com"
  Then the onboarding should succeed
  And the onboarding wizard's advisor firms should be "Vise Advisors"
  When I onboard "Second LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=new-vise@vise.com" picking the advisor firm "Vise Advisors"
  Then the onboarding should succeed
  And the advisor "new-vise@vise.com" should belong to the firm "Vise Advisors"

# The Tax ID (KYC step) is saved on the new KYC's PAN, trimmed and upper case as InvestorKyc keeps it
Scenario: The Tax ID entered at onboarding is saved on the KYC
  When I onboard "Taxed LP" with "add_user=false;add_commitment=false;send_notification=false;pan=  abcde1234f "
  Then the onboarding should succeed
  And the KYC of "Taxed LP" should have the Tax ID "ABCDE1234F"

Scenario: Without a Tax ID the KYC is left blank for the investor
  When I onboard "No Tax LP" with "add_user=false;add_commitment=false;send_notification=false"
  Then the onboarding should succeed
  And the KYC of "No Tax LP" should have no Tax ID

# The KYC's PAN column is 15 characters and a fund user's KYC save skips the KYC's validations,
# so the wizard refuses a longer one itself rather than failing at the database
Scenario: A Tax ID longer than 15 characters is refused and nothing is saved
  When I onboard "Long Tax LP" with "add_user=false;add_commitment=false;send_notification=false;pan=1234567890123456"
  Then the onboarding should fail with "is too long (maximum is 15 characters)"
  And there should be no stakeholder "Long Tax LP"

# Unlike the name and email, a Tax ID already in the firm is allowed: one person can hold through two stakeholders
Scenario: A Tax ID already on another stakeholder's KYC is not refused
  When I onboard "First Holder" with "add_user=false;add_commitment=false;send_notification=false;pan=ABCDE1234F"
  Then the onboarding should succeed
  When I onboard "Second Holder" with "add_user=false;add_commitment=false;send_notification=false;pan=abcde1234f"
  Then the onboarding should succeed
  And the KYC of "Second Holder" should have the Tax ID "ABCDE1234F"

# ... but the KYC step warns about it as it is typed (POST tax_id_check), without holding Next
Scenario: The KYC step warns about a Tax ID already in the firm but still moves on
  Given I am signed in as the current user
  When I onboard "Old LP" with "add_user=false;add_commitment=false;send_notification=false;pan=ABCDE1234F"
  Then the onboarding should succeed
  When I start onboarding "New LP" with the email "new-lp@example.com"
  And I go on to the KYC step and enter the Tax ID "abcde1234f"
  Then the KYC step should warn that the Tax ID is on the KYC of "Old LP"
  When I change the Tax ID to "ZZZZZ9999Z"
  Then the KYC step should show no Tax ID warning
  When I change the Tax ID to "ABCDE1234F"
  Then the KYC step should warn that the Tax ID is on the KYC of "Old LP"
  When I click Next on the KYC step
  Then the wizard should be on the Commitment step

# Generate this document now (step 5): the picked Commitment Template is generated once Onboard has saved
# everything - or, for a template that generates only for verified KYCs, an amber warning says why not
Scenario: The wizard generates the picked commitment template when asked
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  And the fund's template "Class A Agreement" generates for unverified KYCs
  When I onboard "Doc LP" with "add_user=false;add_commitment=true;send_notification=false;commitment_template=Class A Agreement;generate_documents=true"
  Then the onboarding should succeed
  And the onboarding should have no warnings
  And the commitment of "Doc LP" should have a generated "Class A Agreement" document

Scenario: The wizard says why a template that needs a verified KYC was not generated
  Given I am signed in as the current user
  Given the onboarding fund has commitment templates "Class A Agreement" and "Class B Agreement"
  When I onboard "Wait LP" through the wizard with the commitment template "Class B Agreement" generated now
  Then I should see the onboarding notice "Stakeholder, KYC, and commitment created."
  And I should see the onboarding warning "Class B Agreement was not generated for"
  And I should see the onboarding warning "the template generates only for verified KYCs"
  And the commitment of "Wait LP" should have no generated "Class B Agreement" document

# Notification Topics picked in the wizard: the user's own access and the advisor's access to the stakeholder
Scenario: Notification topics picked in the wizard go on the user's and the advisor's access
  When I onboard "Topic LP" with "add_user=true;add_commitment=true;add_advisor=true;advisor_email=topic-adv@example.com;send_notification=false;notification_topics=kyc, commitment;advisor_notification_topics=Commitment"
  Then the onboarding should succeed
  And the stakeholder "Topic LP" user "topic-lp@example.com" should have the notification topics "KYC, Commitment"
  And the stakeholder "Topic LP" user "topic-adv@example.com" should have the notification topics "Commitment"

Scenario: An unknown notification topic typed in the wizard is refused
  When I onboard "Typo LP" with "add_user=true;add_commitment=false;send_notification=false;notification_topics=Comitment"
  Then the onboarding should fail with "Notification Topics has an unknown topic 'Comitment'"
  And there should be no stakeholder "Typo LP"
