# Spec Delta

## ADDED Requirements

### Requirement: Briefing events are noticed in the background
The system SHALL, every 15 minutes, record briefing events for firms with Jarvis enabled and the kind switched on: overdue capital calls with money outstanding, expired investor KYCs, large remittance payments (not backdated more than 2 days), and documents added to a fund, call, distribution or KYC (not templates or generated, grouped per record per hour). Each event SHALL be recorded once, hold only a record reference and time, be kept 7 days, and a run SHALL record at most 200 per firm.

#### Scenario: Overdue call noticed once
- **WHEN** Call 4 of Fund II was due on 17/12/2026, has ₹4,20,00,000 outstanding, and the check runs on 18/12/2026 and again 15 minutes later
- **THEN** one "call overdue" event exists for Call 4

#### Scenario: Large payment at the threshold
- **WHEN** the firm's large-payment amount is ₹1,00,00,000 and a payment of exactly ₹1,00,00,000 is entered with today's date
- **THEN** a "large payment" event is recorded for it

#### Scenario: Backdated payment ignored
- **WHEN** a payment of ₹2,00,00,000 dated 5 days ago is entered today
- **THEN** no event is recorded

#### Scenario: Kind switched off
- **WHEN** the firm has "new documents" switched off and 9 documents are added to Fund II
- **THEN** no document event is recorded

#### Scenario: Generated documents ignored
- **WHEN** 40 remittance notices are generated from a template on Call 4
- **THEN** no document event is recorded for them

### Requirement: Briefing card and Brief me
The system SHALL show, when a user opens the Jarvis panel, the briefing events since that user last heard or dismissed a briefing (at most 7 days back), of kinds still switched on, on records the user can open, with figures read at that moment; at most 20 listed and 5 spoken. The system SHALL NOT play audio until the user presses Brief me, asks for it, or starts a stage session. Hearing or dismissing SHALL mark the events heard for that user only.

#### Scenario: Card waiting
- **WHEN** Meera opens Jarvis on 18/12/2026 08:30 and two events she can open were recorded since 17/12/2026 18:05
- **THEN** the card reads "2 things since 17/12/2026 18:05" with one line per event and no sound plays

#### Scenario: Brief me
- **WHEN** Meera presses Brief me
- **THEN** Jarvis reads the briefing from figures read now ("six investors owe 3 crore") and a later panel open shows no card

#### Scenario: Record the user cannot open
- **WHEN** an event concerns a fund Meera has no access to
- **THEN** it is neither listed nor spoken

#### Scenario: More than the caps
- **WHEN** 26 events are unheard
- **THEN** 20 are listed with "and 6 more" and Jarvis speaks 5 and says the rest are on screen

#### Scenario: Dismiss
- **WHEN** Meera presses Dismiss
- **THEN** nothing is spoken and the events are not listed for Meera again, while Arjun still sees them

### Requirement: Firm briefing switches
The system SHALL let a firm admin switch each briefing kind on or off and set the large-payment amount (greater than 0) on the Jarvis house rules page, all kinds off by default, with each change recorded in the house-rules history.

#### Scenario: Switch on with an amount
- **WHEN** Arjun switches on large payments with ₹1,00,00,000 and saves
- **THEN** the change is saved and shown in the history with who and when

#### Scenario: Zero amount refused
- **WHEN** Arjun saves a large-payment amount of 0
- **THEN** the form shows "Large payment must be more than 0" and nothing is saved

### Requirement: Charts drawn in step with speech
The system SHALL draw a Jarvis chart point by point in its x order, revealing a point when its x label is spoken in Jarvis's transcript and otherwise at a steady pace, so the chart is complete within 6 seconds of appearing. With reduced motion requested or speaking switched off the chart SHALL be drawn at once. The figures drawn SHALL be the same as the fully drawn chart.

#### Scenario: Point revealed when spoken
- **WHEN** a bar chart of Calls 1–4 appears and Jarvis says "Call 3 is the largest"
- **THEN** bars for Calls 1 to 3 are visible before Call 4

#### Scenario: Nothing spoken about the points
- **WHEN** Jarvis's words mention no x label
- **THEN** all points are drawn within 6 seconds

#### Scenario: Reduced motion
- **WHEN** the browser requests reduced motion
- **THEN** the chart is drawn complete at once

### Requirement: IC deck by voice
The system SHALL let Jarvis build a deck of 1 to 3 slides from tables, comparison tables, charts or tiles that Jarvis showed in the same session, copying the figures and the system-written headers from the session's looked-up rows at build time. The system SHALL refuse a deck when the session has no such answers, and SHALL build at most three slides when more are asked for.

#### Scenario: Three slides
- **WHEN** Meera has seen three answers and says "make three slides for IC"
- **THEN** a Draft deck with three slides is created and Jarvis says it is ready to review

#### Scenario: No answers yet
- **WHEN** the session has no answers on screen and Meera asks for slides
- **THEN** no deck is created and Jarvis says "I make slides only from answers in this sitting — ask me the questions first."

#### Scenario: Lookup no longer held
- **WHEN** a slide names a lookup the session no longer holds
- **THEN** that slide is left out and Jarvis is told which

### Requirement: Deck review and export
The system SHALL show a deck only to the user who built it, let that user edit slide titles (1 to 80 characters) but not figures, and unlock PowerPoint download and print only after the user marks the deck reviewed. Editing a title of a reviewed deck SHALL return it to Draft. The system SHALL NOT offer any way to send or share a deck. Decks SHALL be deleted with the firm's Jarvis retention.

#### Scenario: Review unlocks downloads
- **WHEN** Meera marks her deck reviewed
- **THEN** "Reviewed by Meera Iyer" with the time is shown and Download PowerPoint and Print / PDF are enabled

#### Scenario: Edit after review
- **WHEN** Meera changes a slide title of a reviewed deck
- **THEN** the deck is Draft again and downloads are locked

#### Scenario: Another user
- **WHEN** Arjun opens Meera's deck link
- **THEN** he is refused with "You are not authorized to perform this action."

#### Scenario: Long title
- **WHEN** Meera saves an 81-character title
- **THEN** the page shows "Slide titles can be at most 80 characters" and the old title stays

### Requirement: Stage mode
The system SHALL offer a full-screen Jarvis stage view only to users of firms that a CapHive super admin has marked allowed on stage, SHALL show the firm's name as a demo-firm label at all times, SHALL show only the latest table, chart or tiles with enlarged captions, SHALL read any waiting briefing when the presenter starts the session, and SHALL not offer opening records or highlighting in stage mode. Changing the allowed-on-stage switch SHALL record a security event.

#### Scenario: Demo firm on stage
- **WHEN** Priya opens stage mode for Demo Capital, which is allowed on stage
- **THEN** the full-screen view shows "Demo firm · Demo Capital" and starting reads the briefing

#### Scenario: Real firm refused
- **WHEN** a user of a firm not allowed on stage opens the stage address
- **THEN** they see "Stage mode is for firms CapHive has allowed on stage." and no session starts

#### Scenario: Navigation off on stage
- **WHEN** Jarvis asks to open a record during a stage session
- **THEN** nothing opens and Jarvis is told opening records is off on stage

### Requirement: Open a record by voice
The system SHALL let Jarvis open the page of a fund, capital call, capital commitment, capital distribution, investor or investor KYC only when that record's id appeared in a lookup of the same session and the user is allowed to view it; the system SHALL build the address itself. Otherwise nothing SHALL open and Jarvis SHALL be told why.

#### Scenario: Open Call 4
- **WHEN** Call 4 appeared in a lookup this session and Meera says "open Call 4"
- **THEN** the Call 4 page opens and the Jarvis session continues

#### Scenario: Id not from this session
- **WHEN** Jarvis asks to open a capital call id that no lookup in this session returned
- **THEN** nothing opens and Jarvis says it can only open records from this conversation's answers

#### Scenario: No access
- **WHEN** the record appeared in a lookup but Meera can no longer view it
- **THEN** nothing opens and Jarvis says "I can't open that for you."

### Requirement: Highlight a named part of the page
The system SHALL let Jarvis ring a part of the current page only by a key from a fixed server-side list for that page type; the browser SHALL locate it only by that key, never by a selector supplied by the model, and the ring SHALL clear after 4 seconds.

#### Scenario: Known key
- **WHEN** Meera is on Call 4's page and says "show me the outstanding"
- **THEN** the Outstanding card is ringed for 4 seconds

#### Scenario: Unknown key
- **WHEN** Jarvis asks to highlight "delete-button" on Call 4's page
- **THEN** nothing is ringed and Jarvis says there is nothing called that to point to

### Requirement: Session carries over page changes
The system SHALL keep a floating-panel Jarvis session alive, with its microphone and connection, when the user moves to another page inside the app without a full reload, and SHALL tell Jarvis the new page's record only after checking the user can view it. After a full page load the system SHALL end the session and offer to resume it for 2 minutes, resuming only on the user's click and counting the resume against the session's reconnect cap.

#### Scenario: Link clicked mid-session
- **WHEN** Meera clicks a link to Fund II while Jarvis is listening
- **THEN** the session continues on the Fund II page and "this fund" refers to Fund II

#### Scenario: Full reload
- **WHEN** the page reloads fully during a session
- **THEN** the session's microphone is released and a "Resume Jarvis" button is shown for 2 minutes

#### Scenario: Resume after the cap
- **WHEN** Meera clicks Resume Jarvis after the session's reconnects are used up
- **THEN** she sees "Jarvis has reconnected too many times in this session — start a new one."
