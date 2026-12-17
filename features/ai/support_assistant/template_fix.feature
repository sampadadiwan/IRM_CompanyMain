# add-sablon-template-check phase 4 — the Support Assistant fixes a Word template's merge fields, through the
# real chat window: a preview (nothing saved, the app's own overwrite warning under the answer), then — in a
# later turn, after "yes, overwrite" — the apply (the old file kept as a copy, the fixed file in place).
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md (H9, H10, H13–H16, E35–E42,
# E49–E55, E61, X9, X13, X16, X17, X20)
@support_assistant
Feature: Support Assistant fixes a document template

  Background:
    Given "Meera Iyer" is a GP user at "Golden Angels" with the fund "Golden Angels Fund I" and the Support Assistant on
    And the fund has the template "FATCA check" made from "fatca_broken"

  # H13 — Happy path: the preview saves nothing and the app shows the overwrite warning, word for word
  Scenario: Preview shows the warning
    Given the model will preview a fix of the template "FATCA check"
    And the model will answer "I have prepared the fix. Please read the warning below and reply \"yes, overwrite\"."
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the answer shows the overwrite warning for "FATCA check"
    And the overwrite warning says "6 changes fixing 7 problems"
    And the overwrite warning says "No word of the document changes (55 words before and after)."
    And the overwrite warning says "kept as \"FATCA check (before fix"
    And the answer recorded the steps "Preparing the fix"
    And the template "FATCA check" has not changed

  # H14, H9 — Happy path: "yes, overwrite" in the next message applies it: 6 changes, every word kept, no
  # problem left, the old file kept as a copy, the history says who fixed it, the card shows ✓
  # E61 — Edge case: Meera uploaded the template herself, so nobody gets a bell alert
  # X23 — Error case: neither the preview nor the apply leaves a copy of the template in the temp folder
  Scenario: Confirmed fix
    Given the fixer's temp folders are counted
    And the model will preview a fix of the template "FATCA check"
    And the model will answer "Please read the warning below."
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    And the model will answer "I fixed the FATCA check template. It now has no problems."
    When Meera asks the Support Assistant "yes, overwrite"
    Then the fix made 6 changes without changing a word
    And the template "FATCA check" has the fixed file with 0 problems left
    And the old file of "FATCA check" is kept as a before-fix copy that is not a template
    And the history of the template "FATCA check" says "Fixed by Meera Iyer via the Support Assistant"
    And the answer recorded the steps "Fixing the template"
    And no template fixed alert was sent
    And no fixed copy is left in the temp folder
    When I open the template "FATCA check"
    Then the template check card shows "No problems found"

  # H15 — Happy path: the uploader is told who fixed their template, with a link to the old file
  # H16 — Happy path: generation uses the fixed template, never the before-fix copy
  Scenario: Uploader notified
    Given "Priya Shah" of my firm uploaded the template "FATCA check"
    And the fund has 2 commitments with verified KYC
    And "Investor 1"'s KYC has the custom field "ubo_no" set to "2"
    And "Investor 2"'s KYC has the custom field "ubo_no" set to "3"
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then "Priya Shah" has a template fixed alert "Meera Iyer fixed 'FATCA check' through the Support Assistant"
    When documents are generated for every commitment of the fund
    Then 2 commitments have a document from "FATCA check"
    And the before-fix copy of "FATCA check" was used by no generation

  # H10, E35, E36, E41, E42 — Happy path: each fixable rule, a numbered line, two fields on one line, a field
  # code split over runs and a header field are all fixed, with every word kept and nothing left
  # E69 — Edge case: two typed «…» in one run of text, and the same one twice, are each turned into a field
  Scenario Outline: Fixable templates
    Given the fund has the template "<template>" made from "<file>"
    And the model will preview a fix of the template "<template>"
    When Meera asks the Support Assistant "Fix the <template> template"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "<template>"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the fix made <changes> changes without changing a word
    And the template "<template>" has the fixed file with 0 problems left

    Examples:
      | template       | file            | changes |
      | Every rule     | every_fixable   | 7       |
      | Numbered       | numbered        | 1       |
      | Two on a line  | two_fields_text | 1       |
      | Split code     | split_code      | 1       |
      | Header         | header          | 3       |
      | Typed twice    | two_typed       | 4       |

  # E37, E38, E39, E50 — Edge case: what a person must fix is left and named; the rest is fixed and saved
  # X9 — Edge case: a line that cannot be split without joining words is left, and the words are unchanged
  Scenario Outline: Partly fixable
    Given the fund has the template "<template>" made from "<file>"
    And the model will preview a fix of the template "<template>"
    When Meera asks the Support Assistant "Fix the <template> template"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "<template>"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the fix made <changes> changes without changing a word
    And the template "<template>" has the fixed file with <left> problems left
    And the fix left "<left_text>" for a person

    Examples:
      | template     | file              | changes | left | left_text                          |
      | Unless       | unless_and_equals | 2       | 2    | x:unless                           |
      | Space name   | bare_and_space    | 1       | 1    | collected amount                   |
      | Row line     | equals_and_row    | 2       | 1    | rows:each(r)                       |
      | No end       | partly_fixable    | 2       | 1    | investor_kyc.individual?:if        |
      | Mumbai       | unsafe_split      | 1       | 1    | could not be fixed safely          |

  # E40, E51 — Edge case: only problems a person can fix: no warning, nothing saved
  # E52 — Edge case: a clean template has nothing to fix
  Scenario Outline: Nothing to fix automatically
    Given the fund has the template "<template>" made from "<file>"
    And the model will preview a fix of the template "<template>"
    And the model will answer "<answer>"
    When Meera asks the Support Assistant "Fix the <template> template"
    Then the lookup "fix_document_template" returned "<returned>"
    And the answer shows no overwrite warning
    And there is no before-fix copy of "<template>"

    Examples:
      | template    | file   | answer                                                      | returned                                         |
      | Open ended  | no_end | Add the section's end in Word: it cannot be fixed for you.  | None of this template's problems can be fixed    |
      | Clean one   | clean  | This template has no problems to fix.                       | This template has no problems to fix.            |

  # E49 — Edge case: anything but "yes, overwrite" leaves the template as it is
  Scenario: User declines
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will answer "OK, I've left the template as it is."
    When Meera asks the Support Assistant "no, leave it"
    Then the Support Assistant answers "OK, I've left the template as it is."
    And the template "FATCA check" has not changed

  # E54 — Edge case: 14 minutes 59 seconds after the preview, the reply still applies it
  # E66 — Edge case: the old file is kept under the name the warning gave, with the preview's time
  Scenario: Reply just in time
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the overwrite warning names the old file
    Given 14 minutes and 59 seconds pass
    And the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left
    And the before-fix copy has the name the warning gave

  # X16 — Error case: 15 minutes 1 second after the preview the reference has expired; nothing changes
  Scenario: Expired preview
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given 15 minutes and 1 seconds pass
    And the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "This preview has expired"
    And the template "FATCA check" has not changed

  # X17 — Error case: the file was replaced after the preview; the apply is refused for the new file
  Scenario: File changed since preview
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given someone else replaces the file of the template "FATCA check" with "rule_1"
    And the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "file was changed after the preview"
    And there is no before-fix copy of "FATCA check"

  # E53, S-6 — Edge case: two previews; only the newest is the latest proposal, so applying the first (two turns
  # later) is refused ("no longer the latest") and nothing is written; applying the second works
  Scenario: Two previews
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    And Meera asks the Support Assistant "Show me that fix again"
    Given the model's next turn starts afresh
    And the model will apply the fix from preview 1 for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "That proposal is no longer the latest"
    And the template "FATCA check" has not changed
    And there is no before-fix copy of "FATCA check"
    Given the model's next turn starts afresh
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Check it once more"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left
    And the old file of "FATCA check" is kept as a before-fix copy that is not a template

  # X20, S-6 — Error case: an apply that fails after the copy is made leaves the template, and its file, unchanged.
  # The retry comes in a later turn, so the proposal is no longer the latest: refused, nothing written (before S-6
  # the retry applied, and a third reply read "already applied")
  Scenario: Apply twice
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    And saving the next fix fails after its before-fix copy is made
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "The fix could not be applied; nothing was changed."
    And the template "FATCA check" has not changed
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "That proposal is no longer the latest"
    And the template "FATCA check" has not changed
    And there is no before-fix copy of "FATCA check"

  # S-6 Rule B — Security: a lookup result that came back earlier in the apply turn cannot stand in for the user's
  # reply: the apply is refused although the reference is valid and the proposal is the latest. The refusal says
  # what works next: ask for a new check, then reply "yes, overwrite" (the refusal turn is then the latest)
  Scenario: A lookup before the confirmation
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will look up "list_funds"
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "something was looked up before it"
    And the template "FATCA check" has not changed
    And there is no before-fix copy of "FATCA check"
    Given the model's next turn starts afresh
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Check the template again"
    Given the model's next turn starts afresh
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left
    And the old file of "FATCA check" is kept as a before-fix copy that is not a template

  # S-6 Rule B — a guide search is the app's own text, not data: it does not block the apply
  Scenario: A guide search before the confirmation
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will look up "search_user_guides" with:
      """
      {"keywords": "template"}
      """
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left

  # S-6 Rule A — a confirm turn that failed is not the latest turn: the retry applies
  Scenario: A failed confirmation turn, then a retry
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the AI service fails
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has not changed
    Given the AI service works again
    And the model will apply the fix it previewed for "FATCA check"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left

  # X13 — Error case: a user who may only view the template cannot fix it
  Scenario: View-only user
    Given "Arjun" is an employee of my firm who can only view the fund
    And the model will preview a fix of the template "FATCA check"
    When "Arjun" asks the Support Assistant "Fix the FATCA check template"
    Then the lookup "fix_document_template" returned "You can view this template but not change it"
    And the answer shows no overwrite warning

  # E55 — Edge case: on WhatsApp there is no fix; the model is told the fix is in the web app
  Scenario: No fix on WhatsApp
    Given Meera uses the Support Assistant on WhatsApp
    And the model will preview a fix of the template "FATCA check"
    And the model will answer "Fixing a template is available in the Support Assistant in the web app."
    When Meera sends "Fix the FATCA check template" on WhatsApp
    Then the model was not offered "fix_document_template"
    And the model's instructions say "the automatic fix is available in the Support Assistant in the web app"

  # E67 — Edge case: the warning counts generated documents out for e-signature or signed, not cancelled ones
  Scenario: E-signature count
    Given the fund has 2 commitments with verified KYC
    And "Investor 1"'s KYC has the custom field "ubo_no" set to "2"
    And "Investor 2"'s KYC has the custom field "ubo_no" set to "3"
    When documents are generated for every commitment of the fund
    Given 1 document from "FATCA check" has the e-signature status "cancelled"
    And 1 document from "FATCA check" has the e-signature status "sent"
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the overwrite warning says "1 of those 2 is out for e-signature or signed"

  # X22 — Error case: when the fixer's word check refuses the fix, the preview says so, not "nothing can be fixed"
  Scenario: Fix would change words
    Given the fixer's word check would refuse the fix
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the lookup "fix_document_template" returned "cannot be fixed automatically without changing the document's words"
    And the answer shows no overwrite warning
    And there is no before-fix copy of "FATCA check"

  # B8, H14 — Happy path: a real model's apply carries NO reference and has no earlier tool result (the next turn's
  # history is the saved answer text only): the app kept the proposal with the preview turn's answer, and the
  # apply uses it. The answer never holds the reference.
  Scenario: Apply without a reference
    Given the model will preview a fix of the template "FATCA check"
    And the model will answer "Please read the warning below."
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the answer holds no fix reference
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the fix made 6 changes without changing a word
    And the template "FATCA check" has the fixed file with 0 problems left
    And the old file of "FATCA check" is kept as a before-fix copy that is not a template

  # B8, E70 — Error case: an apply with no proposal made in this chat is refused; nothing is written
  Scenario: Apply without a proposal
    Given the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "no fix waiting for the user's confirmation"
    And there is no before-fix copy of "FATCA check"

  # B8, X14 — Security: the proposal kept by another conversation of Meera's is not this one's
  Scenario: Proposal from another conversation
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    When Meera closes the Support Assistant
    And Meera presses "s"
    Then the Support Assistant shows a new conversation
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "no fix waiting for the user's confirmation"
    And the template "FATCA check" has not changed

  # B8, X20 — Error case: a second "yes, overwrite" with the proposal still the latest and kept is refused as already
  # applied (the single-use nonce, not Rule A)
  Scenario: Second apply
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left
    Given the newest answer keeps the proposal of the one before it
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "already applied"
    And the old file of "FATCA check" is kept as a before-fix copy that is not a template

  # B8, S-6 Rule A — a later turn that kept nothing: the proposal is no longer the latest
  Scenario: Retry after the apply turn
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "no longer the latest"

  # B8, X16 — Error case: the kept proposal expires after 15 minutes like the reference it holds
  Scenario: Expired kept proposal
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the last answer kept a fix proposal
    Given 15 minutes and 1 seconds pass
    And the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "This preview has expired"
    And the template "FATCA check" has not changed

  # B8, S-6 Rule A, X19 — Security: an apply in the turn that made the proposal is refused, with or without a reference
  Scenario: Apply in the same turn
    Given the model will preview a fix of the template "FATCA check"
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "Fix the FATCA check template and overwrite it"
    Then the lookup "fix_document_template" returned "only after the user replies"
    And the template "FATCA check" has not changed

  # C2 — Edge case: a made-up or copied "[removed]" reference from the model is ignored; the kept proposal applies
  Scenario: Bogus reference from the model
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" with the reference "[removed]"
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left

  # C3 — Edge case: two templates previewed in one turn; each is applied by its document id, the other stays unchanged
  Scenario: Two templates previewed in one turn
    Given the fund has the template "Second check" made from "fatca_broken"
    And the model will preview a fix of the template "FATCA check"
    And the model will preview a fix of the template "Second check"
    When Meera asks the Support Assistant "Fix both templates"
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the template "FATCA check" has the fixed file with 0 problems left
    And there is no before-fix copy of "Second check"

  # C3 — Error case: a template that was not previewed has no fix waiting, even though another does
  Scenario: Apply for a template that was not previewed
    Given the fund has the template "Second check" made from "fatca_broken"
    And the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix for "Second check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "no fix waiting for this template"
    And there is no before-fix copy of "Second check"

  # B8 — Happy path: the warning names the template's document ID, so the model has it in the confirm turn's history;
  # and apply with no document_id uses the one fix that is waiting
  Scenario: Apply with no document ID
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Then the overwrite warning names the document ID of "FATCA check"
    Given the model's next turn starts afresh
    And the model will apply the fix without a document ID
    When Meera asks the Support Assistant "Yes, Overwrite!"
    Then the template "FATCA check" has the fixed file with 0 problems left

  # B8 — Error case: two fixes waiting and no document_id: the model is asked which; nothing is written
  Scenario: Apply with no document ID, two fixes waiting
    Given the fund has the template "Second check" made from "fatca_broken"
    And the model will preview a fix of the template "FATCA check"
    And the model will preview a fix of the template "Second check"
    When Meera asks the Support Assistant "Fix both templates"
    Given the model's next turn starts afresh
    And the model will apply the fix without a document ID
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "More than one fix is waiting"
    And there is no before-fix copy of "FATCA check"
    And there is no before-fix copy of "Second check"

  # B8, E49 — Security: the user said "no" and the model (wrongly) calls apply: the app checks the user's own message,
  # so nothing is overwritten
  Scenario: Apply after a reply that is not a confirmation
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "no, leave it"
    Then the lookup "fix_document_template" returned "does not say"
    And the template "FATCA check" has not changed

  # B8, X19 — Security: preview and apply of the same template in one turn, while an earlier turn's proposal is kept:
  # the earlier proposal is not applied
  Scenario: Preview and apply in one turn with an earlier proposal kept
    Given the model will preview a fix of the template "FATCA check"
    When Meera asks the Support Assistant "Fix the FATCA check template"
    Given the model's next turn starts afresh
    And the model will preview a fix of the template "FATCA check"
    And the model will apply the fix for "FATCA check" without a reference
    When Meera asks the Support Assistant "yes, overwrite"
    Then the lookup "fix_document_template" returned "only after the user replies"
    And the template "FATCA check" has not changed
