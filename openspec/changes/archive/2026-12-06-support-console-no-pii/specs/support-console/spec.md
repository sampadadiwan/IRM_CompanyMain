# Spec Delta

## ADDED Requirements

### Requirement: Personal values reach the assistant only as stand-ins
In a conversation with personal data hidden, before a lookup's result reaches the assistant, the system SHALL replace every value of a personal
field (name, email, phone, PAN, Aadhaar, bank account, IFSC, address, date of birth, other identity
number) with a stand-in naming the kind of value and a code. The same value SHALL get the same code
within one conversation and a different code in another conversation, and the code SHALL NOT be
reversible by the assistant. Each stand-in SHALL carry only these facts: whether a value is present,
its length, whether its format is valid for its kind, and a second code for the value after trimming
spaces and ignoring case. A field whose name looks personal but that is not in the personal-fields
list SHALL be treated as personal. This applies equally to fields of other entities the client's
records refer to, such as an investor's LP firm.

#### Scenario: KYC PAN shown as a stand-in
- **WHEN** the assistant looks up KYC 501 whose PAN is `ABCPM1234K`
- **THEN** the assistant receives `‹PAN·…›` with present, length 10 and valid format, and never `ABCPM1234K`

#### Scenario: Duplicate PAN is visible
- **WHEN** KYC 501 and KYC 502 hold the same PAN and both are returned
- **THEN** both carry the same stand-in code

#### Scenario: Value differing only by spaces and case
- **WHEN** KYC 503's PAN is ` abcpm1234k` and KYC 501's is `ABCPM1234K`
- **THEN** their stand-in codes differ and their tidied codes are equal

#### Scenario: Another conversation gets other codes
- **WHEN** the same PAN is looked up in two different conversations
- **THEN** the stand-in codes differ between the conversations

#### Scenario: Figures and statuses are unchanged
- **WHEN** a lookup returns only amounts, statuses, dates and ids
- **THEN** the assistant receives exactly the values the database returned

#### Scenario: Unlisted personal-looking field
- **WHEN** a release adds a field named `nominee_name` that is not in the personal-fields list
- **THEN** its values reach the assistant as stand-ins

### Requirement: Personal fields can only be used in lookups in ways that do not reveal them
In a conversation with personal data hidden, the system SHALL refuse, before it runs, a lookup that uses a personal field
other than by: returning it, whole, trimmed, with its case changed or joined with other personal fields (always shown as a
stand-in); testing it for blank or not blank; comparing it for equality or inequality with another personal field; matching
it against a list of another personal field; counting it; or grouping by it. Searching by pattern, range or part, sorting by
it (in window functions too), transforming it in any other way, and comparing or mixing it with a typed value or with a
field that is not personal SHALL be refused, with a reason telling the assistant to compare, count or use the record id
instead. A returned column whose source cannot be traced SHALL be refused.

#### Scenario: Search by pattern refused
- **WHEN** the assistant submits `SELECT id FROM investor_kycs WHERE entity_id = 18 AND full_name LIKE 'Anil%'`
- **THEN** the lookup is refused with "personal field used to search" and nothing runs

#### Scenario: Part of a value refused
- **WHEN** the assistant selects `SUBSTRING(PAN, 1, 5)` from investor_kycs
- **THEN** the lookup is refused with "personal field transformed"

#### Scenario: Renamed through a sub-query
- **WHEN** the assistant selects `x.e` from `(SELECT primary_email AS e FROM investors WHERE entity_id = 18) x`
- **THEN** `e` reaches the assistant as an email stand-in

#### Scenario: Sorting refused
- **WHEN** the assistant orders investors by `investor_name`
- **THEN** the lookup is refused with "personal field used to sort"

#### Scenario: Duplicate search allowed
- **WHEN** the assistant groups the client's KYCs by PAN having more than one row
- **THEN** the lookup runs and each group's PAN is a stand-in

#### Scenario: Blank check allowed
- **WHEN** the assistant counts KYCs whose bank account is blank or missing
- **THEN** the lookup runs and returns the count

### Requirement: Free-text fields follow their group
Every free-text and structured-data field SHALL be in one of three groups, applied in conversations with personal data hidden: safe (figures
kept; recognised emails, PAN, Aadhaar, IFSC codes and names blanked), cleaned (as safe, and phone and bank numbers blanked
too), or never shown.
A free-text or structured-data field in no group SHALL be never shown. A lookup returning a never-shown
field SHALL be refused with "text field not readable". In a provider reply, only the listed non-personal
keys (such as status, error code and reason) SHALL be readable. The keys of a record's custom fields
SHALL be readable, and a custom field's value SHALL be readable only when its key does not look
personal, cleaned like a cleaned field.

#### Scenario: Import error text cleaned
- **WHEN** an import's error text is "Row 14: investor Anil Mehta (anil@gmail.com) not found"
- **THEN** the assistant receives "Row 14: investor ‹NAME› (‹EMAIL›) not found"

#### Scenario: Raw verification reply refused
- **WHEN** the assistant selects a KYC's raw PAN verification reply
- **THEN** the lookup is refused with "text field not readable"

#### Scenario: Status inside a provider reply readable
- **WHEN** the assistant reads the status key of a KYC's PAN verification reply
- **THEN** the status is returned

#### Scenario: Ungrouped text field
- **WHEN** a release adds a text field that is in no group
- **THEN** a lookup returning it is refused with "text field not readable"

#### Scenario: Custom field with a personal-looking key
- **WHEN** the assistant reads the custom field `father_name` of an investor
- **THEN** the lookup is refused with "text field not readable"

### Requirement: A last check catches personal values that slipped through
In a conversation with personal data hidden, after stand-ins are applied, the system SHALL scan every text value going to the
assistant, including error messages, and replace each match with a marker of its kind. Emails, PAN, Aadhaar numbers written in groups of four, IFSC codes
and the full names of the client's investors, KYCs and users SHALL be matched everywhere; phone, bank account, US social
security and employer numbers and unspaced Aadhaar numbers only in cleaned fields and error messages, so figures and payment references are kept. A value that is only a number SHALL
never be changed. The client's own name, its fund names and its portfolio company names SHALL NOT count as personal names. A
match in a safe or cleaned field is expected and SHALL raise no alert. A match in any other field SHALL record the lookup as
flagged with reason "personal data caught: <field>", and CapHive super users SHALL get an in-app alert naming the field and the
client.

#### Scenario: Amounts are untouched
- **WHEN** a lookup returns a total of 1000000000.0000 and a payment reference "NEFT 987654321012"
- **THEN** the assistant receives both unchanged and nobody is alerted

#### Scenario: Business names are untouched
- **WHEN** the client Golden Angels is also an investor in its own fund and a record named "Golden Angels" is returned
- **THEN** the assistant receives "Golden Angels"

#### Scenario: Phone in a cleaned note
- **WHEN** a cleaned field returns "call on 98450 12345"
- **THEN** the assistant receives "call on ‹PHONE›" and nobody is alerted

#### Scenario: Email in a field not in the list
- **WHEN** a payment reference number not in the personal-fields list returns "UPI/anil.mehta@okhdfc"
- **THEN** the assistant receives "UPI/‹EMAIL›", the lookup is flagged with reason "personal data caught: reference_no" and super users are alerted

#### Scenario: Known name in a document title
- **WHEN** a document named "Anil Mehta KYC.pdf" is returned and Anil Mehta is a KYC of the client
- **THEN** the assistant receives "‹NAME› KYC.pdf"

#### Scenario: Value echoed in a database error
- **WHEN** a lookup fails with an error message quoting a personal value
- **THEN** the assistant receives the error with the value replaced by a marker

### Requirement: Personal details in a question are replaced before it is sent
In a conversation with personal data hidden, before a question is sent to the assistant, the system SHALL replace each email, PAN, Aadhaar,
phone number, bank account number and IFSC code, and each name of the client's investors, KYCs and
users found in it. A detail matching exactly one of the client's records SHALL be replaced by that
record's type and id; one matching several records by "one of" and at most five of their ids; one
matching none by a marker of its kind. Names matching no record, and the client's
own, fund and portfolio company names, SHALL be sent as typed. The question
SHALL be stored and shown as typed, and when anything was replaced the question SHALL show "Sent with N
personal details replaced:" followed by each replacement, at most five, then "and N more". The question
box of such a conversation SHALL show "Don't type personal details — paste the record's link or id instead."

#### Scenario: Name of one KYC
- **WHEN** Meera asks "Why did Anil Mehta's PAN verification fail?" and Golden Angels has one KYC named Anil Mehta (#501)
- **THEN** the assistant receives "Why did KYC #501's PAN verification fail?" and Meera sees "Sent with 1 personal detail replaced: Anil Mehta → KYC #501"

#### Scenario: Name of several KYCs
- **WHEN** the question names Anil Mehta and Golden Angels has KYCs #501 and #777 with that name
- **THEN** the assistant receives "one of KYC #501, #777" in its place

#### Scenario: Email of a user
- **WHEN** the question contains a user's login email
- **THEN** the assistant receives "User #344" in its place

#### Scenario: Unknown PAN
- **WHEN** the question contains a PAN no record of the client holds
- **THEN** the assistant receives `‹PAN›` in its place

#### Scenario: Nothing personal
- **WHEN** the question contains no personal details
- **THEN** it is sent as typed and no notice is shown

### Requirement: Hiding personal data is chosen per conversation
A new conversation SHALL offer a "Hide personal data from the AI" switch, on by default, which any
support user mapped to the client may switch off. The choice SHALL be taken with the conversation's
first question and SHALL NOT change afterwards: follow-ups, by any support user and through any request,
SHALL keep it. The conversation's header SHALL show "Personal data hidden" when on, and "Personal data
visible to the AI" when off, naming who chose it, or "started before this option existed" for a
conversation started before this change. The requirements on stand-ins, safe use of personal fields,
free-text groups, the last check, question cleaning and the help line SHALL apply only to conversations
with personal data hidden; a conversation with personal data visible SHALL behave as before this change.
The support machine SHALL treat a turn whose choice is missing or unreadable as hidden. A support machine that cannot hide
personal data SHALL NOT receive a question from a conversation with personal data hidden; the user sees the unavailable message.

#### Scenario: On by default
- **WHEN** Meera starts a conversation without touching the switch and asks a question naming Anil Mehta
- **THEN** the question is cleaned and the header shows "Personal data hidden"

#### Scenario: Switched off
- **WHEN** Ravi switches it off and asks for KYC 501's PAN
- **THEN** the assistant receives `ABCPM1234K` as today, the header shows "Personal data visible to the AI" with "chosen by Ravi", and the lookup is recorded as visible

#### Scenario: Follow-up cannot change it
- **WHEN** a follow-up request in Meera's conversation asks for the switch to be off
- **THEN** personal data stays hidden for that follow-up

#### Scenario: Conversation from before the change
- **WHEN** Meera follows up in a conversation started before this change
- **THEN** it behaves as before this change, resuming the assistant's earlier memory, and the header shows "started before this option existed"

#### Scenario: Choice missing on the machine
- **WHEN** a turn reaches the support machine without a readable choice
- **THEN** personal data is hidden

#### Scenario: Machine not updated yet
- **WHEN** Meera asks in a hidden conversation and the support machine still runs the previous release
- **THEN** the question is not answered, the chat shows "The Support Console is unavailable right now. Try again in a few minutes." and the question stays in the box

### Requirement: Support users see names beside record links
In a conversation with personal data hidden, the answer page SHALL show, beside each linked investor, KYC, commitment, remittance and
distribution payment of the client, the person's name. The names SHALL come from CapHive and SHALL NOT be sent to the assistant.

#### Scenario: Name beside a KYC link
- **WHEN** an answer links KYC 501 of the client
- **THEN** the page shows "501" followed by "Anil Mehta", and the assistant was never sent that name

### Requirement: Support users see what the assistant is doing
While a question runs, the page SHALL show each step as it happens: the code searched or read, the kinds of records looked up, the
assistant's reasoning in summary where available, and its remarks. Between steps it SHALL show "Thinking…". The steps SHALL stay
with the answer. Hidden personal values in a step SHALL read as in the answer.

#### Scenario: Steps name what is read
- **WHEN** the assistant looks up capital calls and funds
- **THEN** the step reads "Looking up capital calls, funds"

#### Scenario: Between steps
- **WHEN** the assistant has its results and has not started the next step
- **THEN** the page shows "Thinking…"

### Requirement: The code the assistant reads holds no personal details
The copy of the code published to the support machine SHALL have email addresses outside CapHive's own and example domains, and
PAN-shaped values, replaced by placeholders.

#### Scenario: Email in the published code
- **WHEN** a published file contains "ravi@gmail.com" and "ABCPM1234K"
- **THEN** the copy on the support machine contains neither

### Requirement: Stand-ins in an answer are shown as hidden-value badges
When an answer contains a stand-in or a marker, the page SHALL show it as a badge reading "hidden"
followed by its kind (for example "hidden name", "hidden PAN"), and SHALL NOT show its code.

#### Scenario: Stand-in in an answer
- **WHEN** an answer contains `‹NAME·3f9a21c4›`
- **THEN** the page shows a "hidden name" badge

## MODIFIED Requirements

### Requirement: Every lookup is recorded
The system SHALL record every lookup with the support user who asked it, the client, the conversation, the statement,
whether it was blocked or flagged, its row count, its duration, whether personal data was hidden and how many
values were shown as stand-ins, and SHALL let super users review the record.

#### Scenario: Lookup recorded
- **WHEN** the assistant runs a lookup
- **THEN** a record exists with the user, client, statement, outcome, row count, duration, whether personal data was hidden and the number of values shown as stand-ins

#### Scenario: Lookup with stand-ins recorded
- **WHEN** a lookup returns 12 rows each with a name and a PAN
- **THEN** its record shows 24 values shown as stand-ins
