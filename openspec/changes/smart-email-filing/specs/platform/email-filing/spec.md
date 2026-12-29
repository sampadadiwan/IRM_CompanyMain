# Spec Delta

## Purpose

Lets a firm send, forward or reply to an email so that it and its files are saved against the right CapHive record, and shows staff every email that could not be placed with certainty.

## ADDED Requirements

### Requirement: Each firm can have one filing address
The system SHALL let a company admin choose the name part of one address for the firm. The name MUST be unique across firms and MUST NOT match a deal's address or the shape of a record address. The new addresses SHALL be offered only where incoming email verification is enforced.

#### Scenario: Choose a firm address
- **WHEN** an admin saves the name `acme`
- **THEN** the firm's filing address is `acme@` followed by the incoming email domain

#### Scenario: Name not available
- **WHEN** an admin saves a name another firm or a deal uses, or one that is not allowed
- **THEN** it is refused with the reason

#### Scenario: Verification not enforced
- **WHEN** incoming email verification is not enforced in this environment
- **THEN** no filing addresses are shown and nothing is filed automatically

### Requirement: Every recipient line is read
The system SHALL recognise a filing address in To, CC or BCC, and SHALL save the email once per distinct record or firm addressed.

#### Scenario: Address in CC or BCC
- **WHEN** a filing address is only in CC or BCC
- **THEN** the email is handled as if it were in To

#### Scenario: Repeat delivery
- **WHEN** the same email is delivered again
- **THEN** no second copy is saved

### Requirement: Firm address files only on a certain match
Email to the firm address SHALL be filed automatically only when the sender is verified as staff of that firm, exactly one stakeholder matches an address in the email, and that staff member may see the record. A shared email domain MUST NOT file an email by itself.

#### Scenario: One stakeholder
- **WHEN** staff forward an email whose original sender is a contact of exactly one stakeholder
- **THEN** it is filed to that stakeholder

#### Scenario: KYC mentioned
- **WHEN** the subject or a file name mentions KYC and the matched stakeholder has exactly one KYC
- **THEN** it is filed to that KYC

#### Scenario: Not certain
- **WHEN** any condition is not met
- **THEN** the email waits in Needs Filing with the reason and any suggestions

### Requirement: Record addresses file directly
The system SHALL give a stakeholder, KYC, commitment or fund an address with an unguessable code. Email to it SHALL be filed to that record. Replacing the address SHALL stop the old one from filing.

#### Scenario: Email to a record address
- **WHEN** anyone emails a record's current address
- **THEN** the email and its files are saved to that record

#### Scenario: Replaced or guessable address
- **WHEN** an email is sent to a replaced address or an old-style address without a code
- **THEN** it waits in Needs Filing with that record suggested

### Requirement: Staff can file and move emails
The system SHALL show company admins every waiting email of their firm, and other staff only those they sent in. A permitted user SHALL be able to file a waiting email or move a filed one, with its files, to a record they may see in the same firm.

#### Scenario: File from the list
- **WHEN** staff choose a suggestion or a record
- **THEN** the email and its files are saved there and leave the list

#### Scenario: Move
- **WHEN** staff move a filed email
- **THEN** the email and its files are on the new record only

#### Scenario: Not permitted
- **WHEN** a user tries to view, file or move an email or record they may not see
- **THEN** it is refused and nothing changes

### Requirement: Staff are told what happened
The system SHALL send verified staff senders one confirmation per saved email, saying where it was filed or that it needs filing. It MUST NOT email anyone else, or answer automatic messages.

#### Scenario: Confirmation
- **WHEN** an email from verified staff is saved
- **THEN** they get one confirmation with a link that requires sign-in

#### Scenario: No confirmation
- **WHEN** the sender is not verified staff, or the message is automatic
- **THEN** no confirmation is sent

### Requirement: Replies are saved only when chosen
A KYC, fund, capital call or distribution custom notification SHALL have a "Save replies to the record" option, off by default. Only when it is on SHALL the reply address include that record's address, alongside the usual reply address. For a capital call or distribution notice, the record is the investor's commitment.

#### Scenario: Option on
- **WHEN** a notification with the option on is sent
- **THEN** replies go to the usual address and to the record

#### Scenario: Option off
- **WHEN** the option is off, or not offered for that notification
- **THEN** the reply address is unchanged
