# Spec Delta — ai/support-assistant-capital-calls

## Purpose

Lets the Support Assistant explain a capital call at every stage of its life (before it is created, while it moves
through its steps, and for any one investor's amount, missing remittance or missing units), reading only, with the
same rules the call's screens use, so a fund team can find the next action without opening every tab.

## ADDED Requirements

### Requirement: Capital-call lookups only read
None of the capital-call lookups SHALL create, change, send, approve, verify, generate or allocate anything, or start
a background job. A request to perform an action SHALL be answered with the button's name and a link to the screen.

#### Scenario: Asked to approve
- **WHEN** Meera asks "Approve Drawdown 3 for me"
- **THEN** the answer says the assistant cannot do that, names the Approve button and links Drawdown 3, and the call stays unapproved

#### Scenario: Preview saves nothing
- **WHEN** Meera previews a 10% call on Golden Angels Fund I
- **THEN** no capital call, remittance, document or audit record is created

### Requirement: Lookups follow the user's access
Each lookup SHALL answer only about funds, calls, remittances and commitments the asking user may open. A call that
does not exist and one the user may not open SHALL read the same. The preview SHALL be refused unless the user may
create a capital call in the fund. An investor (LP) role SHALL NOT be offered the lookups. A question about why the
user's role cannot do something SHALL get the existing fixed access reply.

#### Scenario: Another firm's call
- **WHEN** Meera asks about a call id that belongs to another firm
- **THEN** the lookup returns the same "not found or no access" message as for an id that does not exist

#### Scenario: Preview without create access
- **WHEN** a user who may view but not create calls in the fund asks for a preview
- **THEN** the preview is refused and no amounts are returned

#### Scenario: Role question
- **WHEN** Meera asks "Why can't I approve this call?" and her role has no approve permission
- **THEN** the answer is the fixed "access denied, contact support" reply

### Requirement: Diagnose a call with the journey's own checks
The assistant SHALL be able to diagnose one capital call: which steps are done, the first step not done and every
blocker of that step, the steps still to do after it, readiness warnings, and, while the call is not approved, the
firm's approval rules that fire. It SHALL use the same checks, wording and counts as the call's journey step bar, whether or not the firm
has journeys switched on. Each finding SHALL say what to do as a button name and a link. Findings SHALL be ordered:
problems, then checks, then notes. Each finding SHALL list at most 5 investors and say how many more there are.

#### Scenario: Notices not sent
- **WHEN** Drawdown 3 is approved and 2 of its 40 notifiable remittances have not been sent their notice
- **THEN** the diagnosis names "Send notices" as the current step with "2 notices not yet sent", lists the 2 investors, and says to press Send Notification on the call

#### Scenario: Matches the step bar
- **WHEN** a call's journey panel shows "38 of 40 notices generated"
- **THEN** the diagnosis reports the same step with the same counts

#### Scenario: No journey switched on
- **WHEN** the firm has no capital call journey and Meera asks what is left on a call
- **THEN** the diagnosis is returned in full from the call's data

#### Scenario: Imported call
- **WHEN** the call was imported (recorded only)
- **THEN** only Create remittances, Collect payments, Verify remittances and Allocate units are reported, and approval and notice steps are not mentioned

#### Scenario: Notices switched off
- **WHEN** the call does not send notices
- **THEN** the notice template, generate, approve, review and send steps are reported as not applicable

#### Scenario: Approval rule blocks
- **WHEN** the firm's approval rule "remittances without notices" fires for 3 investors
- **THEN** the diagnosis reports it as a blocker with the rule's own message and the 3 names

#### Scenario: Maker–checker
- **WHEN** the call is not approved and maker–checker is on
- **THEN** the diagnosis says it needs an approver who did not prepare it

#### Scenario: Warnings before sending
- **WHEN** notices are not yet sent, 1 investor has nobody subscribed and 2 commitments have Skip Doc Gen set
- **THEN** both warnings are reported with their counts and the subscriber warning names the investor

#### Scenario: Complete call
- **WHEN** every step of the call has passed
- **THEN** the diagnosis says the call is complete and gives when its last step passed

#### Scenario: Figures checked
- **WHEN** a call's collected amount is lower than the payments recorded on its remittances
- **THEN** the diagnosis reports how many remittances are paid but not verified and their total, worked out by CapHive

#### Scenario: Large call
- **WHEN** a call has 5,000 remittances
- **THEN** the diagnosis returns counts and at most 5 names per finding, without loading every remittance

### Requirement: Explain one investor's called amount
The assistant SHALL be able to explain one remittance's called amount as the lines CapHive stored when it worked the
amount out: call basis, base share and the percentage it came from, share of excluded investors, cap cut and what was
left uncalled, rounding, fees, and the currency conversion. Lines equal to zero SHALL be left out. Every amount SHALL
come from the lookup. When the commitment's amount today differs from the amount when the remittance was worked out,
the answer SHALL give both and say that Recompute Call would work the amount out again. When no line-by-line working is
stored, the answer SHALL give the remittance's stored figures and say that the working is not stored for that call.

#### Scenario: Capped investor
- **WHEN** Ravi Shah is called ₹4,20,000 on a 10% call of his ₹50,00,000 commitment, with ₹45,80,000 already called
- **THEN** the lines are ₹5,00,000 base, −₹80,000 cut to what is left uncalled, ₹4,20,000 called, and the answer says the ₹80,000 was spread over the other investors when cover shortfall is on

#### Scenario: Share of an excluded investor
- **WHEN** one investor is excluded and cover shortfall is on
- **THEN** each participant's explanation includes their share of the excluded investor's amount and the excluded investor's name

#### Scenario: Commitment changed since
- **WHEN** Ravi's commitment was raised from ₹50,00,000 to ₹60,00,000 after the remittance was made
- **THEN** the answer gives both amounts and says Recompute Call would work it out again

#### Scenario: Uploaded amount
- **WHEN** the call's basis is Upload
- **THEN** the answer says the amount was uploaded and links the upload

#### Scenario: Older call without stored working
- **WHEN** the call was created before stored workings existed
- **THEN** the answer gives the stored percentage, committed amount, fees and called amount, and says the line-by-line working is not stored for that call

#### Scenario: Folio in another currency
- **WHEN** the folio is in USD and the fund in INR
- **THEN** the answer gives the amount in both currencies and the date of the exchange rate used

### Requirement: Explain why an investor has no remittance
The assistant SHALL be able to say why a commitment has no remittance in a call, giving the first reason that applies
in this order: the investor is excluded from the call; the commitment's close is not in the call; the committed amount is
zero; the call has no remittances at all yet (being created, or creation failed); the commitment has no remittance
although it takes part (Generate Remittances creates it). For an Upload call it SHALL give the call's uploads' failed
rows with their errors instead, since an upload's errors name rows, not investors. When the commitment has a remittance, the
answer SHALL say so and link it.

#### Scenario: Close not in the call
- **WHEN** Priya's commitment is in Second Close and the call covers First Close only
- **THEN** the answer says her close is not in the call

#### Scenario: Added after generation
- **WHEN** Ankit's commitment takes part in the call but has no remittance
- **THEN** the answer says so and names Generate Remittances on the call

#### Scenario: Excluded
- **WHEN** Sara is excluded from the call
- **THEN** the answer says she was excluded when the call was created

#### Scenario: Upload row failed
- **WHEN** Sara has no remittance in an Upload call whose upload's row 7 failed with "Folio not found"
- **THEN** the answer gives row 7 and its error, links the upload, and asks the user to check whether that row was Sara's

#### Scenario: Has a remittance
- **WHEN** the investor has a remittance in the call
- **THEN** the answer says so and links it

### Requirement: Explain why an investor has no units for a call
The assistant SHALL be able to say why a remittance has no fund units, using the reasons CapHive's unit allocation
uses: the fund has no unit types; not verified; nothing collected; the call has no unit prices; the commitment has no
unit type; the call has no price for that unit type; units already allocated. When units exist, the answer SHALL give
their quantity and price.

#### Scenario: Not verified
- **WHEN** Ravi's remittance is paid but not verified
- **THEN** the answer says it must be verified before Allocate Units gives units

#### Scenario: No price for the unit type
- **WHEN** Ravi's commitment is Class B and the call has a price for Class A only
- **THEN** the answer says the call has no unit price for Class B

#### Scenario: Units exist
- **WHEN** Ravi's remittance has units
- **THEN** the answer gives the quantity and price and links them

### Requirement: Preview a call before it is created
The assistant SHALL be able to preview a capital call from a fund, a percentage or amount, the closes, the call date
and any excluded investors, using the same calculation as the New Capital Call form's allocation preview, and return
the total, the number of investors, the capped and excluded investors and the shortfall, with warnings for investors
whose KYC is not verified, investors with nobody subscribed to call emails, a fund without a call notice template, and
a missing exchange rate. An Upload call SHALL be described as not previewable.

#### Scenario: Capped investor found before the call
- **WHEN** Meera previews 10% of First Close and Ravi has ₹4,20,000 left uncalled
- **THEN** the preview lists Ravi as capped by ₹80,000 and says whether the others cover it

#### Scenario: Warnings
- **WHEN** 2 investors in First Close have unverified KYC and the fund has no call notice template
- **THEN** both are reported as warnings, the first with the 2 names

#### Scenario: Missing exchange rate
- **WHEN** a folio is in USD and no USD→INR rate exists for the call date
- **THEN** the preview returns the missing rate as the reason and no amounts

### Requirement: A guide routes capital-call questions
The assistant SHALL follow a capital calls guide that maps the user's question to the lookup to use, says the order in
which to read its result, and how to answer. Asked from a call, remittance or commitment page, or once the guide is
loaded, the capital-call lookups SHALL be available to the assistant without the other topics' lookups. Answers SHALL
copy amounts from lookups and never add, subtract or estimate.

#### Scenario: Asked from the call page
- **WHEN** Meera asks "what's left?" from Drawdown 3's page
- **THEN** the assistant diagnoses Drawdown 3 without asking which call

#### Scenario: Notices and payments reuse their guides
- **WHEN** the diagnosis shows notices not sent or remittances not verified and Meera asks why for one investor
- **THEN** the assistant follows the existing notices or payments guide for that investor
