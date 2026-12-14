# Spec Delta

## Purpose

Lets an investor contact who opens a KYC email link (Request updates, Request to add KYC, the reminder)
complete the CKYC/KRA lookup, OTP and review for that KYC without logging in, limited to the link's KYC,
person and lifetime.

## ADDED Requirements

### Requirement: The registry lookup accepts the KYC email link
Every step of the CKYC/KRA lookup for a KYC SHALL accept that KYC's email link in place of a login: the
lookup form submit (Next and Continue without CKYC/KRA), the KRA step and its retry, the CKYC fetch, sending
and resending the CKYC OTP, choosing one of several CKYC records, submitting the OTP, the review screen,
Use selected, Select CKYC Data / Select KRA Data, Continue without Selecting, Re-fetch, and Back to the lookup
form. Each such step SHALL act as the link's person, with the same rights that person has on the KYC when
logged in.

#### Scenario: CKYC lookup from the link while logged out
- **WHEN** an investor contact, not logged in, opens the KYC email link and submits the lookup form with a PAN and mobile
- **THEN** the CKYC OTP screen is shown, not the login page

#### Scenario: OTP and review from the link
- **WHEN** the investor submits the right OTP on that screen and clicks Use selected on the review screen
- **THEN** the chosen fields are copied into the KYC and the KYC form opens, still without a login

#### Scenario: KRA lookup and retry from the link
- **WHEN** an investor contact, not logged in, opens the link of a KYC whose fund has KRA on, submits PAN and date of birth, and on a failed answer corrects the date of birth and clicks Try again
- **THEN** each step shows the KRA step for that KYC, not the login page

#### Scenario: Several CKYC records from the link
- **WHEN** CKYC returns several records for the PAN and the investor picks one from the link
- **THEN** the OTP is sent for that record and the OTP screen is shown

#### Scenario: Re-fetch from the review screen on the link
- **WHEN** the investor, on the link, clicks Re-fetch CKYC Data on the review screen
- **THEN** CKYC is searched again under the existing OTP rules and the OTP screen opens on the link

#### Scenario: Continue without CKYC/KRA from the link
- **WHEN** the investor clicks Continue without CKYC/KRA on the lookup form opened from the link
- **THEN** the KYC form (or the document upload page) opens on the link

### Requirement: Every screen of the lookup keeps the link
Every button, form and link of the lookup screens that leads to another lookup step, back to the lookup form,
or on to the KYC form or document upload SHALL carry the email link when the screen was opened from it, so
the next step is reached without a login.

#### Scenario: Back from the KRA step
- **WHEN** the investor, on the link, clicks Back on the KRA step
- **THEN** the lookup form for the same KYC opens on the link

#### Scenario: Resend OTP
- **WHEN** the investor, on the link, clicks Resend OTP
- **THEN** a new OTP is sent under the existing resend rules and the OTP screen stays on the link

### Requirement: A step from the link acts as the link's person
When a browser that is logged in as one user opens a lookup step with a KYC email link for another person,
that step SHALL act as the link's person for the link's KYC. Steps opened without the link SHALL act as the
logged-in user, as today.

#### Scenario: Logged in as another investor
- **WHEN** a browser logged in as an investor of another firm opens the link for KYC 2027 and clicks Next on the lookup form
- **THEN** the lookup continues for KYC 2027 as the link's person and the browser is not sent to the home page

#### Scenario: Same browser without the link
- **WHEN** the same browser then opens its own home page without the link
- **THEN** it acts as the logged-in user

### Requirement: A link reaches only its own KYC
A lookup step carrying a KYC email link SHALL be refused, with the same "link has expired or is invalid"
answer as the link page, when the step's KYC, or the CKYC/KRA record it acts on, belongs to a different KYC
than the link's. A refused step SHALL NOT call CKYC or KRA and SHALL NOT change any data.

#### Scenario: Link used on another KYC's step
- **WHEN** a link for KYC 2027 is sent with the lookup form of KYC 2028
- **THEN** the "link has expired or is invalid" page is shown and KYC 2028 is unchanged

#### Scenario: Link used on another KYC's CKYC record
- **WHEN** a link for KYC 2027 is sent with the OTP submit of a CKYC record of KYC 2028
- **THEN** the step is refused and no CKYC call is made

### Requirement: The link's existing limits apply to every lookup step
Each lookup step carrying a KYC email link SHALL apply the link's existing limits: a valid, unexpired link;
a person still entitled to the KYC; and a KYC not submitted or verified. A step past those limits SHALL give
the same answer as the link page gives today and SHALL NOT call CKYC or KRA.

#### Scenario: Expired link
- **WHEN** a link older than its 30 days is used on the lookup form submit
- **THEN** the "link has expired or is invalid" page is shown

#### Scenario: Submitted KYC
- **WHEN** the link is used on a lookup step after the KYC was submitted
- **THEN** the step is refused and the KYC is unchanged

#### Scenario: Contact's access removed
- **WHEN** the link's person is no longer an approved contact of the KYC's investor
- **THEN** the step is refused with the "link has expired or is invalid" page

### Requirement: No mobile on file from the link
When the CKYC 1.0 fetch cannot send an OTP because the KYC has no usable mobile, a step opened from the
link SHALL return to the lookup form of that KYC on the link with the message, instead of a page only the
fund can use.

#### Scenario: Missing mobile
- **WHEN** the investor, on the link, reaches the CKYC fetch with no usable mobile
- **THEN** the lookup form opens on the link with the missing-mobile message
