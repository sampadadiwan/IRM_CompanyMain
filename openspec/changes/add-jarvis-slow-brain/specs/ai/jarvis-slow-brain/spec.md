# Spec Delta

## Purpose

Lets Jarvis answer "why" and "how" questions as well as lookups: it routes each question by type, answers how-tos from the user guides, and hands why / looks-wrong questions to a deep check on the Support Assistant engine whose answer is filtered, evidence-bound and figure-verified before it is shown or spoken; it also replaces the Support Assistant window with Jarvis typed mode per firm, and measures all of this on a gold question set built from real support tickets.

## ADDED Requirements

### Requirement: Gold question set
The system SHALL keep a gold question set of anonymised support questions, each with the question type it should be routed to, the facts a right answer must contain, the claims it must not make and the scenario that recreates it on the demo firm, and SHALL score Jarvis and the Support Assistant on the same ready items with one command.

#### Scenario: Clean tickets imported
- **WHEN** a ticket sheet in the documented format with no personal data is imported
- **THEN** each row becomes a draft item marked "needs scenario" and the import reports the count

#### Scenario: Personal data refused
- **WHEN** a ticket row holds an email address, phone number, PAN, account number or the name of a record in the source firm
- **THEN** the row is not imported and the report names the row and the kinds found

#### Scenario: Score both assistants
- **WHEN** the score is run on the ready items
- **THEN** each item is answered by Jarvis and by the Support Assistant and the result lists per item and in total the routing, the facts found, the forbidden claims made and the unverified figures shown as verified

#### Scenario: Draft items skipped
- **WHEN** the score is run and some items are still drafts
- **THEN** draft items are skipped and counted as skipped in the summary

### Requirement: Routing by question type
The system SHALL classify every question, spoken or typed, as type A (lookup), B (how-to) or C (why or looks wrong) on the server, rules first and a classifier only when the rules are unsure, and SHALL start the deep check for type C without asking the user.

#### Scenario: Lookup stays fast
- **WHEN** the user asks "Who is late on Call 4?"
- **THEN** the question is type A and no deep check starts

#### Scenario: How-to question
- **WHEN** the user asks "How do I reissue a call notice?"
- **THEN** the question is type B and no deep check starts

#### Scenario: Why question starts a deep check
- **WHEN** the user asks "Why is Kotak's Q3 management fee different from the others?"
- **THEN** the question is type C, a deep check starts at once and the panel shows the progress card

#### Scenario: Explanation question is type C
- **WHEN** the user asks "How is the management fee worked out for Fund II?"
- **THEN** the question is type C

#### Scenario: User asks to dig deeper
- **WHEN** the user says "dig into this" or clicks Dig deeper under a type A or B answer
- **THEN** that question is sent to the deep check as type C

#### Scenario: Classifier decides an unsure question
- **WHEN** the rules find no cue in a question longer than 12 words
- **THEN** the classifier's type is used and the route records that the classifier decided

#### Scenario: Classifier unavailable
- **WHEN** the classifier fails or takes longer than 2 seconds
- **THEN** the question is type A and the route records the fallback

#### Scenario: Facts only before the deep answer
- **WHEN** a type C question is answered by the fast brain
- **THEN** the fast brain's instruction requires it to state looked-up facts only, with no cause

### Requirement: How-to answers from the user guides
The fast brain SHALL be able to search the user guides as a read tool and show the best matching guide section with a link to the guide.

#### Scenario: Guide found
- **WHEN** the guide search finds a section for "reissue call notice"
- **THEN** the panel shows that section's steps and an "Open the guide" link, and the model receives at most three passages

#### Scenario: No guide found
- **WHEN** the guide search finds nothing
- **THEN** the model is told nothing was found and the panel offers Pass to CapHive support

### Requirement: Deep check on the strongest available model
The deep check SHALL run on the Support Assistant engine with the strongest text model the firm has its own key for, in the ranked order Claude Opus 5.5, GPT-5.5, Gemini 4 Carbon, unless CapHive pinned a model for the firm, and SHALL never use CapHive's own keys.

#### Scenario: Strongest model chosen
- **WHEN** the firm has Gemini and Anthropic keys and no pinned model
- **THEN** the deep check runs on Claude Opus 5.5

#### Scenario: Pinned model
- **WHEN** CapHive pinned GPT-5.5 for a firm with an OpenAI key
- **THEN** the deep check runs on GPT-5.5

#### Scenario: No key for a text model
- **WHEN** the firm has no Anthropic, OpenAI or Google key
- **THEN** no deep check starts and the card says "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings."

#### Scenario: Model declines
- **WHEN** the chosen model declines to answer
- **THEN** the deep check is retried once on the next ranked model the firm has a key for, and fails with the standard failure message if none is left

### Requirement: Deep answer limits per firm
The system SHALL limit deep answers per user per day and lookups per deep answer using per-firm values with defaults and ceilings set by CapHive, SHALL count each deep answer against the user's Support Assistant questions for the day, and SHALL allow one running deep answer per user.

#### Scenario: Daily deep-answer limit
- **WHEN** a user has had 20 deep answers today at a firm with the default allowance and asks a type C question
- **THEN** no deep check starts and the card says "You've reached today's limit of 20 deep answers. Ask again tomorrow."

#### Scenario: Shared question count
- **WHEN** a user's Support Assistant questions today have reached the firm's limit
- **THEN** no deep check starts and the card shows the Support Assistant's daily-limit message

#### Scenario: One at a time
- **WHEN** a user asks a second type C question while a deep check of theirs is running
- **THEN** no new deep check starts and Jarvis says "I'm still working on your last 'why' question — I'll tell you when it's ready."

#### Scenario: Firm override
- **WHEN** CapHive sets the firm's deep answers a day to 40
- **THEN** the 21st deep answer that day starts and the 41st is refused

#### Scenario: Lookups per deep answer
- **WHEN** a deep check reaches the firm's lookups per deep answer
- **THEN** it answers from what it has found, as the Support Assistant does at its limit

### Requirement: Quick dig, then ready answers
The system SHALL deliver a deep answer live when it finishes within 30 seconds, SHALL otherwise tell the user it will keep working and keep the answer under Ready answers when it finishes within 5 minutes, and SHALL show progress in plain words while it runs.

#### Scenario: Finished within 30 seconds
- **WHEN** a deep check finishes 28 seconds after the question
- **THEN** the answer card replaces the progress card and the spoken summary is read

#### Scenario: Past 30 seconds
- **WHEN** a deep check is still running 30 seconds after the question
- **THEN** Jarvis says "This needs longer. I'll keep working and put the answer under Ready answers." and the check continues

#### Scenario: Ready answer delivered later
- **WHEN** a deep check finishes after the 30-second mark
- **THEN** the launcher shows "1 answer ready" and opening it under Ready answers shows the card and marks it read

#### Scenario: Failure or time-out
- **WHEN** a deep check fails or runs past 5 minutes
- **THEN** the card says "I couldn't finish looking into this. Please try again, or pass it to CapHive support."

#### Scenario: Progress in plain words
- **WHEN** a deep check reads code, guides or records
- **THEN** the progress card shows the Support Assistant's fixed labels and never a file, table or tool name

### Requirement: Context pack
Before the deep check starts, the system SHALL hand it the question, the page record the user may see, that record's history and workflow status, and the lookups the fast brain made in this turn, each as a citable lookup, within fixed size limits.

#### Scenario: Page record and recent lookups handed over
- **WHEN** the user asks a type C question from Kotak's commitment page after a fee lookup
- **THEN** the deep check starts with the commitment, its history, its workflow status and the fee lookup already read and citable

#### Scenario: Page record the user cannot see
- **WHEN** the page names a record the user may not see
- **THEN** the context pack leaves the page record out

### Requirement: Diagnostic checklists
The system SHALL run a fixed checklist of read-only lookups before the deep check writes, for a notice not received, a remittance status or amount, and a fee or ledger figure that looks wrong, when the question and its record are clear, and SHALL accept only a verdict from that checklist's list that cites one of its checks.

#### Scenario: Notice not received
- **WHEN** the user asks "Why didn't Nair Trust get the Call 4 notice?"
- **THEN** the notice checklist runs and the answer's verdict is "No subscribed contact", citing the notice status check

#### Scenario: Verdict outside the list
- **WHEN** the deep check writes a verdict that is not in the checklist's list or cites no check
- **THEN** the verdict is replaced by "Can't tell" and the answer is marked for review

#### Scenario: Record not clear
- **WHEN** the question names no record and the page has none
- **THEN** no checklist runs and the deep check works without one

### Requirement: Rebuilt figures
The system SHALL offer read-only lookups that rebuild a ledger entry's amount from its stored breakdown and an investor commitment's balance from its remittances, returning the arithmetic and the difference from the recorded figure.

#### Scenario: Ledger entry rebuilt
- **WHEN** Kotak's Q3 management fee entry is rebuilt
- **THEN** the lookup returns 2.25% × ₹56,00,00,000.00 × 92 / 365 = ₹31,75,890.41, the adjustment −₹25,890.41, the recorded ₹31,50,000.00 and a difference of ₹0.00

#### Scenario: Formula shape not recognised
- **WHEN** the entry's formula is not a shape the lookup can rebuild
- **THEN** the lookup returns "can't rebuild this entry" with its breakdown and no recomputed amount

#### Scenario: Commitment balance
- **WHEN** Arora Holdings' Fund II commitment balance is explained
- **THEN** the lookup returns committed, called, collected and uncalled with the remittances that add up to each

### Requirement: Verified key figures
Each key figure in a deep answer SHALL cite the lookup it came from, and the system SHALL show it as verified only when its value appears in that lookup's result; otherwise it SHALL show it greyed as "not verified".

#### Scenario: Figure found in its lookup
- **WHEN** a key figure "₹31,50,000.00 charged" cites the ledger lookup that returned 3150000.0
- **THEN** it is shown with a tick and its source label

#### Scenario: Figure not found
- **WHEN** a key figure cites a lookup whose result does not hold that value
- **THEN** it is shown greyed with "not verified"

#### Scenario: Unknown source
- **WHEN** a key figure cites a lookup this deep check never made
- **THEN** it is shown greyed with "not verified"

### Requirement: Spoken summary read as written
The deep answer's spoken summary SHALL be at most three sentences with at most two figures, each of which is a verified key figure, and SHALL be read word for word; otherwise the voice SHALL say "Here's what I found." and the screen carries the answer.

#### Scenario: Read as written
- **WHEN** the spoken summary passes the checks
- **THEN** it is read word for word and each key point is lit while its sentence is spoken

#### Scenario: Spoken figure not a verified key figure
- **WHEN** the spoken summary names a figure that is not a verified key figure
- **THEN** the voice says "Here's what I found."

#### Scenario: Summary too long
- **WHEN** the spoken summary has more than three sentences or more than two figures
- **THEN** the voice says "Here's what I found."

#### Scenario: Access reply on both brains
- **WHEN** either brain's answer is about who may see or do something
- **THEN** the only text shown or spoken is the fixed access reply

### Requirement: Evidence-bound key points
Each key point SHALL cite at least one lookup, guide or code read this deep check made, and the system SHALL check each cited point against its cited evidence before showing it; a point without evidence or found unsupported SHALL be moved under "Could not check".

#### Scenario: Supported point kept
- **WHEN** a key point cites the side letter lookup and the check finds it supported
- **THEN** it is shown as a key point

#### Scenario: Unsupported point moved
- **WHEN** a key point cites nothing or the check finds it unsupported
- **THEN** it is shown under "Could not check" in the full answer and not spoken

#### Scenario: Evidence check unavailable
- **WHEN** the evidence check fails or times out
- **THEN** key points are shown marked "not checked" and the spoken summary is replaced by "Here's what I found."

### Requirement: Filtered before shown or spoken
Every part of a deep answer SHALL pass the Support Assistant's answer filter before it reaches the screen or the voice, and the voice model SHALL never receive code or code-lookup output.

#### Scenario: Code removed before speaking
- **WHEN** the deep check's text holds a file path or class name
- **THEN** it is removed from every part before display and before the spoken summary is checked

#### Scenario: Voice model gets only the script
- **WHEN** a deep answer is delivered to a live voice session
- **THEN** the voice model receives only the filtered spoken summary

### Requirement: Typed mode and the front door
CapHive SHALL set each firm's front door to Support Assistant, Both or Jarvis; with Jarvis the Support Assistant launcher SHALL open Jarvis in typed mode on the same conversation history, and with voice answers off typed mode SHALL work without a Gemini key.

#### Scenario: Front door Jarvis
- **WHEN** a firm's front door is Jarvis and a GP clicks the assistant icon
- **THEN** the Jarvis panel opens in typed mode and "Earlier conversations" lists their Support Assistant transcripts

#### Scenario: Front door Both
- **WHEN** a firm's front door is Both
- **THEN** the assistant icon opens the Support Assistant and the Jarvis panel offers deep answers

#### Scenario: Jarvis must be on
- **WHEN** CapHive sets the front door to Both or Jarvis for a firm without Jarvis switched on
- **THEN** the setting is refused with "Jarvis must be switched on for this firm first."

#### Scenario: Voice off without a Gemini key
- **WHEN** voice answers are off and the firm has no Gemini key
- **THEN** typed questions are answered, type A and B by the engine's quick profile and type C by the deep check

#### Scenario: WhatsApp unchanged
- **WHEN** a firm's front door is Jarvis and a GP asks on WhatsApp
- **THEN** the Support Assistant answers as before

### Requirement: Deep answers stay within the firm and the user
Deep answers, ready answers and their records SHALL be visible only to the user who asked and their firm's admins on the activity screen, and the deep check SHALL be refused while support is signed in as a client.

#### Scenario: Other firm refused
- **WHEN** a user of another firm requests a deep answer or ready answer by id
- **THEN** the request is refused and nothing is shown

#### Scenario: Login as refused
- **WHEN** CapHive support signed in as a client asks a type C question
- **THEN** no deep check starts
