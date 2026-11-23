# ai/whatsapp-agent-chat Specification

## Purpose

Lets investors chatting with the AI assistant on WhatsApp choose an assistant, a fund, or an
option the assistant offers by tapping an interactive list or reply button, while typed numbers
and names keep working.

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
- **WHEN** the chat offers six fund choices
- **THEN** the investor receives one list message with six rows, in the offered order

#### Scenario: Eleven choices fall back to numbered text
- **WHEN** the chat offers eleven fund choices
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

#### Scenario: Long fund name in a list
- **WHEN** a fund list includes "Domestic Opportunities Fund (INR)"
- **THEN** its row title is at most 24 characters ending in "…" and its description is "Domestic Opportunities Fund (INR)"

#### Scenario: Two choices shorten to the same title
- **WHEN** two choices share their first 24 characters
- **THEN** their row titles in the list differ

### Requirement: Assistant and fund menus are interactive
The assistant menu SHALL be offered as choices with the list button text "Choose", and the fund
menu as choices with the list button text "Choose fund", following the interactive-message rule
above. Selecting a fund SHALL reply "Great! I'll answer your questions about *<fund name>*. What
would you like to know?" Typing a choice's number, or its full name ignoring case, SHALL select it
as before; typing "menu" SHALL restart the conversation.

#### Scenario: Investor taps a fund in the list
- **WHEN** an investor with six accessible funds taps the row for "One (INR)" in the fund list
- **THEN** that fund is selected and the investor receives "Great! I'll answer your questions about *One (INR)*. What would you like to know?"

#### Scenario: Investor types a fund number
- **WHEN** the investor replies "2" to the fund list
- **THEN** the second fund in the list is selected

#### Scenario: Investor types a fund name
- **WHEN** the investor replies "one (inr)" to the fund list
- **THEN** the fund "One (INR)" is selected

#### Scenario: Investor taps the investment assistant
- **WHEN** an investor with two assistants taps "Investment queries" in the assistant list
- **THEN** the LP assistant is selected and the fund choice follows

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
- **WHEN** the webhook receives a message whose list reply has the title "One (INR)" and whose text is empty
- **THEN** the chat handles it as the investor choosing "One (INR)"

#### Scenario: Button reply
- **WHEN** the webhook receives a message with a button reply titled "Distributions"
- **THEN** the chat handles it as the investor choosing "Distributions"
