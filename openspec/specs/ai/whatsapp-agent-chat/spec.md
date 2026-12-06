# ai/whatsapp-agent-chat Specification

## Purpose

Lets investors chat with their fund manager's AI assistant on WhatsApp: questions are answered
straight away in one conversation, an assistant or an option the assistant offers is chosen by
tapping an interactive list or reply button (typed numbers and names keep working), and answers
are laid out to read well on a phone.

## Requirements

### Requirement: Choices are sent as interactive WhatsApp messages
When the WhatsApp chat offers the investor a set of choices, the system SHALL send them as a
WhatsApp reply-button message when there are 2 or 3 choices and as a WhatsApp list message when
there are 4 to 10 choices. With fewer than 2 or more than 10 choices the system SHALL send them as
numbered text ("1 - …") followed by "Reply with the number." List rows SHALL be in the same order
as the numbered text would be.

#### Scenario: Three choices become reply buttons
- **WHEN** the chat offers the choices "Capital calls", "Distributions" and "Statement"
- **THEN** the investor receives one reply-button message with those three buttons, in that order

#### Scenario: Six choices become a list
- **WHEN** the chat offers six choices
- **THEN** the investor receives one list message with six rows, in the offered order

#### Scenario: Eleven choices fall back to numbered text
- **WHEN** the chat offers eleven choices
- **THEN** the investor receives a text message listing them as "1 - …" to "11 - …" followed by "Reply with the number."

#### Scenario: WhatsApp rejects the interactive message
- **WHEN** the provider refuses a list or button message
- **THEN** the same choices are sent as numbered text and the refusal is logged

### Requirement: Choice titles respect WhatsApp's limits
A list row title SHALL be at most 24 characters and a reply-button title at most 20 characters;
a longer choice SHALL be shortened, ending in "…". When a list row's title was shortened, its
description SHALL carry the full choice text, cut to 72 characters. Titles within one message SHALL
be unique; when shortening makes two titles equal, the system SHALL make them distinct. A list's
button text SHALL be at most 20 characters.

#### Scenario: Long name in a list
- **WHEN** a list includes "Domestic Opportunities Advisors"
- **THEN** its row title is at most 24 characters ending in "…" and its description is "Domestic Opportunities Advisors"

#### Scenario: Two choices shorten to the same title
- **WHEN** two choices share their first 24 characters
- **THEN** their row titles in the list differ

### Requirement: The assistant menu is interactive and named by fund manager
When more than one assistant is available, the system SHALL offer one choice per assistant: an LP
Assistant named by its fund manager, the Support Assistant as "Platform support", with the list
button text "Choose", following the interactive-message rule above. Only assistants whose fund
manager has WhatsApp switched on SHALL be offered. With one available assistant there SHALL be no
menu. Typing a choice's number, or its full name ignoring case, SHALL select it; typing "menu" SHALL
restart the conversation. There SHALL be no fund menu: the LP Assistant answers about all of the
investor's funds with that fund manager, as the web chat does.

#### Scenario: Investor taps a fund manager in the list
- **WHEN** an investor with LP Assistants at four fund managers taps "Beta Partners" in the list
- **THEN** Beta Partners' assistant is selected

#### Scenario: Investor types a fund manager's number
- **WHEN** the investor replies "2" to the list
- **THEN** the second fund manager in the list is selected

#### Scenario: Fund manager without WhatsApp
- **WHEN** an investor's second fund manager has WhatsApp switched off
- **THEN** no menu is shown and the first fund manager's assistant answers

### Requirement: A question is answered in one conversation
The first question SHALL be answered as soon as the assistant is known; a question sent before an
assistant is chosen SHALL be held and answered once it is, and a question typed at the menu instead
of a choice SHALL replace the held one and re-offer the menu. A greeting alone SHALL get the LP
Assistant's welcome with three starter questions to tap ("My commitments", "Payments due", "Latest
statement"), each reaching the assistant as the full question. Every later question SHALL continue
the same conversation. A message that is only a goodbye ("thanks", "bye", "done") SHALL end it; the
same words inside a question SHALL NOT.

#### Scenario: Question answered straight away
- **WHEN** an investor with one fund manager sends "What is my commitment?"
- **THEN** the assistant answers it, with no menu

#### Scenario: Question held for the choice
- **WHEN** an investor with two fund managers sends "How many funds am I invested in?" and taps "Beta Partners"
- **THEN** Beta Partners' assistant answers "How many funds am I invested in?"

#### Scenario: Follow-up question
- **WHEN** the investor asks a second question after the first answer
- **THEN** it is answered in the same conversation, with no menu

#### Scenario: Goodbye word inside a question
- **WHEN** the investor sends "Is my payment done?"
- **THEN** the assistant answers it

### Requirement: Messages are delivered reliably
A message delivered twice by the provider SHALL be answered once. Messages a user sends while an
answer is on its way SHALL be answered one at a time, in the order sent. A message with no text
(voice note, image) SHALL get "I can only read text messages for now. Please type your question." An
answer that fails SHALL get "Sorry, something went wrong while answering that. Please try again in a
minute." A number on no user's profile SHALL get one reply a day saying it isn't linked to an account.

#### Scenario: Duplicate delivery
- **WHEN** the provider posts the same message twice
- **THEN** the assistant is asked once

#### Scenario: Messages while an answer is on its way
- **WHEN** the investor sends two messages while an earlier answer is being worked out
- **THEN** both are answered afterwards, in the order sent

### Requirement: Answers read well on a phone
On WhatsApp the LP Assistant SHALL lead with the direct answer and its key figure in bold, then short
"Label: value" lines, one block per fund, exact amounts in the fund's currency and dates as
"Aug 19, 2026". Tables SHALL become one card per row and list items "•" bullets. An answer over
4,096 characters SHALL be sent as several messages split between paragraphs, with nothing cut off.

#### Scenario: Long answer
- **WHEN** the answer is two paragraphs of 3,000 characters
- **THEN** the investor receives two messages that together hold the whole answer

### Requirement: The assistant can offer choices on WhatsApp
On WhatsApp only, the assistant SHALL be instructed that when it needs the investor to choose, it
ends its answer with a section headed "Options" containing one bullet per choice. The system SHALL
remove that section from the answer, send the rest of the answer as text, and then offer the
bullets as choices. If the section has fewer than 2 or more than 10 bullets, the system SHALL send
the answer unchanged with the bullets as plain text and offer no choices. The web chat SHALL be
unaffected.

#### Scenario: Assistant offers two options
- **WHEN** the assistant answers "Fund 1 has 3 capital calls and 2 distributions." followed by an Options section with "Show capital calls for Fund 1" and "Show distributions for Fund 1"
- **THEN** the investor receives the text "Fund 1 has 3 capital calls and 2 distributions." without the Options section
- **AND** then a reply-button message with those two options

#### Scenario: Options section with a single bullet
- **WHEN** the assistant's Options section has one bullet
- **THEN** the investor receives the whole answer as text, including that bullet, and no buttons

#### Scenario: Web chat answer is unchanged
- **WHEN** the same assistant answers in the web chat
- **THEN** no WhatsApp option instruction is added to its prompt

### Requirement: A selected option reaches the assistant in full
When the investor taps one of the choices the assistant offered, or types its number or its full
text ignoring case, the system SHALL send the full option text to the assistant as the investor's
message. Any other message SHALL be treated as a new question, and the offered choices SHALL be
forgotten after the next message either way.

#### Scenario: Investor taps an option
- **WHEN** the investor taps the button for "Show capital calls for Fund 1"
- **THEN** the assistant receives "Show capital calls for Fund 1" as the investor's message

#### Scenario: Investor types the option number
- **WHEN** the investor replies "2" after the assistant offered two options
- **THEN** the assistant receives the second option's full text

#### Scenario: Investor asks something else
- **WHEN** the investor replies "what is my IRR?" after the assistant offered options
- **THEN** the assistant receives "what is my IRR?"
- **AND** a later reply of "1" is sent to the assistant as "1"

#### Scenario: Tapped title was shortened
- **WHEN** the investor taps a row whose title was shortened
- **THEN** the assistant receives the option's full text, not the shortened title

### Requirement: Interactive replies are read from the provider's webhook
The system SHALL treat an inbound WhatsApp message carrying a list reply or a button reply as the
investor selecting the reply's title, whether or not the message also has text. The system SHALL
log the raw reply payload of each such message.

#### Scenario: List reply without text
- **WHEN** the webhook receives a message whose list reply has the title "Delta Advisors" and whose text is empty
- **THEN** the chat handles it as the investor choosing "Delta Advisors"

#### Scenario: Button reply
- **WHEN** the webhook receives a message with a button reply titled "Distributions"
- **THEN** the chat handles it as the investor choosing "Distributions"
