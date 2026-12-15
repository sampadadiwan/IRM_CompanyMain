# Spec Delta — ai/support-assistant

## Purpose

The Support Assistant is the GP-facing Customer Support chat upgraded to answer "why" questions: it reads
a filtered copy of the application code and the firm's records as the asking user, answers in business
language only, never explains access, never reveals code or secrets, and logs every lookup — while the LP
chat and other chats stay exactly as they are.

## ADDED Requirements

### Requirement: Switches decide who may use the Support Assistant
The Customer Support chat SHALL be offered to a user only when all of these hold: CapHive has enabled MCP and
the Support Assistant permission for the user's firm; the firm has AI integration on and the user's role is in
its allowed roles; the firm's Customer Support agent and its chat are enabled; and the signed-in person is not
CapHive support (directly or signed in as a client). The same rule SHALL apply to showing the window, to a
direct request, to the background answer when it starts, and to the WhatsApp menu. Only CapHive admins SHALL be
able to change the Support Assistant permission.

#### Scenario: Window shown when every switch is on
- **WHEN** a Fund Manager of a firm with every switch on opens the dashboard
- **THEN** the "Need help?" button is shown and the window offers the why-question suggestions

#### Scenario: Window hidden when a switch is off
- **WHEN** any one switch is off, the role is not allowed, or CapHive support is signed in as the user
- **THEN** no "Need help?" button is shown

#### Scenario: Direct requests obey the same rule
- **WHEN** a user who fails the rule, or a user of another firm, posts a question directly, with or without extra parameters
- **THEN** the request is refused with "Access Denied", nothing is saved, and no investigation starts

#### Scenario: The job re-checks the switches
- **WHEN** a switch is turned off after a question is asked but before its investigation starts
- **THEN** the answer reads "Not answered: this assistant is no longer available" and no AI call is made

#### Scenario: WhatsApp obeys the same switches
- **WHEN** a user who fails the rule messages the WhatsApp number
- **THEN** platform support is not offered; and a user who passes gets the same answers and checks as on the web, in plain text

#### Scenario: CapHive admin turns the permission on
- **WHEN** a CapHive admin ticks "Enable Support Assistant" for a firm and saves
- **THEN** the change is recorded in the firm's history and the firm's allowed users see the button; a firm's own admin has no way to set it

### Requirement: Answers arrive in the background in the shared answer layout
A Customer Support question on the web SHALL show the question and an "Investigating…" answer at once, disable
Ask until the turn ends, and replace the pending answer in place when the answer is ready, without a reload. The
answer SHALL use the same answer layout as the Assistants (Summary, Key figures, Verdict, Checks, What to do,
Details with tables, Follow-ups), leaving out sections with nothing to say, and SHALL show under it the app
version read and when the data was read. A repeated submission of the same question SHALL produce one answer.
Feedback and "Talk to support" SHALL work as before.

#### Scenario: A why question is answered in the shared layout
- **WHEN** Meera asks "Why is Ravi K's Q3 closing balance zero in Fund I?"
- **THEN** she sees a Summary giving the reason, her own figures as Key figures, Checks with ✓ and ✗, a What to do step naming the screen, a Details table, follow-up buttons, and "Based on app version … · data as of …"

#### Scenario: Answers arrive in the background
- **WHEN** a question is asked, the window is closed and reopened, the question is submitted twice, the AI service fails, or an old conversation is reopened
- **THEN** the answer appears once in the conversation; a failure reads "Not answered" with the reason and puts the question back in the box; a question longer than 2,000 characters is refused

#### Scenario: Feedback and escalation work as before
- **WHEN** the user rates an answer or clicks "Talk to support"
- **THEN** the rating is recorded and the conversation is escalated exactly as before

### Requirement: Investigations are bounded
An investigation SHALL make at most 50 lookups and run at most 5 minutes; beyond 50 lookups or 4 minutes it SHALL
answer from what it has found, saying what it could not check, and beyond 5 minutes it SHALL read "Not answered: the request timed out". A
user SHALL be able to ask at most 50 Customer Support questions a day.

#### Scenario: Investigations are capped
- **WHEN** an investigation needs exactly 50 lookups, needs more, runs past 5 minutes, or the user asks a 51st question in a day
- **THEN** the first is answered, the second is answered from what was found, the third reads "timed out", and the fourth is refused with "You've reached today's limit of 50 questions. Please try again tomorrow or contact support."

### Requirement: Data is read only as the asking user
The assistant SHALL read records only through the same data tools offered to external AI clients, run as the
asking user, with the same validation and limits. A record the user may not see SHALL be reported exactly like a
record that does not exist. The former raw-SQL lookup SHALL NOT be available.

#### Scenario: Data tools are the MCP tools run as the user
- **WHEN** the assistant looks up records, including with an unknown filter, an unadvertised filter or sort, or an invented tool name
- **THEN** it is offered exactly the user's MCP tools; rows are only the user's firm's; unknown filters return an error naming the valid ones; invented tools are unknown

#### Scenario: Records outside access look missing
- **WHEN** the assistant looks up another firm's record by id
- **THEN** the lookup returns the same "not found or no access" as for an id that does not exist, and the answer says only that the record couldn't be found

#### Scenario: The raw-SQL tool is removed
- **WHEN** the assistant tries to run SQL
- **THEN** no such tool exists

### Requirement: Code is read only from a scanned copy without security code
The assistant SHALL read code only from a copy of the deployed release that contains no secret files and no
security, sign-in, token or access-enforcement code, built on each deploy and passed through a secret scan. A copy
with a secret finding SHALL NOT be published; the previous copy SHALL stay in use and CapHive SHALL be alerted.
A question SHALL read one copy version from start to end. Code reads SHALL be confined to the copy, capped, and
refused for absolute paths, parent-folder steps, special characters or links leaving the copy; such refusals SHALL
alert CapHive. The Support Console's own copy SHALL be unchanged.

#### Scenario: Code tools read only the code copy
- **WHEN** the assistant searches, reads, finds a definition or lists a folder
- **THEN** results come only from the copy, and its internal index file is not readable

#### Scenario: Code tools are capped
- **WHEN** a read asks for more than 300 lines, a search matches more than 50 places, a line is longer than 200 characters, or a search pattern runs too long
- **THEN** the result is cut at the cap with a note, or the search stops with "search took too long", and the investigation continues

#### Scenario: Reads outside the copy are refused and alerted
- **WHEN** a read names an absolute path, a parent-folder step, a special character, or a link out of the copy — including when a document instructs the assistant to do so
- **THEN** the read is refused with "path not allowed", logged as denied and flagged, and CapHive super users are alerted

#### Scenario: Security and sign-in code is never readable
- **WHEN** a read names a security, sign-in, token, access or secret file, or a file type outside the allowed list
- **THEN** the read returns "not found", indistinguishable from a missing file; and every security-named file in the code base is either excluded or on the reviewed not-security list

#### Scenario: Each deploy builds a scanned code copy
- **WHEN** a release is deployed
- **THEN** a copy for it is built without links, with a definition index, made current after a clean scan, and only the three newest copies are kept; rebuilding the same release changes nothing

#### Scenario: A secret in the code stops the copy
- **WHEN** the scan finds a secret in the release
- **THEN** the copy is not published, the previous copy stays current, the build names the file, and CapHive super users are alerted

#### Scenario: A turn reads one code version
- **WHEN** a deploy changes the current copy during an investigation, or no copy is present
- **THEN** the investigation finishes on the version it started with; without a copy it answers from data and guides only

#### Scenario: The Support Console's copy is unchanged
- **WHEN** the Support Console's copy is built
- **THEN** it contains exactly the files it contained before this change

### Requirement: Answers contain no code, no secrets and no access explanations
Every answer, on the web and WhatsApp, SHALL be checked before it is saved or shown. Code blocks, code paths and
code identifiers SHALL be removed; secret-shaped text and the firm's own key values SHALL be removed and CapHive
alerted; an answer that would be mostly removed SHALL be replaced by "I couldn't explain this without showing
internal details. Please contact support." The check SHALL keep the answer layout (headings, key figures, tables,
checks, steps, follow-ups) and the user's own figures, dates and names. Any question about access, roles or
permissions SHALL be answered with exactly "You don't have access to this, or it isn't available to you. Please
contact support if you think you should."; an answer that explains access anywhere SHALL be replaced whole by it.

#### Scenario: The answer layout survives the check
- **WHEN** an answer uses every layout section, amounts, dates, record ids and job titles
- **THEN** it is shown unchanged; outside images and scripts are never loaded

#### Scenario: Code never reaches the user
- **WHEN** an answer contains a code block, a code path (also inside a table cell), or a code identifier, on the web or WhatsApp
- **THEN** that fragment is removed and the rest is shown; an answer mostly made of code is replaced by the "couldn't explain" message

#### Scenario: Secrets never reach the user
- **WHEN** an answer contains secret-shaped text or the firm's own key
- **THEN** it is removed and CapHive super users are alerted

#### Scenario: Access questions get the fixed reply
- **WHEN** the user asks why someone can't see or do something, or which role is needed — or an answer explains access anywhere, including in a table
- **THEN** the whole answer is exactly the fixed access reply; how-to questions answered from the user guides are not affected

### Requirement: Every lookup is logged without its contents
Every lookup SHALL be logged with who asked, the firm, the conversation, the tool, a short summary of what was
asked, the outcome and the code version — never file contents or result rows. CapHive super users SHALL be
alerted on refused out-of-copy reads, removed secrets, a failed copy build, and the tenth refused read by one user
in a day (once a day). Only CapHive super users SHALL see the log. Entries SHALL be kept 90 days. A logging failure
SHALL NOT stop the lookup.

#### Scenario: Every lookup is logged without contents
- **WHEN** an investigation makes lookups, logging fails, a 91-day-old entry exists, or a non-super user opens the log
- **THEN** each lookup has one entry without contents linked to the answer; the lookup still works when logging fails; the 91-day-old entry is deleted and a 90-day-old one kept; the non-super user is refused

### Requirement: The LP chat and other chats are unchanged
The LP Assistant chat on the web and WhatsApp, the Support Console, the Assistants page and every other agent
chat SHALL behave exactly as before: same tools, same answers, answered inline where they were, without the
version line, the answer check or the lookup log.

#### Scenario: The LP chat is unchanged
- **WHEN** an LP asks the LP Assistant on the web or WhatsApp, CapHive support asks the Support Console, or a GP asks a Fund Assistant
- **THEN** each behaves exactly as before this change
