# Spec Delta — ai/whatsapp-conversations-review

## Purpose
Lets a fund manager read every WhatsApp conversation investors had with its LP Assistant, as a full
transcript, without seeing anything said to another fund manager.

## ADDED Requirements

### Requirement: Conversations are listed on the LP Assistant's page
The LP Assistant's page SHALL have a "WhatsApp conversations" tab listing that assistant's WhatsApp
conversations, newest first, with the investor, the user, when it started, the number of messages and
the last message. Only users who may manage that assistant SHALL see the tab, and it SHALL list only that
assistant's conversations. The list SHALL be searchable by investor or user name and filterable by
period, last 30 days by default.

#### Scenario: Conversations listed
- **WHEN** Meera opens Alpha Capital's LP Assistant › WhatsApp conversations
- **THEN** she sees Priya's conversation of Dec 6, 2026 with 6 messages and the last message "Any payments pending from my side?"

#### Scenario: Another fund manager's conversations
- **WHEN** a company admin of Beta Partners opens the address of Priya's Alpha Capital transcript
- **THEN** access is refused

#### Scenario: What the investor asked another fund manager
- **WHEN** Priya asked both Alpha Capital and Beta Partners, and Meera opens Alpha Capital's tab
- **THEN** only the Alpha Capital conversation is listed, and its menu shows only "Alpha Capital"

#### Scenario: No access
- **WHEN** a user who may not manage the LP Assistant opens the tab's address
- **THEN** access is refused

### Requirement: A transcript shows both sides in order
Opening a conversation SHALL show every saved message in order with its time and sender (the user or the
bot). A fund-manager menu SHALL be shown as "Fund-manager menu · <user> chose <this fund manager>", never
listing other fund managers. The phone number SHALL be shown masked to its last 4 digits. Nothing on the
transcript SHALL change data.

#### Scenario: Transcript
- **WHEN** Meera opens Priya's conversation
- **THEN** she sees Priya's question, "Fund-manager menu · Priya chose Alpha Capital", Priya's choice and the answer, with times, and the number as "+91 ••••••5878"
