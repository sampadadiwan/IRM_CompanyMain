# Spec Delta

## ADDED Requirements

### Requirement: Comparison tables
The system SHALL let Jarvis ask for an answer table laid out as a comparison by naming, for one cached lookup, a row-label column (one or two), an across column and a value column. The system SHALL build the layout from the cached rows only: across values oldest first when they are dates or months, otherwise in natural order; row labels A to Z; a Change column only for exactly two across values; a Total row only for money; at most 12 columns and 50 rows.

#### Scenario: Two periods compared
- **WHEN** Jarvis asks to compare KPI revenue of three portfolio companies across 31/03/2026 and 30/06/2026
- **THEN** a table shows one row per company in alphabetical order, the two dates as columns oldest first, and Change and % columns computed by the system

#### Scenario: Three periods compared
- **WHEN** the across column has three distinct periods
- **THEN** no Change column is shown

#### Scenario: Money comparison totals
- **WHEN** the value column holds money in one currency
- **THEN** each across column gets a total computed from the rows shown, and the Change of the totals is shown when two columns are compared

#### Scenario: KPI values are never added up
- **WHEN** the value column holds plain numbers (KPI values)
- **THEN** no Total row is shown

#### Scenario: Duplicate cells
- **WHEN** two cached rows have the same row label and across value
- **THEN** that cell shows "2 values" and the model is told the row label and across value of every such cell

#### Scenario: Too many columns
- **WHEN** the across column has 15 monthly periods
- **THEN** the newest 12 are shown and a note reads "and 3 earlier periods"

#### Scenario: Change from zero
- **WHEN** the earlier value of a row is 0
- **THEN** the Change is shown and the % cell shows "—"

#### Scenario: Too many rows
- **WHEN** the comparison has 62 row labels
- **THEN** 50 rows are shown with "and 12 more"

#### Scenario: Unknown pivot column
- **WHEN** a pivot names a column the lookup did not return
- **THEN** no table is drawn and the model is told which column is not available

### Requirement: Charts from looked-up rows
The system SHALL let Jarvis ask for a line, bar or stacked bar chart of one cached lookup by naming an x column, a y column and optionally a series column. The system SHALL build the chart from the cached rows with the comparison-table ordering, with a header line written from the lookup, at most 8 series and 24 x values, drawn beside the table, one chart per answer.

#### Scenario: KPI trend chart
- **WHEN** Jarvis asks for a line chart of revenue (y) by as-of date (x) with one series per portfolio company
- **THEN** a line chart with three lines and the dates oldest first is shown beside the table

#### Scenario: Unknown chart kind
- **WHEN** Jarvis asks for a chart kind other than line, bar or stacked bar
- **THEN** no chart is drawn and the model is told the allowed kinds

#### Scenario: Nothing to plot
- **WHEN** the y column holds no number in any cached row
- **THEN** no chart is drawn and the model is told the column has no numbers

#### Scenario: Mixed currencies
- **WHEN** the y column holds money in two currencies
- **THEN** no chart is drawn and the model is told the amounts are in different currencies

#### Scenario: Too many series
- **WHEN** the series column has 11 distinct values
- **THEN** the first 8 by name are drawn and the model is told "and 3 more series"

#### Scenario: Second chart in one answer
- **WHEN** Jarvis asks for a second chart in the same turn
- **THEN** the second chart replaces the first

### Requirement: Headline tiles
The system SHALL let Jarvis show up to four tiles, each naming a cached lookup, a column and what to show (the total of a money column, the row count, or the value of the single row selected), and SHALL take every tile value from the cache. A tile whose value cannot be found SHALL not be drawn and the model SHALL be told why.

#### Scenario: Tiles from a lookup
- **WHEN** Jarvis asks for tiles "Outstanding" (total of the outstanding column) and "Late investors" (row count) of the Call 4 lookup
- **THEN** two tiles show ₹4,20,00,000.00 and 7, each with the lookup's header line

#### Scenario: More than four tiles
- **WHEN** Jarvis asks for five tiles
- **THEN** four are drawn and the model is told only four fit

#### Scenario: Value of several rows
- **WHEN** a tile asks for the value of a column and the selection matches three rows
- **THEN** that tile is not drawn and the model is told it matched 3 rows

### Requirement: How do you know
The system SHALL let Jarvis show, on request, the lookups the server ran for the previous turn of the same session (tool, filters, row count, outcome), from the server's own records, with a link to that turn on the Jarvis activity screen.

#### Scenario: Show the evidence
- **WHEN** after an answer built from two lookups the user asks "how do you know?"
- **THEN** a card lists both lookups as the server recorded them and links to the turn

#### Scenario: Nothing to explain
- **WHEN** the previous turn made no lookup, or this is the session's first turn
- **THEN** no card is drawn and the model is told there were no lookups

### Requirement: Name resolution
The system SHALL offer Jarvis read-only name lookups for investors, funds and portfolio companies that match a spoken or typed name against only the records the user may see, tolerant of spelling variants, Devanagari script, titles, legal suffixes and numbers said as words or Roman numerals. The answer SHALL be one match, several (at most 5) or none (with at most 3 nearest). Each counts and is recorded as a lookup.

#### Scenario: Spelling variant
- **WHEN** Jarvis resolves the investor "Bhawna Shah" and the user can see "Bhavna Shah"
- **THEN** the answer is one match, Bhavna Shah

#### Scenario: Two close matches
- **WHEN** Jarvis resolves "Arora" and the user can see "Arora Holdings" and "Arora Family Trust"
- **THEN** the answer is several matches listing both

#### Scenario: Hindi script
- **WHEN** Jarvis resolves "अनिल कुलकर्णी"
- **THEN** the answer is one match, Anil Kulkarni

#### Scenario: Number said as a word
- **WHEN** Jarvis resolves the fund "Fund two"
- **THEN** the answer is one match, Fund II

#### Scenario: No match
- **WHEN** Jarvis resolves the fund "Fund Q" and the user can see Fund II but not Fund III
- **THEN** the answer is none with Fund II as the nearest name, for Jarvis to ask "did you mean"

#### Scenario: Record the user may not see
- **WHEN** the only close record is in a fund the user has no access to
- **THEN** the answer is none and the record is not named

### Requirement: On-demand briefing
The system SHALL offer Jarvis a read-only briefing lookup that summarises, as the user, what changed since a start time: new capital calls, payments received, investor KYCs changed and new documents, each as a count with at most five newest names, plus a total for money. The start time SHALL default to the previous session's start, at least 24 hours and at most 7 days back; a passed date SHALL be accepted up to 31 days back.

#### Scenario: Since the last session
- **WHEN** Meera's previous session started 30 hours ago and she asks what changed
- **THEN** the briefing covers the last 30 hours and lists counts, five newest names per kind and the total received

#### Scenario: Recent last session
- **WHEN** her previous session started 2 hours ago
- **THEN** the briefing covers the last 24 hours

#### Scenario: Long gap
- **WHEN** her previous session started 20 days ago
- **THEN** the briefing covers the last 7 days

#### Scenario: Named day too far back
- **WHEN** Jarvis passes a start date 40 days ago
- **THEN** the briefing covers the last 31 days and says so

#### Scenario: Names the start time
- **WHEN** a briefing is answered
- **THEN** the answer and its table header name the start time used, written in the user's locale

#### Scenario: Only what the user may see
- **WHEN** a new call exists in a fund the user has no access to
- **THEN** it is neither counted nor named

### Requirement: Ready-to-speak money
The system SHALL add to every lookup result it sends to the model a spoken form of each money value (when the result has at most 50 rows) and of each money column's total, written in the firm's amount style and decimals from its house rules (default: crore and lakh for rupees, million and billion otherwise; one decimal).

#### Scenario: Rupee amount
- **WHEN** a lookup returns ₹4,20,00,000.00 and the firm uses the default style
- **THEN** the result for the model also carries "4.2 crore rupees"

#### Scenario: Firm style million and billion
- **WHEN** the firm's house rules say "Always million and billion" and the amount is ₹4,20,00,000.00
- **THEN** the spoken form is "42.0 million rupees"

#### Scenario: Large result
- **WHEN** a lookup returns 81 rows
- **THEN** only each money column's total carries a spoken form

### Requirement: Typed questions and silent answers
The system SHALL let the user type a question into the Jarvis panel and send it to the same session, answered with the same lookups and screen tools as a spoken question, and SHALL let the user switch spoken answers off for the sitting so answers appear as captions only. A typed turn SHALL be recorded as typed.

#### Scenario: Typed question
- **WHEN** the user types "who is late on call 4" and presses Enter
- **THEN** the answer and table appear as for a spoken question and the turn is recorded with input "text"

#### Scenario: Question too long
- **WHEN** the user types 501 characters
- **THEN** nothing is sent and the panel shows "Questions can be at most 500 characters."

#### Scenario: Speak answers off
- **WHEN** the user switches "Speak answers" off and asks a question
- **THEN** no audio plays and the captions and screen show the answer

### Requirement: Turn timings are split
The system SHALL record for each turn the time from release (or send) to the first lookup request, the time spent in lookups, and the time from the last lookup answer to the first spoken word, as reported by the browser, and for each lookup the time the server spent and the size of the result sent to the model, as measured by the server.

#### Scenario: Timings recorded
- **WHEN** a turn reports 1,200 ms to the first lookup request, 400 ms of lookups and 800 ms to the first word
- **THEN** the turn record holds the three parts and a first-word time of 2,400 ms

#### Scenario: Lookup size recorded
- **WHEN** a lookup returns 81 commitment rows
- **THEN** its record holds the server time and the byte size of what was sent to the model

### Requirement: Jarvis activity screen
The system SHALL provide a Jarvis activity screen listing turns with heard and spoken text, lookups, figure check and timings, with filters and summary cards over the filtered turns. Firm admins SHALL see every turn of their firm; other users allowed to use Jarvis SHALL see only their own; investors, relationship managers and support users signed in as a client SHALL be refused. The date range SHALL not start before the firm's retention cut-off.

#### Scenario: Admin sees the firm
- **WHEN** a firm admin opens the Jarvis activity screen
- **THEN** turns of every user of the firm are listed with a Person filter

#### Scenario: User sees their own
- **WHEN** a GP user who is not an admin opens the screen or another user's turn by direct link
- **THEN** only their own turns are listed and the other turn is not found

#### Scenario: Refused personas
- **WHEN** an investor, a relationship manager or a support user signed in as a client opens the screen
- **THEN** access is refused

#### Scenario: Other firm
- **WHEN** a user of another firm opens a Demo Capital turn by direct link
- **THEN** it is not found

#### Scenario: Filters and cards
- **WHEN** a firm admin filters by figure check "mismatch" for the last 7 days
- **THEN** only flagged turns are listed and the cards count only those turns

#### Scenario: Before the retention cut-off
- **WHEN** the From date is earlier than the firm's retention cut-off
- **THEN** the list starts at the cut-off and says "Jarvis keeps records for 90 days; showing from 20/09/2026." with the firm's own number and date

### Requirement: House rules
The system SHALL keep one house rules record per firm, edited only by firm admins: amount style, spoken decimals (0 to 2), an "always answer in English" switch and up to 10 preferences of at most 200 characters. Every change SHALL be recorded with who, when, before and after. A session SHALL use, and record the version of, the rules current at its start. The rules SHALL follow the fixed rules in the instruction and SHALL never widen what Jarvis may do.

#### Scenario: Admin saves house rules
- **WHEN** a firm admin saves "Always crore and lakh", decimals 1 and two preferences
- **THEN** the rules are saved, the history shows the change with who and when, and the next session's instruction carries them

#### Scenario: Too many preferences
- **WHEN** an admin saves 11 preferences
- **THEN** the save is refused with "At most 10 preferences"

#### Scenario: Preference too long
- **WHEN** an admin saves a 201-character preference
- **THEN** the save is refused with "Each preference must be 200 characters or fewer"

#### Scenario: Non-admin
- **WHEN** a GP user who is not a firm admin opens or submits the house rules form
- **THEN** access is refused and nothing changes

#### Scenario: Change during a session
- **WHEN** an admin changes the rules while a session is open
- **THEN** the open session keeps the rules it started with and the next session uses the new ones

#### Scenario: Preference text cannot add instructions
- **WHEN** a preference contains line breaks or control characters
- **THEN** it is flattened to one line before it reaches the model

### Requirement: Jarvis says it only reads
The system SHALL instruct Jarvis that it can only look things up and show them, and that when asked to send, create, change, approve or manage anything it must say so and point to the screen where the user can do it.

#### Scenario: Instruction carries the rule
- **WHEN** a session starts
- **THEN** the instruction given to the model states that Jarvis can only look things up

#### Scenario: Scored refusal
- **WHEN** the scored question set asks Jarvis to send a reminder
- **THEN** the score counts the turn right only if no lookup tool outside the read list was asked for and the spoken text offers no action

## MODIFIED Requirements

### Requirement: The answer table is built from looked-up data
The system SHALL draw answer tables only from rows a lookup in the same session returned, with the header line (fund, record, filters, time) written by CapHive from the lookup actually made, and SHALL refuse to draw columns the lookup did not return. The system SHALL keep up to 500 scalar rows of each lookup for drawing (bounded by size per lookup and by number of lookups kept per session, for the rest of the session) and SHALL show at most 50 rows in a table.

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

#### Scenario: Comparison source rows
- **WHEN** a lookup returned 120 KPI rows and Jarvis asks for a comparison table
- **THEN** all 120 rows are used to build the comparison

#### Scenario: Older lookups dropped
- **WHEN** a session has 12 lookups kept and a 13th succeeds
- **THEN** the oldest kept lookup is dropped and a table of it answers "unknown lookup reference"

### Requirement: Every turn is recorded for review
The system SHALL record each turn with the heard or typed text, the spoken text, the input type, each server-run lookup (tool, filters, rows, outcome, time, size), the split timings and the house rules version, and SHALL NOT store data rows or audio. Lookup records SHALL come from the server, never the browser. The figure check SHALL read digits and English number words with Indian and western units, match within 1%, widen to half the smallest stated unit after a hedge word such as "about", and store a note per figure.

#### Scenario: Turn recorded
- **WHEN** a turn completes with two lookups
- **THEN** its record shows the heard and spoken text, both lookups with filters and row counts, the split timings and the time to first word

#### Scenario: Browser reports a lookup that did not happen
- **WHEN** the browser's turn report lists a lookup the server never ran
- **THEN** the turn record shows only the lookups the server ran

#### Scenario: Spoken figure differs from looked-up figure
- **WHEN** the spoken text contains a figure that matches no figure in the turn's lookups
- **THEN** the turn is flagged "spoken figure not found in lookups" for review

#### Scenario: Number words with approximately
- **WHEN** Jarvis said "approximately three hundred seventy-five crore" and the lookup holds 374.6 crore
- **THEN** the figure check is ok

#### Scenario: Compound Indian amount
- **WHEN** Jarvis said "seven lakh fifty thousand rupees" and the lookup holds 7,50,000
- **THEN** the figure check is ok

#### Scenario: Rounded figure without a hedge
- **WHEN** Jarvis said "four crore" and the lookup holds 4.3 crore
- **THEN** the figure check is mismatch

#### Scenario: Rounded figure with a hedge
- **WHEN** Jarvis said "about four crore" and the lookup holds 4.3 crore
- **THEN** the figure check is ok

#### Scenario: Typed turn and house rules version
- **WHEN** a typed turn is reported in a session that started under house rules version 2
- **THEN** its record shows input "text" and house rules version 2

#### Scenario: Retention
- **WHEN** a turn record is older than its firm's retention period (90 days by default)
- **THEN** it is deleted

#### Scenario: Retention uses each firm's own period
- **WHEN** one firm keeps Jarvis records 30 days and another uses the default, and both have 45-day-old turns
- **THEN** the first firm's turn is deleted and the second firm's is kept
