# Spec Delta

## MODIFIED Requirements

### Requirement: Save to CapHive message shortcut
The Slack app SHALL offer "Save to CapHive" on messages. Choosing it SHALL open a form with
Save as (the kinds the connection saves), Investor (search), a date (default today, in the
region's time zone) and Text (prefilled with the message as plain text, editable), and a line
"Posted by <poster> in #<channel>". The form SHALL show only the chosen kind's fields: a note has
Date; a task has Due date and Assign to; a calendar event has Day, Starts and Ends. Changing Save as
SHALL update the open form to that kind's fields and keep what was already entered. A kind the
connection doesn't save SHALL leave the form as it is, and a change for a form CapHive did not open
SHALL be refused. Submitting SHALL save through capture and replace the form with "Saved to
<investor> · Open in CapHive".

#### Scenario: Form opens
- **WHEN** Raj chooses Save to CapHive on Asha's message "Rhea called: wants to increase commitment by 50L in Fund II" in #fund-ops
- **THEN** the form opens as a Note with Save as, Investor, Date and Text, prefilled with that text, today's date, and "Posted by Asha Menon in #fund-ops"

#### Scenario: Switching to a task
- **WHEN** Raj changes Save as to Task on the open form
- **THEN** the form shows Save as, Investor, Due date, Text and Assign to, with his text kept

#### Scenario: Switching to an event
- **WHEN** Raj changes Save as to Calendar event
- **THEN** the form shows Save as, Investor, Day, Text, Starts and Ends

#### Scenario: Kind not saved
- **WHEN** #fund-ops saves notes only and a change to Task arrives
- **THEN** the form is left as it is

#### Scenario: Another form
- **WHEN** a Save as change arrives for a form CapHive did not open
- **THEN** it is refused and Slack is not called

#### Scenario: Saved from the form
- **WHEN** Raj picks Rhea Family Trust and submits
- **THEN** the note is saved and the form shows "Saved to Rhea Family Trust · Open in CapHive"

#### Scenario: Already saved
- **WHEN** Raj opens Save to CapHive on a message already saved to Rhea Family Trust on Nov 20, 2026
- **THEN** the form shows "Already saved to Rhea Family Trust on Nov 20, 2026. Saving again updates that note." with Rhea preselected
