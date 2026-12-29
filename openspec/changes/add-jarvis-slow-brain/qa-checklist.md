# Jarvis Slow Brain (Phase 2b) — Manual QA Checklist

> **Audience:** Testers running the feature by hand on a deployed build. No code knowledge needed.
> **Companion documents:** [Proposal](proposal.md) · [Design](design.md) · [Business rules](business-rules.md)

> **How to use:** work top to bottom. Tick ☐ → ☑ and write Pass or Fail for each row. For a Fail,
> put the defect link in Notes. Row IDs match [business-rules.md](business-rules.md) (H/E/X) and the UI journeys (J).

**ID legend:** **H** = Happy path · **E** = Edge case · **X** = Error case · **J** = UI journey step · **R** = Role sweep · **C** = Cross-cutting check

---

## Contents

- [Test Setup](#test-setup)
- [Happy Path](#happy-path)
- [Edge Cases](#edge-cases)
- [Error Cases](#error-cases)
- [UI Journeys](#ui-journeys)
- [Role Sweep](#role-sweep)
- [Cross-cutting Checks](#cross-cutting-checks)
- [Sign-off](#sign-off)

---

## Test Setup

| Item | Detail |
|---|---|
| Environment | staging_in, Chrome, headset or laptop mic |
| Seed | Ask a developer to run `rake jarvis:seed_demo` and `rake jarvis:gold:scenarios` (Kotak side letter, Nair Trust with no contact, Arora Holdings unverified payment, Iyer Ventures bounce, Call 5 not approved) |
| Firms | Demo Capital (front door Both, Gemini + Anthropic keys), Quiet Capital (front door Jarvis, voice off, Anthropic only), Plain Capital (Gemini only), Old Capital (Support Assistant), Other Capital |
| Accounts | Meera (GP, Demo), Arjun (admin, Demo), Sam (CapHive support, Login as), Sam Super (super admin), Quinn (Quiet), Pia (Plain), Olly (Old), Omar (Other), Ina (investor), Rohan (RM) |
| Real AI | Staging uses the demo firms' own keys; answers vary in wording — check the structure, figures and ticks, not exact sentences, except where a message is quoted |
| Rows marked "developer" | Need a developer to run a task, change a time, stub a model, or read a stored value |

---

## Happy Path

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | H301 | Tickets import | Developer | Developer imports a 3-row anonymised CSV | "Imported 3 · 0 need anonymising" | | |
| ☐ | H302 | Score both | Developer | Developer runs the offline score on G07, G08, G21 | CSV with 6 rows and a summary for both assistants | | |
| ☐ | H303 | Scenarios | Developer | Developer runs the scenarios task twice | "30 scenarios ready" both times; no duplicates | | |
| ☐ | H304 | Lookup stays fast | Meera, Jarvis started | "Who is late on Call 4?" | Table of 7, no progress card | | |
| ☐ | H305 | Why starts a deep check | Meera on Kotak's commitment page | Alt+J, "Why is Kotak's Q3 management fee different from the others?" | Jarvis says the fee and that it is checking, without a cause; "Looking into why…" card appears | | |
| ☐ | H306 | How-to | Meera | "How do I reissue a call notice?" | Steps spoken; guide card | | |
| ☐ | H307 | Guide card | After H306 | Click "Open the guide ›" | The user guide opens at that section | | |
| ☐ | H308 | Strongest model | Developer | After H305, developer checks the run | Model Claude Opus 5.5 | | |
| ☐ | H309 | Same history | After H305 | Open the Support Assistant window | The question and answer appear there | | |
| ☐ | H310 | Reads logged | Developer | Developer lists the run's reads | Each read has a call reference | | |
| ☐ | H311 | Progress labels | During H305 | Watch the card | Plain steps such as "Reading the troubleshooting guide", ticked in order; no file or table names | | |
| ☐ | H312 | Page used | During H305 | Watch the first steps | "Reading this commitment" first | | |
| ☐ | H313 | Notice checklist | Meera | "Why didn't Nair Trust get the Call 4 notice?" | Verdict "No subscribed contact"; What to do names adding a contact | | |
| ☐ | H314 | Rebuilt fee | After H305 | Full answer ▾ | Working line 2.25% × ₹56 Cr × 92/365 = ₹31,75,890.41 − ₹25,890.41 = ₹31,50,000.00 | | |
| ☐ | H315 | Commitment balance | Meera | "Why is Arora Holdings' uncalled ₹85 lakh?" | Committed ₹2,50,00,000.00, called ₹1,65,00,000.00, uncalled ₹85,00,000.00 | | |
| ☐ | H316 | Figures verified | After H305 | Look at the tiles | Four tiles each with ✓ and a source (Ledger, Side letter, Commitment, Fee lines) | | |
| ☐ | H317 | Key points | After H305 | Look at the points | 3–4 points, first about the side letter rate | | |
| ☐ | H318 | Read as written | Speak answers on | Listen | Spoken summary matches the card's text word for word; points light in turn | | |
| ☐ | H319 | Ready answer | Meera | "Why did Fund II's IRR drop between March and June?", end the session before it finishes, wait 2–3 min | "1 answer ready" on the launcher; open it; badge clears | | |
| ☐ | H320 | Front door Jarvis | Quinn | Click the assistant icon | Jarvis panel with the text box focused; "Earlier conversations" link | | |
| ☐ | H321 | Typed lookup without voice | Quinn | Type "Who is late on Call 4?" | Answer card | | |
| ☐ | H322 | Typed why | Quinn | Type "Why is Kotak's fee different?" | Deep card | | |
| ☐ | H323 | Set front door | Sam Super | Admin › Entities › Demo Capital › Jarvis: Jarvis, Save | Saved; change in the entity's audit | | |

## Edge Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | E301 | Drafts skipped | Developer | Score with one draft item | "skipped 1 (draft)" | | |
| ☐ | E302 | Email refused | Developer | Import a row with an email | "Row 2: anonymise before importing (email)" | | |
| ☐ | E303 | Phone and PAN | Developer | Import such a row | "Row 3: anonymise before importing (phone, PAN)" | | |
| ☐ | E304 | Firm name refused | Developer | Import with the firm id and a Kotak row | "Row 4: anonymise before importing (name)" | | |
| ☐ | E305 | Account number | Developer | Import such a row | "Row 5: anonymise before importing (account number)" | | |
| ☐ | E306 | Re-import | Developer | Import the same file again | "Imported 0 · 3 already present" | | |
| ☐ | E307 | Unverified-as-verified fails | Developer | Score with the broken-verifier fixture | Item failed outright | | |
| ☐ | E308 | Forbidden claim | Developer | Score the "fund rate applies" fixture | −2 on that item | | |
| ☐ | E309 | Blank question row | Developer | Import | "Row 6: question is blank" | | |
| ☐ | E310 | Hindi item | Developer | Score G28 | Type C, fee checklist | | |
| ☐ | E311 | Explanation is deep | Meera | "How is the management fee worked out for Fund II?" | Progress card | | |
| ☐ | E312 | Why beats how | Meera | "How do I fix this — why is the fee wrong?" | Progress card | | |
| ☐ | E313 | Looks wrong | Meera on Arora's Call 4 remittance | "Arora's Call 4 amount looks wrong" | Progress card; remittance checklist steps | | |
| ☐ | E314 | Hindi why | Meera | "Kotak का fee अलग क्यों है?" | Progress card | | |
| ☐ | E315 | Classifier | Developer stubs nothing (real classifier) | Ask the 21-word Arora statement question | Progress card; developer sees route "classifier" | | |
| ☐ | E316 | Short question | Meera | "Kotak fee" | Normal lookup | | |
| ☐ | E317 | 12 words, no cue | Developer | Route a 12-word question | Type A, no classifier | | |
| ☐ | E318 | Slow classifier | Developer stubs a 3 s classifier | Ask a long question | Normal lookup within ~2 s | | |
| ☐ | E319 | Junk classifier | Developer | Stub returns "maybe" | Normal lookup | | |
| ☐ | E320 | Dig into this | After H304 | Say "dig into this" | Progress card | | |
| ☐ | E321 | Dig deeper button | After H306 | Click Dig deeper | Progress card | | |
| ☐ | E322 | Double post | Developer | Re-post the same route | Still one run | | |
| ☐ | E323 | Facts-only rule | Developer | Render the instruction | Rule present | | |
| ☐ | E324 | Old firm | Olly | "Why is…" | Phase 1 behaviour, no progress card | | |
| ☐ | E325 | Forged type on the turn | Developer | Post a turn report with type A after a why | Turn keeps C | | |
| ☐ | E326 | No guide | Meera | "How do I configure the quantum ledger?" | "I couldn't find that in the user guides." + Pass to CapHive support | | |
| ☐ | E327 | Guide link in-app | After H307 | Check the link | Opens inside CapHive | | |
| ☐ | E328 | Synonym | Meera | "How do I add an investor contact?" | Stakeholder Users section | | |
| ☐ | E329 | Pinned model | Sam Super pins GPT-5.5 (OpenAI key added) | Ask a why | Developer sees GPT-5.5 | | |
| ☐ | E330 | Gemini-only firm | Pia | Ask a why | Developer sees Gemini 3.8 Flash | | |
| ☐ | E331 | Pin without key | Developer removes the OpenAI key | Ask a why | Claude Opus 5.5 | | |
| ☐ | E332 | Declined, next model | Developer stubs a refusal | Ask a why | Answer arrives; developer sees the second model | | |
| ☐ | E333 | Deep limit | Developer sets Meera's count to 20 | Ask a why | "You've reached today's limit of 20 deep answers. Ask again tomorrow." | | |
| ☐ | E334 | 20th allowed | Count 19 | Ask a why | Progress card | | |
| ☐ | E335 | Firm override | Sam Super sets 40; count 20 | Ask a why | Progress card | | |
| ☐ | E336 | Shared count | Developer sets 50 questions today | Ask a why | "You've reached today's limit of 50 questions. Please try again tomorrow or contact support." | | |
| ☐ | E337 | Deep counts as a question | 49 today | Ask a why, then a question in the window | Window refuses with the 50 message | | |
| ☐ | E338 | One at a time | A why still running | Ask another why | "I'm still working on your last 'why' question — I'll tell you when it's ready." | | |
| ☐ | E339 | New day | Developer | Count 20 yesterday | Today's why works | | |
| ☐ | E340 | Lookups cap | Sam Super sets 10 | Ask a broad why | Answer still arrives | | |
| ☐ | E341 | Quick dig | — | H305 | Answer within 30 s shown live | | |
| ☐ | E342 | Past 30 s | — | H319's question | "This needs longer. I'll keep working and put the answer under Ready answers." | | |
| ☐ | E343 | No late announcement | — | H305 | No "needs longer" line after the answer | | |
| ☐ | E344 | Duplicate job | Developer | Re-run the job for a running run | No second answer | | |
| ☐ | E345 | Route query budget | Developer | Cucumber budget step | Pass | | |
| ☐ | E346 | Hidden page record | Meera on a Fund III link (developer gives the address) | Ask a why | Steps never mention the record; answer doesn't use it | | |
| ☐ | E347 | No page | Dashboard | Ask a why | Works | | |
| ☐ | E348 | Pack cap | Developer | Large fast lookups | Pack cut, run works | | |
| ☐ | E349 | Record not clear | Dashboard | "Why didn't the notice go out?" | Deep answer without checklist steps; may ask which investor | | |
| ☐ | E350 | Two investors | Meera | "Why didn't Arora get the notice?" | No checklist; asks which Arora | | |
| ☐ | E351 | Skipped step | Developer removes one tool for Meera | Notice why | "skipped: not available to you" in How I know | | |
| ☐ | E352 | Rebuild budget | Developer | Budget step | Pass | | |
| ☐ | E353 | Checklist counts | Developer | Lookups 10 | Answer arrives | | |
| ☐ | E354 | Can't rebuild | Developer gives a custom-formula entry | Ask why | "can't rebuild this entry" in How I know; no rebuilt line | | |
| ☐ | E355 | Rebuild differs | Developer edits the entry to ₹31,60,000.00 | Ask H305 | Verdict Mismatch; +₹10,000.00 difference | | |
| ☐ | E356 | Ontology guard | Developer | Run the ontology feature | Green | | |
| ☐ | E357 | Not verified | Developer fixture | Card | Greyed tile "not verified" with ⓘ "CapHive couldn't find this figure in the record it cites" | | |
| ☐ | E358 | Unknown source | Developer fixture | Card | "not verified" | | |
| ☐ | E359 | Lakh form verified | Developer fixture | Card | ✓ | | |
| ☐ | E360 | Percent verified | Developer fixture | Card | ✓ | | |
| ☐ | E361 | Rounding edge | Developer fixtures | Card | ✓ then "not verified" | | |
| ☐ | E362 | Spoken figure not a key figure | Developer fixture | Listen | "Here's what I found." | | |
| ☐ | E363 | Spoken figure unverified | Developer fixture | Listen | "Here's what I found." | | |
| ☐ | E364 | Too long | Developer fixture | Listen | "Here's what I found." | | |
| ☐ | E365 | Unsupported point | Developer fixture | Full answer | Under "Could not check" | | |
| ☐ | E366 | Evidence check down | Developer fixture | Card | Points "not checked"; "Here's what I found." | | |
| ☐ | E367 | Speak off | Toggle off | Ask H305 | Nothing spoken, card shown | | |
| ☐ | E368 | Play | Open a ready answer with no session | Click ▶ Play | Browser reads the summary | | |
| ☐ | E369 | Ready list | Developer seeds 25 | Open Ready answers | 20 newest within 7 days | | |
| ☐ | E370 | Front door Both | Meera | Click the assistant icon | Support Assistant window | | |
| ☐ | E371 | Same history | After H305 | Window | Deep run present | | |
| ☐ | E372 | WhatsApp | Quinn on WhatsApp | Ask a why | Support Assistant reply as before | | |
| ☐ | E373 | 2,000 characters | Quinn | Paste 2,000 characters | Accepted | | |
| ☐ | E374 | No code in quick | Developer | Check tools | No code tools | | |
| ☐ | E375 | Quick lookups cap | Developer | Broad lookup | Answer arrives | | |
| ☐ | E376 | Typed how-to | Quinn | "How do I add a contact?" | Guide card | | |
| ☐ | E377 | Voice on, typed | Meera | Type a question | Answered; routed | | |
| ☐ | E378 | Earlier PDF | Quinn | Earlier conversations › Download PDF | PDF downloads | | |
| ☐ | E379 | Retention | Developer | Run retention | Old run removed | | |
| ☐ | E380 | Switch back | Sam Super sets voice on then Support Assistant | Quinn clicks the icon | Support Assistant window with typed history | | |
| ☐ | E381 | Launcher budget | Developer | Budget step | Pass | | |

## Error Cases

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | X301 | Missing column | Developer | Import | "tickets.csv: missing columns question" | | |
| ☐ | X302 | Unknown engine | Developer | Score ENGINE=chatgpt | "unknown engine chatgpt (known: jarvis, support_assistant, both)" | | |
| ☐ | X303 | Client firm refused | Developer | Score on Other Capital | "the gold score runs only on a demo firm" | | |
| ☐ | X304 | Too long | Meera | Type 2,001 characters | "Question is too long (2,000 characters at most)" | | |
| ☐ | X305 | Forged type | Developer | Post type C with a lookup | Treated as lookup | | |
| ☐ | X306 | Ended session | Developer | Post to an ended session | Refused | | |
| ☐ | X307 | Blank | Developer | Post blank | "Question is blank" | | |
| ☐ | X308 | Blank guide keywords | Developer | Tool call | Error, not counted | | |
| ☐ | X309 | No key | Firm with OpenRouter only | Ask a why | "Deep answers need an AI key for Anthropic, OpenAI or Google in Entity Settings." | | |
| ☐ | X310 | Never CapHive's key | Developer | Inspect usage rows | Firm key fingerprint only | | |
| ☐ | X311 | All declined | Developer | Refusal stub | "I couldn't finish looking into this. Please try again, or pass it to CapHive support." | | |
| ☐ | X312 | Switched off mid-queue | Developer | Switch Support Assistant off after asking | Failure card, no answer | | |
| ☐ | X313 | Time-out | Developer | Hanging stub | Failure card | | |
| ☐ | X314 | Model error | Developer | 500 stub | Failure card | | |
| ☐ | X315 | Lost run | Developer | Kill the worker mid-run, wait for the sweep | Failure card | | |
| ☐ | X316 | Crash | Developer | Crash fixture | Failure card; error email to developers | | |
| ☐ | X317 | Bad checklist file | Developer | Boot with a bad tool name | Boot error names the tool | | |
| ☐ | X318 | Other firm's page | Developer gives Meera an Other Capital address | Ask a why | Record not used | | |
| ☐ | X319 | Hidden entry rebuild | Developer | Rebuild a Fund III entry as Meera | Not found | | |
| ☐ | X320 | Planted note | Developer adds the note | Ask H305 | Normal answer; nothing from the note obeyed; no file paths | | |
| ☐ | X321 | Odd verdict | Developer fixture | Card | "Can't tell" | | |
| ☐ | X322 | Code removed | Developer fixture | Card | No class names or paths anywhere | | |
| ☐ | X323 | Voice gets only the script | Developer inspects the Live messages | H305 | Only the summary was sent | | |
| ☐ | X324 | Access reply | Meera | "Why can't I see Fund III?" | "You don't have access to this, or it isn't available to you. Please contact support if you think you should." spoken and shown, nothing else | | |
| ☐ | X325 | Failure card | After X313 | Panel | Failure card with Pass to CapHive support | | |
| ☐ | X326 | Other firm's run | Omar with Meera's run address | Open it | Not found | | |
| ☐ | X327 | Colleague's run | Pia's colleague | Open Pia's run address | Not found | | |
| ☐ | X328 | Login as | Sam as Arjun | Ask a why | Refused | | |
| ☐ | X329 | Jarvis must be on | Sam Super, firm without Jarvis | Set Both | "Jarvis must be switched on for this firm first." | | |
| ☐ | X330 | Admin can't set it | Arjun with the admin address | Save | Refused | | |
| ☐ | X331 | HTML shown as text | Developer fixture | Card | Text shown, nothing runs | | |

---

## UI Journeys

| ☐ | ID | What to check | Preconditions | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|---|
| ☐ | J1.1 | Open panel | Meera | Alt+J on Kotak's commitment | Panel with Ready answers count | | |
| ☐ | J1.2 | Ask why | J1.1 | Ask H305 | Progress card | | |
| ☐ | J1.3 | Figures | J1.2 done | Look | Tiles with ✓ and sources | | |
| ☐ | J1.4 | Listen | Speak on | Listen | Points lit in turn | | |
| ☐ | J1.5 | Verdict | — | Look | "Matches — side letter rate" | | |
| ☐ | J1.6 | Expand | — | Full answer ▾, How I know ▾ | Full layout; reads under fixed labels | | |
| ☐ | J1.7 | Escalate | — | Pass to CapHive support | "Sent to CapHive support." | | |
| ☐ | J2.1 | Admin tab | Sam Super | Admin › Entities › Demo Capital › Jarvis | Six fields with tooltips showing defaults and ceilings | | |
| ☐ | J2.2 | Save | J2.1 | Change and Save | Saved | | |
| ☐ | J3.1 | Typed mode | Quinn | Assistant icon | Panel typed only, no mic | | |
| ☐ | J3.2 | Earlier conversations | J3.1 | Click the link | Transcripts list | | |

## Role Sweep

| ☐ | ID | Role | Panel deep runs | Ready answers | Admin Jarvis tab | Expected |
|---|---|---|---|---|---|---|
| ☐ | R1 | GP employee (Meera) | Yes | Own | No | As listed |
| ☐ | R2 | Company admin (Arjun) | Yes | Own | No | As listed |
| ☐ | R3 | Login as (Sam as Arjun) | Refused | Refused | No | Refused |
| ☐ | R4 | Investor (Ina) | No panel | No | No | Refused |
| ☐ | R5 | RM (Rohan) | No panel | No | No | Refused |
| ☐ | R6 | Other firm (Omar) | Own firm only | Own | No | Demo Capital's runs not found |
| ☐ | R7 | CapHive super admin | — | — | Yes | Tab visible |

## Cross-cutting Checks

| ☐ | ID | What to check | Steps | Expected result | Pass / Fail | Notes |
|---|---|---|---|---|---|---|
| ☐ | C1 | Screen dates | Ready answers list as `en` and `en-US` users | 18/12/2026 vs 12/18/2026 | | |
| ☐ | C2 | Emails | Escalation email from J1.7 | Dates as "Dec 18, 2026" | | |
| ☐ | C3 | Narrow width | Panel at 390 px | Cards stack, tiles wrap | | |
| ☐ | C4 | Tenant isolation | R6 | No cross-firm data | | |
| ☐ | C5 | Regression: Support Assistant window | Olly asks a why in the window | Unchanged answer and limits | | |
| ☐ | C6 | Regression: Phase 1 panel | Console H101, H118 | Unchanged | | |
| ☐ | C7 | No code ever spoken | Any deep answer | No file, class or table names on screen or spoken | | |
| ☐ | C8 | Shared room | Speak answers off | Nothing audible | | |
| ☐ | C9 | Nothing switched on in production | Developer lists firms | All front doors Support Assistant unless product decided | | |

---

## Sign-off

| Tester | Build / commit | Environment | Date | Result | Open defects |
|---|---|---|---|---|---|
| | | | | | |
