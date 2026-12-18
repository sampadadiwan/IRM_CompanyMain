# Spec Delta

## Purpose

Lets GP users ask fund questions out loud and hear spoken answers, with the figures shown on screen from CapHive's own data under the user's access, read only, recorded for review and graded by a scored spike run.

## ADDED Requirements

### Requirement: Jarvis is available only when every switch is on
The system SHALL offer Jarvis to a user only when CapHive's Jarvis switch is on for the user's firm, AI client integration passes for the user (CapHive switch, firm switch, allowed role), the firm has a Gemini key, and the user is a GP user acting as themselves. The panel SHALL be hidden and every Jarvis request SHALL be refused otherwise.

#### Scenario: All switches on
- **WHEN** a GP user of a firm with Jarvis on, AI client integration on, an allowed role and a Gemini key opens the dashboard
- **THEN** the Jarvis panel with a "Start Jarvis" button is shown

#### Scenario: Firm switch off
- **WHEN** the firm's Jarvis switch is off
- **THEN** no panel is shown and a direct start request is refused with "Jarvis is not available for your firm."

#### Scenario: AI client integration refused
- **WHEN** AI client integration is off for the firm or the user's role is not allowed
- **THEN** no panel is shown and a direct start request is refused with the same message AI clients receive today

#### Scenario: No Gemini key
- **WHEN** the firm has no Gemini key and the user clicks "Start Jarvis"
- **THEN** the start is refused with "Add your firm's Gemini key in Entity Settings to use Jarvis."

#### Scenario: Support using Login as
- **WHEN** a support user signed in as a client user requests a Jarvis session
- **THEN** no panel is shown and the request is refused

#### Scenario: Investor or RM persona
- **WHEN** a user acting as an investor or relationship manager requests a Jarvis session
- **THEN** no panel is shown and the request is refused

### Requirement: Sessions are short-lived and server-owned
The system SHALL open a Jarvis session per sitting, owned by the server, lasting at most 15 minutes, and SHALL issue the browser a voice credential that can open one voice connection only, within about one minute, with the instructions and lookup list fixed by the server. Lookups SHALL be accepted only for an open session belonging to the requesting user.

#### Scenario: Start a session
- **WHEN** an allowed user clicks "Start Jarvis"
- **THEN** a session is opened for that user and firm and the browser receives a one-use voice credential

#### Scenario: Session ends after 15 minutes
- **WHEN** 15 minutes have passed since the session opened
- **THEN** further lookups for it are refused and the panel shows "Jarvis session ended — click Start Jarvis to continue."

#### Scenario: Another user's session
- **WHEN** a lookup names a session that belongs to a different user
- **THEN** it is refused and nothing is looked up

#### Scenario: Reconnects are capped
- **WHEN** a session has asked for a fresh voice credential five times and asks a sixth time
- **THEN** it is refused with "Jarvis has reconnected too many times in this session — start a new one." and no credential is requested

#### Scenario: Ended session
- **WHEN** the user clicks End and the browser then sends a lookup for that session
- **THEN** the lookup is refused

### Requirement: Lookups are read only and use the user's own access
The system SHALL run each lookup Jarvis asks for as the signed-in user, through the same data tools and access rules AI client integration uses, limited to a fixed read-only list for Jarvis. Tools not on the list SHALL be refused.

#### Scenario: Allowed lookup
- **WHEN** Jarvis asks for capital remittances of Call 4 with money outstanding
- **THEN** the rows the user may see are returned to Jarvis

#### Scenario: Record the user may not see
- **WHEN** Jarvis asks for a fund the user has no access to
- **THEN** the lookup returns "not found or no access" and no figures from that fund

#### Scenario: Tool not on the Jarvis list
- **WHEN** a lookup names a tool that is not on the Jarvis read list, or does not exist
- **THEN** it is refused and recorded as refused

#### Scenario: Invalid filter
- **WHEN** a lookup uses a filter the tool does not accept
- **THEN** it is refused with the tool's own validation message and no rows are returned

### Requirement: Jarvis use is limited per firm
The system SHALL limit sessions per user per day, lookups per session and lookups per user per minute, using the firm's own allowance where CapHive has set one and the global default otherwise (100 sessions per day, 150 lookups per session, 30 lookups per minute). Messages SHALL state the firm's actual limit. A changed allowance SHALL apply from the next session started; an open session keeps the allowance it started with.

#### Scenario: Session lookup limit
- **WHEN** a session started with an allowance of 150 lookups has made 150 and Jarvis asks for another
- **THEN** it is refused with a message Jarvis speaks: "I've hit this session's limit of 150 lookups — start a new one."

#### Scenario: Per-minute limit
- **WHEN** a user's sessions have made 30 lookups in the last minute under a 30-per-minute allowance
- **THEN** the next lookup is refused with "I've hit the limit of 30 lookups a minute — try again in a moment." until the minute passes

#### Scenario: Daily session limit
- **WHEN** a user of a firm with the default allowance has started 100 sessions today and clicks "Start Jarvis"
- **THEN** the start is refused with "You've reached today's Jarvis limit of 100 sessions. Try again tomorrow."

#### Scenario: Firm allowance raises a limit
- **WHEN** CapHive has set the firm's sessions per day to 200 and a user who has started 100 sessions today clicks "Start Jarvis"
- **THEN** the session starts

#### Scenario: Blank allowance uses the default
- **WHEN** a firm has no Jarvis allowances set
- **THEN** the defaults apply: 100 sessions per day, 150 lookups per session, 30 lookups per minute, 90 days retention

#### Scenario: Allowance change applies from the next session
- **WHEN** CapHive lowers the firm's lookups per session from 150 to 20 while a user's session is open
- **THEN** the open session keeps 150 and the user's next session gets 20

### Requirement: Jarvis allowances are set only by CapHive super admins, within ceilings
The system SHALL let only CapHive super admins set a firm's Jarvis allowances (sessions per day, lookups per session, lookups per minute, retention days), SHALL refuse on save any value outside the ceilings (lookups per minute at most 120; retention between 30 and 3650 days; sessions per day and lookups per session at least 1), and SHALL record every change with who, when and the before and after values.

#### Scenario: Out-of-range allowance refused
- **WHEN** a super admin saves lookups per minute 500, retention 10 days or sessions per day 0
- **THEN** the save is refused with "Jarvis lookups per minute must be between 1 and 120", "Jarvis retention must be between 30 and 3650 days" or "Jarvis sessions per day must be at least 1", and nothing changes

#### Scenario: Firm admin cannot change allowances
- **WHEN** a firm admin opens Entity Settings or submits it with a Jarvis allowance field added by hand
- **THEN** no Jarvis allowance field is shown and the submitted value is ignored

#### Scenario: CapHive support cannot change allowances
- **WHEN** a CapHive support user (not super admin) saves a Jarvis allowance in the admin entity settings screen
- **THEN** the change is refused with "Only super admins can change Jarvis limits."

#### Scenario: Allowance change is recorded
- **WHEN** a super admin changes a firm's lookups per session from 150 to 300
- **THEN** the firm's audit history shows who changed it, when, and 150 → 300

### Requirement: The answer table is built from looked-up data
The system SHALL draw answer tables only from rows a lookup in the same session returned, with the header line (fund, record, filters, time) written by CapHive from the lookup actually made, and SHALL refuse to draw columns the lookup did not return.

#### Scenario: Table from a lookup
- **WHEN** Jarvis asks to show the remittances lookup with investor, outstanding and due date
- **THEN** a table of those rows is shown with the header "Fund II · Call 4 · outstanding > 0" and the time of the lookup

#### Scenario: Unknown lookup reference
- **WHEN** Jarvis asks to show a lookup that does not exist in this session or has expired
- **THEN** nothing is drawn and Jarvis is told the reference is unknown

#### Scenario: Column not returned
- **WHEN** Jarvis asks for a column the lookup did not return
- **THEN** that column is left out and the table shows only returned columns

#### Scenario: More than 50 rows
- **WHEN** a lookup returned 62 rows
- **THEN** 50 rows are shown with a line "and 12 more"

#### Scenario: Totals
- **WHEN** a table shows a money column
- **THEN** its total is computed by CapHive from the shown rows and labelled with the row count

### Requirement: Jarvis speaks and captions its answers
The system SHALL speak each answer, say at most one figure per answer, show captions of what was heard and what is being said, and stop speaking when the user starts talking.

#### Scenario: Spoken answer with captions
- **WHEN** the user asks "Who is late on Call 4?"
- **THEN** Jarvis speaks an answer with one figure and the captions show the heard question and the spoken text

#### Scenario: Interruption
- **WHEN** the user speaks while Jarvis is answering
- **THEN** Jarvis stops speaking and treats the new speech as the next question

#### Scenario: Hold to talk
- **WHEN** the user holds Space with focus outside a text field, or holds the mic button
- **THEN** the microphone is open only while held

### Requirement: Every turn is recorded for review
The system SHALL record each turn with the heard text, the spoken text, each lookup's tool, filter summary, row count and outcome, and the time to first spoken word, and SHALL NOT store data rows or audio. Lookup records SHALL be written by the server from the lookup it ran, never from what the browser reports.

#### Scenario: Turn recorded
- **WHEN** a turn completes with two lookups
- **THEN** its record shows the heard and spoken text, both lookups with filters and row counts, and the time to first word

#### Scenario: Browser reports a lookup that did not happen
- **WHEN** the browser's turn report lists a lookup the server never ran
- **THEN** the turn record shows only the lookups the server ran

#### Scenario: Spoken figure differs from looked-up figure
- **WHEN** the spoken text contains a figure that matches no figure in the turn's lookups
- **THEN** the turn is flagged "spoken figure not found in lookups" for review

#### Scenario: Retention
- **WHEN** a turn record is older than its firm's retention period (90 days by default)
- **THEN** it is deleted

#### Scenario: Retention uses each firm's own period
- **WHEN** one firm keeps Jarvis records 30 days and another uses the default, and both have 45-day-old turns
- **THEN** the first firm's turn is deleted and the second firm's is kept

### Requirement: Scored spike run
The system SHALL provide a seeded demo firm for staging and development and a score report that grades recorded sessions against a fixed set of 30 questions, reporting lookup and filter accuracy, investor-name and amount recognition, spoken-figure agreement, Hindi answers and time to first word, against stated targets.

#### Scenario: Seed refused in production
- **WHEN** the demo-firm seed is run in production
- **THEN** it stops without creating anything

#### Scenario: Score report
- **WHEN** the score report is run for three recorded sessions covering the 30 questions
- **THEN** it lists each question's expected and actual lookup, filters, figure and timing, and the totals against targets

#### Scenario: Unanswered question
- **WHEN** a question in the set has no matching turn in the given sessions
- **THEN** the report marks it "not asked" and counts it as a miss

### Requirement: Alt+J opens Jarvis on any page and it answers about that page
The system SHALL let a GP user who passes the Jarvis gate press Alt+J on any page to open Jarvis and start listening, and SHALL tell the model which record or screen the page shows, re-checked on the server as that user, so "this", "here" and "it" mean that record. Pressing Alt+J again, or Esc, SHALL end the session and close the panel. The dashboard keeps its one card and Alt+J drives it.

#### Scenario: Alt+J opens Jarvis on a record page
- **WHEN** the user presses Alt+J on a capital call's page
- **THEN** the floating panel opens and Jarvis starts listening

#### Scenario: The model is told the page's record
- **WHEN** Jarvis starts from that page
- **THEN** the system instruction names the capital call and its id and says which lookup and filter narrow to it

#### Scenario: Dashboard has one panel
- **WHEN** the user presses Alt+J on the dashboard
- **THEN** the dashboard's own card starts and no second panel exists

#### Scenario: Alt+J in a text field
- **WHEN** the cursor is in a text field and the user presses Alt+J
- **THEN** nothing happens and no session starts

#### Scenario: Ending from the keyboard
- **WHEN** Jarvis is listening and the user presses Alt+J again or Esc
- **THEN** the session ends and the floating panel closes

#### Scenario: A list page
- **WHEN** Jarvis starts from a page that shows no single record
- **THEN** the model is told only the screen's name

#### Scenario: Record without a lookup tool
- **WHEN** Jarvis starts from a record whose type has no lookup on the Jarvis list
- **THEN** the model is told no lookup is available for it, so it does not guess a filter

#### Scenario: Record the user may not see
- **WHEN** the page named by the browser is another firm's record or does not exist
- **THEN** no page reference is given to the model and nothing about access is said

#### Scenario: No panel for other roles
- **WHEN** an investor persona or an RM opens a page
- **THEN** no Jarvis panel or launcher is drawn

#### Scenario: Hostile page text
- **WHEN** the browser sends an address with a host, or a label holding a new line and a rule
- **THEN** the address gives no reference and the label stays inside one quoted line, never a new rule

