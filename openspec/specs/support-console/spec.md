# support-console

## Purpose

Lets CapHive support users ask an AI assistant, which reads the deployed code and looks up one mapped
client's data read-only from the replica, why something in the product behaves the way it does for that client.

## Requirements

### Requirement: Support Console access is limited to the Support role
The system SHALL show the Support Console menu entry and page only to users holding the Support role.
Any other user SHALL be refused.

#### Scenario: Support user sees the console
- **WHEN** a user with the Support role opens the left menu
- **THEN** a "Support Console" entry is shown and opens the console page

#### Scenario: Other users are refused
- **WHEN** a user without the Support role requests the Support Console page
- **THEN** the system redirects to the home page with "Not authorized."

### Requirement: Client picker follows support mappings
The client picker SHALL list exactly the clients for which the user has a support mapping that is
enabled and not past its end date, and where the client has support access enabled.

#### Scenario: Only mapped clients are listed
- **WHEN** a support user is mapped to Golden Angels (enabled, in date, support enabled) and not to Beta Capital
- **THEN** the picker lists Golden Angels and does not list Beta Capital

#### Scenario: Expired mapping is not listed
- **WHEN** the user's mapping to Golden Angels has an end date before today
- **THEN** Golden Angels is not listed

#### Scenario: Client without support access is not listed
- **WHEN** the mapping is enabled but the client's support access is switched off
- **THEN** the client is not listed

#### Scenario: No mapped clients
- **WHEN** a support user has no qualifying mapping
- **THEN** the page shows "You are not mapped to any client with support access. Ask a super user to add a support mapping." and no picker

### Requirement: Access is rechecked on every question
The system SHALL recheck the user's support role, mapping and the client's support access before every
question, including follow-ups in an existing conversation, and SHALL refuse the question when any check fails.

#### Scenario: Mapping ended during a conversation
- **WHEN** a user asks a follow-up in a Golden Angels conversation after their mapping was disabled
- **THEN** the question is not sent to the assistant and the chat shows "Your support access to Golden Angels has ended."

### Requirement: A conversation belongs to one client
Each conversation SHALL be tied to the single client picked when it started and SHALL NOT be moved to
another client. The assistant SHALL be told the client's name and id at the start of every question.

#### Scenario: Header shows the client
- **WHEN** a user opens a conversation
- **THEN** its header shows the client it belongs to and offers no way to change it

#### Scenario: Question about another client
- **WHEN** the user asks to compare with another client's data
- **THEN** the answer states it can only look at the conversation's client

### Requirement: Questions run in the background with live updates
The system SHALL run each question in the background and stream progress and the answer into the page
without a reload. Only one question SHALL run per conversation at a time.

#### Scenario: Streaming answer
- **WHEN** a user submits a question
- **THEN** "Working…" and progress lines appear, followed by the answer, without a page reload

#### Scenario: Second question while one is running
- **WHEN** a question is running in a conversation
- **THEN** Ask is disabled and a second submission for that conversation is refused

#### Scenario: Question validation
- **WHEN** a user submits an empty question or one longer than 4,000 characters
- **THEN** the question is refused with a message and nothing is sent to the assistant

### Requirement: Stop a running question
The system SHALL let the user stop a running question. Stopping SHALL end the assistant's work and
record the answer so far followed by "Stopped."

#### Scenario: User stops an answer
- **WHEN** the user presses Stop while a question is running
- **THEN** the assistant stops, "Stopped." is appended, and Ask is enabled again

### Requirement: Answers cite their sources
Every completed answer SHALL end with a "Where this comes from" section naming the code locations and
the data lookups it relied on, and the page footer SHALL show the code version used.

#### Scenario: Sources shown
- **WHEN** an answer completes
- **THEN** it includes a "Where this comes from" section and the footer shows the code version

### Requirement: Amounts are shown in currency, never as stored cents
The assistant SHALL be told that columns ending in _cents store the amount multiplied by 100, and to
write every amount divided by 100 in the record's own currency (else its fund's), INR with Indian
grouping, never as a raw _cents value or without its currency. The brief SHALL list each fund's currency.

#### Scenario: Brief names fund currencies
- **WHEN** a question is sent for a client with an INR fund
- **THEN** the brief lists that fund with "currency INR" and says never to show a raw _cents value

### Requirement: Answers are laid out with Bootstrap structure
The assistant SHALL be asked to write each answer in markdown under the headings Summary, Key figures
(one "Label: value" bullet each), Details, Follow-ups and "Where this comes from", leaving out any that
has nothing to say. The page SHALL render a Summary as a card, each Key figures bullet as a stat card,
tables inside a scrolling card with the app's table classes, quotes as a callout, a Questions section
(in answers saved before Follow-ups) as a list group, and the user's questions as a Bootstrap bubble. These classes SHALL be added by the application
after the answer is sanitized, so a class or data attribute written in the answer itself is never kept.
An answer without these headings SHALL still render, without the cards.

#### Scenario: Answer in the layout
- **WHEN** an answer has Summary, Key figures, a table and Questions
- **THEN** the Summary shows as a card, each figure as a stat card, the table in a card, and each question as a list item

### Requirement: Sidebar rows show who, when and status
Each conversation in the sidebar SHALL show its first question (without surrounding quote marks), the
support user who started it, when it last changed (the time today, the locale's date before), and a
status badge when its latest answer is running, stopped, not answered or refused. The open
conversation's badge SHALL be hidden, since its thread shows the status. Search SHALL always be shown,
and the sidebar SHALL state how many conversations are listed and that they are kept for 90 days.

#### Scenario: Running conversation in the list
- **WHEN** a conversation's latest turn is running and another page of the console is open
- **THEN** its row shows the starter's name, the time and a Running badge

#### Scenario: One conversation
- **WHEN** only one conversation exists
- **THEN** the search box is shown

#### Scenario: Quoted first question
- **WHEN** a first question was pasted with quote marks around it
- **THEN** the sidebar title leaves the quote marks out

### Requirement: Suggested follow-ups above the question box
When the latest answer completed normally, its Follow-ups (at most three, as plain text) SHALL be shown
as buttons above the question box, and not inside the answer. Clicking one SHALL put the question in the
box without sending it; each SHALL also have an Ask button that sends it straight away. Each question in
an answer's Questions card SHALL have the same Ask button. An Ask button SHALL carry the question as plain
text only, and SHALL be disabled while a turn runs. The follow-ups shown SHALL be those of the most
recent completed answer that has any, so a running or failed turn, or a newer answer without
follow-ups, does not hide them; one already asked since that answer SHALL stay, marked asked.

#### Scenario: Follow-ups stay while one is answered
- **WHEN** the user asks one of two follow-ups and the answer is still running
- **THEN** both still show, the asked one marked asked, and the other's Ask button disabled until the turn ends

#### Scenario: Ask a suggested question straight away
- **WHEN** the user clicks Ask on a follow-up or on a question in a Questions card
- **THEN** that question is sent as if typed and Enter pressed

#### Scenario: Follow-ups shown
- **WHEN** an answer ends with two follow-ups
- **THEN** two buttons with those questions show above the box, and the answer body does not repeat them

#### Scenario: Latest turn failed
- **WHEN** the latest turn failed after an answer with follow-ups
- **THEN** the follow-ups still show and the failed question is back in the box

#### Scenario: More than three
- **WHEN** an answer has four follow-ups
- **THEN** only the first three show

#### Scenario: Markup in a follow-up
- **WHEN** a follow-up contains markup
- **THEN** its button shows plain text only

#### Scenario: Answer without the layout
- **WHEN** an answer has none of the layout's headings
- **THEN** it renders as plain text, with no stat cards

#### Scenario: Key figures bullet of another shape
- **WHEN** a Key figures bullet is not "Label: value"
- **THEN** it stays a bullet and the other figures still show as stat cards

#### Scenario: Answer tries to style the page
- **WHEN** an answer contains its own class or data-controller attribute
- **THEN** the attribute is stripped and only the application's own classes appear

### Requirement: Data is read from the replica only, read-only
The assistant's data lookups SHALL go only to the read replica, through a login that can only read. The
data tool SHALL refuse to run when it is connected to a database that is not read-only, or when its login
holds any privilege beyond reading. Lookups SHALL be
limited to SELECT statements, a 30-second time limit and a capped number of returned rows, and the result
SHALL state the total row count when rows were cut.

#### Scenario: Not connected to a replica
- **WHEN** the data tool connects to a database reporting it is writable
- **THEN** it refuses every lookup and the chat shows "The Support Console is unavailable right now. Try again in a few minutes."

#### Scenario: Non-SELECT statement
- **WHEN** the assistant submits a statement that is not a SELECT
- **THEN** the lookup is refused with the reason and nothing is executed

#### Scenario: Slow lookup
- **WHEN** a lookup runs longer than 30 seconds
- **THEN** it is cancelled and the assistant receives "query timed out"

#### Scenario: Large result
- **WHEN** a lookup matches more rows than the cap
- **THEN** only the capped rows are returned with the total row count

### Requirement: Replica lag is shown
The system SHALL show how far behind the main database the replica is for the last answer, and SHALL
highlight it when it is more than 60 seconds.

#### Scenario: Replica lagging
- **WHEN** the replica is 95 seconds behind during an answer
- **THEN** the footer shows "Data as of 95 seconds ago" highlighted as a warning

### Requirement: Lookups are checked against the conversation's client
Before a lookup runs, the system SHALL parse it as MySQL and block it when any SELECT in it (each UNION
part, subquery and derived table) reads a table that is not tied to the conversation's client, when it
names a different client id, or when it reads a credential or cross-client table. The statement that runs
SHALL be the one rebuilt from the checked parse. After a lookup, the system SHALL flag any returned row
whose client column differs from the conversation's client.

#### Scenario: Unfiltered lookup is blocked
- **WHEN** the assistant submits a lookup on capital calls without filtering on the conversation's client
- **THEN** the lookup is blocked and the assistant is told to filter on that client

#### Scenario: Other client named
- **WHEN** a lookup filters on a client id other than the conversation's
- **THEN** the lookup is blocked

#### Scenario: Other client's rows returned
- **WHEN** a lookup returns rows belonging to another client
- **THEN** the lookup is recorded as flagged and super users are notified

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

### Requirement: The assistant cannot change anything
The assistant SHALL have no means to write data, run shell commands, edit files, reach the internet or
send messages, and SHALL NOT be able to read the support machine's secrets or another client's saved
conversations. Answers SHALL NOT load images or other remote content when displayed. Asked for a change,
it SHALL describe the change instead of making it.

#### Scenario: Asked to fix data
- **WHEN** the user asks the assistant to correct a record
- **THEN** the answer describes the correction and states it cannot make it

### Requirement: Earlier conversations are kept per client for 90 days
The system SHALL list a client's conversations, newest first, and allow continuing them. Conversations
and their transcripts SHALL be removed 90 days after their last message.

#### Scenario: Continue a conversation
- **WHEN** the user opens an earlier Golden Angels conversation and asks a follow-up
- **THEN** the assistant answers with the earlier messages in context

#### Scenario: Old conversation removed
- **WHEN** a conversation's last message is more than 90 days old
- **THEN** it is no longer listed and its transcript is deleted

### Requirement: Support machine unavailability is reported
When the support machine cannot be reached or fails, the system SHALL show "The Support Console is
unavailable right now. Try again in a few minutes." and keep the question in the input box.

#### Scenario: Machine unreachable
- **WHEN** the support machine does not respond to a question
- **THEN** the chat shows the unavailable message and the question text remains in the box

### Requirement: Environments are independent
Each production environment SHALL have its own support machine, read-only login, AI access and secrets;
no URL, credential or transcript SHALL be shared between environments.

#### Scenario: India and US separate
- **WHEN** the console is used in production India
- **THEN** the question reaches only the India support machine, which reads only the India replica

### Requirement: Model chosen per question
The composer SHALL offer **Sonnet** and **Opus**, defaulting to Sonnet for a new conversation and to the
last choice within a conversation. Only these two SHALL be accepted; any other value SHALL be treated as
Sonnet. Each answer SHALL show which model produced it.

#### Scenario: Model chosen per question
- **WHEN** a user asks with Sonnet, then picks Opus and asks again
- **THEN** the first answer is produced by Sonnet and labelled "Sonnet", the second by Opus and labelled "Opus", and the selector stays on Opus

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

### Requirement: Tables without a client marker are read only along real relationships
The system SHALL allow a lookup to read a table that has no client marker only when the table is joined, by one of its real relationships (a foreign key, or a type-and-id pair with the record type named), to data already limited to the conversation's client. A lookup that joins such a table any other way SHALL be refused before it runs, and the refusal SHALL name the relationships that may be used. A table with no relationship to the client's data SHALL NOT be readable.

#### Scenario: Wrong-column join is refused
- **WHEN** a lookup reads document shares joined to the client's documents on the share's own id instead of its document reference
- **THEN** the lookup is refused before it runs, with "join on a real relationship: doc_shares can be joined by doc_shares.document_id = documents.id"

#### Scenario: Real-relationship join runs
- **WHEN** a lookup reads document shares joined through their document reference to documents limited to the client
- **THEN** the lookup runs and returns only shares of the client's documents

#### Scenario: Subquery returning the wrong column is refused
- **WHEN** a lookup limits document shares to a list of folder references of the client's documents
- **THEN** the lookup is refused before it runs

#### Scenario: Type-and-id relationship needs its type
- **WHEN** a lookup joins notes to the client's investors by record id without naming the record type
- **THEN** the lookup is refused; naming the record type as investor lets it run

#### Scenario: Unlinked table is refused
- **WHEN** a lookup reads a table that has no client marker and no relationship to the client's data
- **THEN** the lookup is refused with "table not allowed" and does not run

### Requirement: Secret and chat-log tables are always refused
The system SHALL refuse any lookup that reads login codes, tokens, admin data, change history or AI chat logs, even when the table is joined by a real relationship to the client's data.

#### Scenario: AI chat logs are refused
- **WHEN** a lookup reads AI chat messages joined through their sessions to the client's users
- **THEN** the lookup is refused with "table not allowed"

### Requirement: Rows of another client are held back
The system SHALL check every row a lookup returns against the client of each table in it that carries a client marker. If any row belongs to another client, the system SHALL return no rows to the assistant, record the lookup as blocked and flagged, and alert super users with the existing flagged-lookup notification.

#### Scenario: A row from another client is held back
- **WHEN** a lookup that passed the checks returns a row whose document belongs to another client
- **THEN** the assistant receives no rows, the lookup is recorded as blocked and flagged, and super users are alerted

#### Scenario: Grouped totals are checked
- **WHEN** a lookup totals the client's remittance payments grouped by capital call
- **THEN** the totals are returned when every grouped row belongs to the client

### Requirement: References to other entities are never blocked
The system SHALL judge a row only by the client it belongs to. Columns that reference another entity (for example an investor's LP firm) SHALL NOT be filtered, removed or used to hold back a lookup, and that entity's own record SHALL stay readable through the reference; the referenced entity's own data SHALL still require the conversation's client.

#### Scenario: An investor's LP firm is shown
- **WHEN** a lookup reads the client's investors with the LP firm each one references
- **THEN** the rows, including the LP firm's name and PAN, are returned and the lookup is not flagged

#### Scenario: The LP firm's own funds are refused
- **WHEN** a lookup reads funds of the LP firm referenced by the client's investor
- **THEN** the lookup is refused with "add filter"
