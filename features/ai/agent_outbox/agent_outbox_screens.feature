# add-jarvis-outbox — Phase 2: the Outbox screens (card ④). Business rules H207-H211, E223-E236.
@outbox @ai @rack_test
Feature: The Outbox screens

  Background:
    Given Demo Capital has the outbox on
    And "Meera Iyer" is a company admin of "Demo Capital"
    And Demo Capital's Call 4 with 7 unpaid remittances
    And Meera has drafted capital call reminders for Call 4
    And "Meera Iyer" is signed in to the outbox

  Scenario: H207 The list shows the cards and the pending rows
    When Meera opens the Outbox
    Then the outbox cards read Pending 7, Held 0, Sent today 0, Failed 0
    And the page shows "Reminders drafted by AI"

  Scenario: H208 The preview is the real email and sends nothing
    When Meera previews the draft of "Arora Holdings"
    Then the email preview shows the note "Reminder" above the template text

  # E284 — on dev the owner previewed a call reminder whose call-notice PDF was not in storage: the frame showed an endless loader,
  # because the error rendered inside the app layout and the sandboxed frame runs no script to lift its loading cover
  Scenario: E284 A preview that cannot be built says why, without the app page
    Given the email of "Arora Holdings" cannot be built because an attached file is missing from storage
    When Meera previews the draft of "Arora Holdings"
    Then the email preview frame says "a document it attaches is missing from storage"
    And the preview is not drawn inside the app page

  Scenario: H209 Editing the note is saved and audited
    When Meera edits the note of "Arora Holdings" to "Please pay this week"
    Then the outbox page shows "Note saved."

  Scenario: H210 Hold and release
    When Meera holds the draft of "Arora Holdings"
    Then the draft of "Arora Holdings" is held
    When Meera releases the draft of "Arora Holdings"
    Then the draft of "Arora Holdings" is pending

  Scenario: H211 Discard from the popup
    When "Meera Iyer" discards the draft of "Arora Holdings" in the popup
    Then the draft of "Arora Holdings" is discarded

  Scenario: E223 Bulk hold
    When Meera holds the drafts of "Anil Kulkarni, Bhavna Shah"
    Then the response is a stream that removes the row and recounts the cards

  Scenario: E224 Bulk discard
    When Meera discards the drafts of "Anil Kulkarni, Bhavna Shah"
    Then the response is a stream that removes the row and recounts the cards
    And the draft of "Anil Kulkarni" is discarded
    And the draft of "Bhavna Shah" is discarded
    And the draft of "Arora Holdings" is still pending

  # E234 — with nothing waiting the Pending tab says what to do next
  Scenario: E234 An empty Outbox says to ask Jarvis
    When Meera discards the drafts of "Anil Kulkarni, Arora Holdings, Bhavna Shah, Bluepeak Capital, Iyer Ventures, Mehta & Sons, Nair Family Trust"
    And Meera opens the Outbox
    Then the outbox page shows "No drafts waiting. Ask Jarvis to draft reminders."

  Scenario: E225 Bulk over fifty is refused
    When Meera sends a bulk hold of 51 ids
    Then the outbox request is refused with "Select 50 or fewer."

  Scenario: E230 The email in the preview is sandboxed
    When Meera opens the draft of "Arora Holdings"
    Then the preview frame is sandboxed

  Scenario: E235 Pane queries stay bounded
    When the Pending pane is opened and its queries are counted
    Then the pane request ran at most 60 queries

  Scenario: E226 A discarded draft cannot be held
    Given the discarded draft of "Iyer Ventures"
    When Meera asks to hold the draft of "Iyer Ventures"
    Then the outbox request is refused with "This draft is closed."

  Scenario: E227 Concurrent note edits: the second sees the change
    Given "Arjun Rao" is a second company admin of "Demo Capital"
    When Meera and Arjun both open the note of "Arora Holdings" for editing
    And Arjun saves the note "Arjun's note" and then Meera saves the note "Meera's note"
    Then the outbox page shows "This draft was changed by someone else. Reload and try again."

  Scenario: E228 A draft past its expiry shows as expired before the job runs
    Given the draft of "Arora Holdings" expired 5 minutes ago
    When Meera opens the Outbox
    Then the draft of "Arora Holdings" is in the other tab as "Expired"

  Scenario: E229 Tabs load lazily, each only when opened
    When the Held pane is requested as a lazy frame
    Then the outbox page shows "Nothing here."

  Scenario: E231 Filter by batch
    When Meera filters the Outbox by batch "NOPE"
    Then the outbox page does not show "Arora Holdings"

  Scenario: E232 Search by investor
    When Meera searches the Outbox for "aro"
    Then the outbox page shows "Arora Holdings"
    And the outbox page does not show "Bluepeak Capital"

  Scenario: E233 A note with markup is shown as text
    When Meera edits the note of "Arora Holdings" to "<b>urgent</b>"
    Then the note "<b>urgent</b>" is shown as text

  Scenario: X214 A note with an amount is refused on edit
    When Meera edits the note of "Arora Holdings" to "pay ₹10 lakh"
    Then the outbox page shows "Notes cannot contain links, contact details, bank details or amounts."

  Scenario: E236 The draft page's queries stay bounded with forty audits
    Given 40 audits exist on the draft of "Arora Holdings"
    When the draft page of "Arora Holdings" is opened and its queries are counted
    Then the pane request ran at most 60 queries
