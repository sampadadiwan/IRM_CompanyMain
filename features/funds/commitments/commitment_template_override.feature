# Per-commitment template overrides: a template uploaded on a commitment with the SAME NAME as one of the
# fund's templates replaces it for that commitment only - on every generation path ("override wins").
# Worked examples CO-H1..CO-X1 — docs/commitment_template_overrides.md#worked-examples
# Rule: CapitalCommitment#templates (commitment_documents.rb) and CommitmentTemplateResolver
@funds
Feature: Commitment template overrides
  A folio can customise any statement or agreement by uploading its own template under the fund template's name

Background:
  Given Im logged in as a user "first_name=Meera" for an entity "name=Horizon Capital;entity_type=Investment Fund"
  And the user has role "company_admin"
  And there is a fund "name=Horizon Growth Fund II" for the entity
  # Farah is created first, so she is the fund's first commitment (CO-E3 relies on it)
  And the fund has a commitment from "Farah Ali" whose KYC is "verified"
  And the fund has a commitment from "Omar Khan" whose KYC is "verified"

# ── Statements ──────────────────────────────────────────────────────────────

# CO-H1 — Happy path (bug 1): the commitment page's statement form lists Farah's own "Quarterly Statement", so it
# sends the override's id. That id is not a fund template, so the run used to narrow to nothing and generate
# nothing, silently. Now the id stands for the fund template of the same name and Farah gets her own version
Scenario: Statement from an overridden template on the commitment page
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And the fund has a "Investor Statement Template" template "Annual Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s commitment overrides "Quarterly Statement" with its own template from sample "Commitment level Investor Statement.docx"
  When I generate the statement "Quarterly Statement" from "Farah Ali"'s commitment page
  Then "Farah Ali"'s commitment has generated documents from "Quarterly Statement (own)"

# CO-E1 — Edge case: Farah picks a template she does NOT override - she gets the fund's, and only that one
Scenario: Statement from a template the folio does not override
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And the fund has a "Investor Statement Template" template "Annual Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s commitment overrides "Quarterly Statement" with its own template from sample "Commitment level Investor Statement.docx"
  When I generate the statement "Annual Statement" from "Farah Ali"'s commitment page
  Then "Farah Ali"'s commitment has generated documents from "Annual Statement (fund)"

# CO-H2 — Happy path (bug 3): a fund-wide statement run from "Quarterly Statement". Omar gets the fund's; Farah gets
# her own - and ONLY that: the override used to make her fund side "every other statement template of the tag",
# so she also got an "Annual Statement" nobody asked for
Scenario: Fund-wide statements give each folio its override and nothing extra
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And the fund has a "Investor Statement Template" template "Annual Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s commitment overrides "Quarterly Statement" with its own template from sample "Commitment level Investor Statement.docx"
  When I generate commitment statements from "Quarterly Statement" for the whole fund
  Then "Farah Ali"'s commitment has generated documents from "Quarterly Statement (own)"
  And "Omar Khan"'s commitment has generated documents from "Quarterly Statement (fund)"

# CO-E3 — Edge case: the fund's statement screen lists the FUND's templates. It used to list the first folio's
# (Farah's) templates, so the "Quarterly Statement" option carried Farah's override id into every folio's run
Scenario: The fund statement screen offers the fund's templates even when the first folio overrides one
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And the fund has a "Investor Statement Template" template "Annual Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s commitment overrides "Quarterly Statement" with its own template from sample "Commitment level Investor Statement.docx"
  When I open the fund's Generate Investor Statement screen
  Then the statement template list offers the fund's "Quarterly Statement, Annual Statement"

# CO-X1 — Error case: a crafted statement request with another firm's template id generates nothing for Farah
# (the id is neither this fund's template nor an override on one of its folios, so it narrows to nothing - M9)
Scenario: Another firm's template id generates no statement
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And another firm has a statement template "Foreign Statement"
  When a request generates a statement from another firm's template "Foreign Statement" for "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has no generated documents

# ── Agreements ──────────────────────────────────────────────────────────────

# CO-H3 — Happy path (bug 2): Generate -> "Subscription Agreement" on the fund page sends the fund template's id.
# That id used to be rendered as is for every folio, so Farah got the fund's version and her override was ignored
Scenario: Fund-wide agreement generation uses each folio's override
  Given the fund has a "Commitment Template" template "Subscription Agreement" from sample "Commitment Agreement Template2.docx"
  And "Farah Ali"'s commitment overrides "Subscription Agreement" with its own template from sample "Commitment Agreement Template2.docx"
  When I generate "Subscription Agreement" for every folio from the fund page
  Then "Farah Ali"'s commitment has generated documents from "Subscription Agreement (own)"
  And "Omar Khan"'s commitment has generated documents from "Subscription Agreement (fund)"

# CO-E2 — Edge case: Generate on Farah's own commitment page offers her override and renders it
Scenario: Agreement from the commitment page uses the override
  Given the fund has a "Commitment Template" template "Subscription Agreement" from sample "Commitment Agreement Template2.docx"
  And "Farah Ali"'s commitment overrides "Subscription Agreement" with its own template from sample "Commitment Agreement Template2.docx"
  When I generate "Subscription Agreement" from "Farah Ali"'s commitment page
  Then "Farah Ali"'s commitment has generated documents from "Subscription Agreement (own)"

# CO-E4 — Edge case: Generate All Documents (no template picked) - the overridden template comes from Farah, the
# one she did not override from the fund
Scenario: Generate All mixes the override with the fund's other templates
  Given the fund has a "Commitment Template" template "Subscription Agreement" from sample "Commitment Agreement Template2.docx"
  And the fund has a "Commitment Template" template "Side Letter" from sample "Commitment Agreement Template2.docx"
  And "Farah Ali"'s commitment overrides "Subscription Agreement" with its own template from sample "Commitment Agreement Template2.docx"
  When I click Generate All Documents on "Farah Ali"'s commitment
  Then "Farah Ali"'s commitment has generated documents from "Subscription Agreement (own), Side Letter (fund)"

# CO-E5 — Edge case: only the exact name overrides. Farah's "Subscription Agreement v2" is a different template, so
# the fund-wide run gives her the fund's "Subscription Agreement"
Scenario: A different name is not an override
  Given the fund has a "Commitment Template" template "Subscription Agreement" from sample "Commitment Agreement Template2.docx"
  And "Farah Ali"'s commitment has its own template "Subscription Agreement v2" from sample "Commitment Agreement Template2.docx"
  When I generate "Subscription Agreement" for every folio from the fund page
  Then "Farah Ali"'s commitment has generated documents from "Subscription Agreement (fund)"
  And "Omar Khan"'s commitment has generated documents from "Subscription Agreement (fund)"

# ── Call and distribution notices ───────────────────────────────────────────

# CO-H4 — Happy path (unchanged behaviour, now pinned): Generate Documents on the capital call renders Farah's notice
# from her own "Call Notice" and Omar's from the fund's
Scenario: Call notices from the capital call page use each folio's override
  Given the fund has a "Call Template" template "Call Notice" from sample "Drawdown notice format.docx"
  And "Farah Ali"'s commitment overrides "Call Notice" with its own template from sample "Drawdown notice format.docx"
  And the fund has an unapproved capital call for every folio
  When I generate the call notices from the capital call page
  Then "Farah Ali"'s call notice comes from "Call Notice (own)"
  And "Omar Khan"'s call notice comes from "Call Notice (fund)"

# CO-H5 — Happy path (exception 1): a picked notice template used to be rendered as is for every investor
# (Document.find). It now only narrows the fund's templates to that one, so Farah's same-named template still wins.
# No screen sends a picked id today, so this drives the job the way a screen would
Scenario: A picked call notice template still gives each folio its override
  Given the fund has a "Call Template" template "Call Notice" from sample "Drawdown notice format.docx"
  And the fund has a "Call Template" template "Call Reminder" from sample "Drawdown notice format.docx"
  And "Farah Ali"'s commitment overrides "Call Notice" with its own template from sample "Drawdown notice format.docx"
  And the fund has an unapproved capital call for every folio
  When the call notices are generated from the picked fund template "Call Notice"
  Then "Farah Ali"'s call notice comes from "Call Notice (own)"
  And "Omar Khan"'s call notice comes from "Call Notice (fund)"

# CO-H5 (distribution) — the same for a picked distribution notice template
Scenario: A picked distribution notice template still gives each folio its override
  Given the fund has a "Distribution Template" template "Distribution Notice" from sample "Distribution notice template.docx"
  And "Farah Ali"'s commitment overrides "Distribution Notice" with its own template from sample "Distribution notice template.docx"
  And the fund has an unapproved distribution for every folio
  When the distribution notices are generated from the picked fund template "Distribution Notice"
  Then "Farah Ali"'s distribution notice comes from "Distribution Notice (own)"
  And "Omar Khan"'s distribution notice comes from "Distribution Notice (fund)"

# CO-X2 — Error case: a picked id that is not one of this fund's notice templates generates nothing. It used to be
# rendered for every investor whatever firm it belonged to (Document.find)
Scenario: Another firm's call template id generates no notices
  Given the fund has a "Call Template" template "Call Notice" from sample "Drawdown notice format.docx"
  And another firm has a call template "Foreign Notice"
  And the fund has an unapproved capital call for every folio
  When the call notices are generated from another firm's template "Foreign Notice"
  Then "Farah Ali"'s call notice comes from "none"
  And "Omar Khan"'s call notice comes from "none"

# ── Investing-entity statements: the KYC's own template wins ────────────────

# CO-H6 — Happy path (exception 2): allocate screen, statements per Investing Entity from "Quarterly Statement".
# Farah's KYC has its own "Quarterly Statement" (no tag) - her statement is rendered from it, still as a statement;
# Omar's from the fund's
Scenario: Investing-entity statements use the KYC's own template
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s KYC has its own template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  When I generate investing-entity statements from "Quarterly Statement" for the whole fund
  Then "Farah Ali"'s commitment has generated documents from "Quarterly Statement (KYC's own)"
  And "Farah Ali"'s generated statement is filed as a statement as of "2020-12-31"
  And "Omar Khan"'s commitment has generated documents from "Quarterly Statement (fund)"

# CO-E6 — Edge case: the commitment page's statement form, For "Investing Entity" - Farah's KYC template wins there too
Scenario: Investing-entity statement from the commitment page uses the KYC's own template
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s KYC has its own template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  When I generate the investing-entity statement "Quarterly Statement" from "Farah Ali"'s commitment page
  Then "Farah Ali"'s commitment has generated documents from "Quarterly Statement (KYC's own)"

# CO-E7 — Edge case: the KYC's own template is judged by its own "Generate only when KYC is verified" setting. The fund
# template needs a verified KYC; Farah's KYC template does not, so her unverified KYC still gets a statement
Scenario: The KYC's own template decides the KYC verification rule
  Given the fund has a "Investor Statement Template" template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s KYC has its own template "Quarterly Statement" from sample "Commitment level Investor Statement.docx"
  And "Farah Ali"'s KYC template "Quarterly Statement" is set to generate without verified KYC
  And "Farah Ali"'s KYC is not verified
  When I generate investing-entity statements from "Quarterly Statement" for the whole fund
  Then "Farah Ali"'s commitment has generated documents from "Quarterly Statement (KYC's own)"
