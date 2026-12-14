# Spec Delta — ai/whatsapp-agent-chat

## ADDED Requirements

### Requirement: The user's own WhatsApp switch decides
The system SHALL answer on WhatsApp only as a login whose own *WhatsApp* profile setting is on. When
every login on the number has it off, the system SHALL reply "WhatsApp is turned off in your CapHive
profile. Turn it on under My profile to chat with the assistant here." and SHALL NOT pass the message
to any assistant. The investor access's WhatsApp setting SHALL NOT be checked for the assistant.

#### Scenario: WhatsApp off in the profile
- **WHEN** Priya's only login has WhatsApp off and she sends a question
- **THEN** she receives the "WhatsApp is turned off in your CapHive profile" message and no assistant is asked

#### Scenario: Investor access WhatsApp off
- **WHEN** Priya's login has WhatsApp on but her investor access at Alpha Capital has WhatsApp off
- **THEN** her question is answered by Alpha Capital's assistant

### Requirement: Every login on a number is the same person
When a WhatsApp number is on more than one login with WhatsApp on, the system SHALL offer the assistants
of all of them and SHALL answer as the login whose access the chosen assistant belongs to. When two
logins have access at the same fund manager, each SHALL be a separate choice labelled
"<fund manager> · <investor name>". Messages from one number SHALL be answered one at a time, in the
order sent, whichever login they are answered as.

#### Scenario: Two logins at two fund managers
- **WHEN** a number is on a login with access at Alpha Capital and a login with access at Beta Partners, and the sender taps "Beta Partners"
- **THEN** the question is answered by Beta Partners' assistant as the second login

#### Scenario: Two logins at the same fund manager
- **WHEN** both logins on a number have access at Alpha Capital
- **THEN** the menu offers "Alpha Capital · Kumar Family Office" and "Alpha Capital · Priya Sharma"

### Requirement: A conversation belongs to one fund manager and one login
A WhatsApp conversation SHALL hold the messages of one assistant and one login. Choosing a different
assistant or login after a question was answered SHALL start a new conversation, and the question, menu
and choice that led to it SHALL move to the new conversation.

#### Scenario: Switching fund manager
- **WHEN** Priya has asked Alpha Capital's assistant a question, types "menu" and picks Beta Partners
- **THEN** the Alpha Capital conversation keeps only what was said to Alpha Capital, and a new Beta Partners conversation holds the menu, her choice and what follows

### Requirement: The LP Assistant on WhatsApp is limited
On WhatsApp, a question to the LP Assistant longer than 2,000 characters SHALL get "Question is too
long (2,000 characters at most)", and a question beyond the 50th of the day for that login and that
fund manager's assistant SHALL get "You've reached today's limit of 50 questions. Please try again
tomorrow or contact support." Neither SHALL reach the assistant. Menu choices, "STOP" and goodbyes
SHALL NOT count as questions.

#### Scenario: Fifty-first question
- **WHEN** the investor has asked Alpha Capital's assistant 50 questions today and asks another
- **THEN** the investor receives the daily-limit message and the assistant is not asked

#### Scenario: Question too long
- **WHEN** the investor sends a 2,001-character question
- **THEN** the investor receives the too-long message and the assistant is not asked

### Requirement: STOP is answered with the way to stop
A message that is only "STOP" (any case) SHALL get "To stop WhatsApp messages, turn off WhatsApp in your
CapHive profile." and SHALL NOT reach the assistant or change any setting. "STOP" inside a longer
message SHALL be treated as a question.

#### Scenario: STOP
- **WHEN** Priya sends "stop"
- **THEN** she receives "To stop WhatsApp messages, turn off WhatsApp in your CapHive profile."

#### Scenario: STOP inside a sentence
- **WHEN** Priya sends "stop the reminder for call 3"
- **THEN** it is treated as a question

### Requirement: Every message the bot sends is saved
Every WhatsApp message the system sends in a conversation — menus with their choices, the welcome,
apologies, limit messages and answers — SHALL be saved in that conversation in the order sent, and
every message the user sends, including a tapped choice, SHALL be saved as theirs. Saved menus and
system messages SHALL NOT be given to the assistant as earlier answers.

#### Scenario: Menu saved
- **WHEN** an investor with two fund managers sends a question, receives the fund-manager menu and taps Alpha Capital
- **THEN** Alpha Capital's conversation holds the question, the menu, the choice and the answer, in that order

#### Scenario: Menu not in the assistant's history
- **WHEN** the investor taps a choice and the held question is answered
- **THEN** the assistant's conversation history holds the question but not the menu

### Requirement: The welcome says the fund manager can see the conversation
The LP Assistant's WhatsApp welcome SHALL end with "<fund manager> can see this conversation."

#### Scenario: Welcome
- **WHEN** Priya sends "hi" to Alpha Capital's assistant
- **THEN** the welcome ends with "Alpha Capital can see this conversation."
