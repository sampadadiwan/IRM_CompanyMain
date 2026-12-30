# US SPV document templates

> **DRAFT - for legal review, not for use.** Original wording, not checked by a lawyer. US securities, tax and ERISA counsel must review every file before any investor sees one.

## The files

| File | When it is used | Document For tag | Signs |
|---|---|---|---|
| [LLC Operating Agreement](01_llc_operating_agreement.docx) | Formation; each member signs at onboarding | Commitment Template | Member, Manager |
| [Subscription Agreement](02_subscription_agreement.docx) | Onboarding, after KYC and before first funding | Commitment Template | Investor, then Manager |
| [Investor Questionnaire](03_investor_questionnaire.docx) | Onboarding, before the subscription is accepted | Commitment Template | Investor |
| [Private Placement Memorandum](04_private_placement_memorandum.docx) | Syndication, before the investor signs | Commitment Template | None |
| [Side Letter](05_side_letter.docx) | Onboarding, only when extra terms are agreed | Commitment Template | Investor, Manager |
| [Capital Call Notice](06_capital_call_notice.docx) | Closing, and for each later call | Call Template | Manager (optional) |
| [Distribution Notice](07_distribution_notice.docx) | Exit, or any payout | Distribution Template | Manager (optional) |
| [Closing and Welcome Letter](08_closing_welcome_letter.docx) | Closing, after the Manager accepts the subscription | Commitment Template | Manager (optional) |
| [Management Agreement](09_management_agreement.docx) | Formation, once per SPV | See "Management agreement" below | Manager, for both sides |

```mermaid
flowchart LR
  A[Form SPV<br/>01 LLC agreement<br/>09 Management agreement] --> B[Offer<br/>04 PPM]
  B --> C[Onboard<br/>03 Questionnaire<br/>02 Subscription<br/>05 Side letter]
  C --> D[Close<br/>06 Call notice<br/>08 Welcome letter]
  D --> E[Exit<br/>07 Distribution notice]
```

## How to read a template

| You see | Meaning | Who fills it |
|---|---|---|
| `«=fund.name»` | Merge field | CapHive |
| Yellow `[BRACKETED BLANK]` | CapHive has no field for it, or it is a legal choice | Counsel or the GP, in Word, before upload |
| `«x:if(present?)»…«x:else»[BLANK]«x:endIf»` | Prints the value, or the yellow blank when the record is empty | Fill the record in CapHive |
| ☐ | Tick box | The signer |

## How to use them, once approved

1. Fill the yellow blanks in Word. Most are the same for the whole SPV.
2. Remove the DRAFT line from the header **and** footer.
3. Open the SPV, then **Actions → Fund Setup → New Template**. Choose the **Document For** tag above and upload.
4. Add the signature slots. For the PPM, switch off **Generate only when KYC is verified** so it can go out early.
5. Generate for one test investor. Search the PDF for `[`: anything left is an unfilled blank.

| Point to know | Detail |
|---|---|
| Per-investor blanks | Side letter terms, distribution split, acceptance date and entity signatory differ per investor. Generated documents are PDFs, so agree a way to complete these (for example one template per side letter) |
| One upload, many documents | **Generate All Documents** makes every Commitment Template for every investor. Generate the side letter and welcome letter by name only |
| Management agreement | One per SPV, but the upload screen offers no fund-level tag ("Fund Template" exists in the generator only). Until it does, complete this one in Word |
| Fee rates | CapHive stores a percent only. What it applies to and when it is paid is a blank |
| Manager name | Comes from the CapHive account name. Check it is the exact legal name of the manager |
| Tax ID | Never printed. It belongs on Form W-9 or W-8 |
| Eligibility answers | The questionnaire is ticked by hand; CapHive holds no accreditation fields yet |
| Fee line breakdowns | Left out of the notices on purpose: those lists carry no currency, so they use the server's default currency |
| Date style | Record dates always print US style. `date` does so on the US site only |

## Decisions that affect the whole set

| # | Counsel must decide |
|---|---|
| 1 | Rule 506(b) or 506(c). Both versions are written in as "if" statements; delete the one not used |
| 2 | Section 3(c)(1) or 3(c)(7), and the investor cap |
| 3 | The Manager's Advisers Act status, and whether carry needs every investor to be a qualified client |
| 4 | LLC or Series LLC, and the state of formation |
| 5 | Fee basis, timing and cap; carry, preferred return, catch-up and clawback. Wording must match across 01, 02, 04, 05 and 09 |
| 6 | Courts or arbitration, and venue |
| 7 | How benefit plan, tax-exempt and non-U.S. investors are handled |
| 8 | State legends and notices for each investor's state |

## Each template in detail

### 01. LLC Operating Agreement

**File:** [01_llc_operating_agreement.docx](01_llc_operating_agreement.docx)

**Counsel must decide**

- Delaware default: which statute applies if the SPV is formed elsewhere, and whether Series LLC wording is needed (2.5)
- Whether, and how far, to modify the Manager's fiduciary duties; standard of care, indemnity and advancement (10.1 to 10.3)
- Default remedies: interest, reduction of Interest, forced sale, and whether they are enforceable (3.4)
- Fee basis, timing, duration, and whether fees sit inside the Commitment (4.3); expense cap and who bears formation cost (4.4)
- Carry on return of all contributions including fees (as drafted), preferred return, catch-up, tax distributions, clawback (Article 6)
- Whether each investor's carry rate can lawfully be charged (qualified client rule, Advisers Act Rule 205-3)
- Consent and removal thresholds, carry after removal (4.2, 4.8)
- Tax allocations, partnership representative, withholding (Articles 5, 6 and 8), by tax counsel
- Transfers, forced withdrawal price, publicly traded partnership limits (Article 9)
- Audit, report and K-1 dates (Article 7)
- Outside term, courts or arbitration, side letter and MFN disclosure (11.1, 12.2, 12.5)
- Limits on member information rights (7.5)

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `fund.spv_setting.formation_state` | State of formation, two letters |
| `fund.spv_setting.structure_label` | LLC or Series LLC |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `fund.spv_setting.target_company` | Target company |
| `fund.spv_setting.ic_exemption_label` | 3(c)(1) or 3(c)(7) |
| `fund.spv_setting.cap_label` | Investor cap, or "No cap" |
| `entity.primary_email` | Your firm's primary email |
| `fund.fund_signatory.full_name` | Fund signatory's name |
| `investor_kyc.full_name` | Investor's legal name |
| `capital_commitment.folio_id` | Account number |
| `capital_commitment.unit_type` | Class |
| `capital_commitment.money_committed_amount` | Commitment |
| `capital_commitment.date_as_us_commitment_date` | Commitment date |
| `member.investor_name` | Investor |
| `member.folio_id` | Account number |
| `member.unit_type` | Class |
| `member.money_committed_amount` | Commitment |
| `member.date_as_us_commitment_date` | Commitment date |
| `unit.name` | Class name |
| `unit.management_fee` | Class management fee, percent |
| `unit.setup_fee` | Class setup fee, percent |
| `unit.carry` | Class carry, percent |
| `fund.fund_signatory` (condition only) | Fund signatory (user) |
| `capital_commitment` (condition only) | Present when made for one investor |
| `investor_kyc` (condition only) | Investor record; the form shows the individual or the entity version |
| `capital_commitment.commitment_date` (condition only) | Commitment date |
| `capital_commitments` (condition only) | All commitments (fund-level run only) |
| `capital_commitments` (list only) | All commitments (fund-level run only) |
| `fund.fund_unit_settings` (list only) | List of the SPV's classes |

**Blanks with no CapHive field:** `[AGREEMENT DATE]`; `[FORMATION DATE]`; `[PRINCIPAL OFFICE ADDRESS]`; `[REGISTERED AGENT NAME AND ADDRESS]`; `[MASTER LLC NAME AND SERIES PROVISIONS, OR DELETE]`; `[CAPITAL CALL NOTICE PERIOD]`; `[DEFAULT CURE PERIOD]`; `[DEFAULT INTEREST RATE]`; `[DEFAULT REDUCTION PERCENTAGE]`; `[OUTSIDE DATE FOR INVESTMENT]`; `[EXPENSES DEDUCTIBLE IF DEAL FAILS]`; `[MEMBER CONSENT THRESHOLD]`; `[FEE BASIS]`; `[FEE TIMING AND DURATION]`; `[WITHIN OR IN ADDITION TO]`; `[EXPENSE CAP]`; `[TREATMENT OF TARGET FEES]`; `[REMOVAL THRESHOLD]`; `[RESIGNATION NOTICE PERIOD]`; `[CARRY AFTER REMOVAL]`; `[TAX COUNSEL TO CONFIRM OR EXPAND ALLOCATION PROVISIONS]`; `[PREFERRED RETURN AND CATCH-UP, OR STATE "NONE"]`; `[DISTRIBUTION PERIOD]`; `[ASSUMED TAX RATE]`; `[CLAWBACK LIMIT]`; `[IN-KIND VALUATION METHOD]`; `[ANNUAL REPORT DEADLINE]`; `[AUDITED, REVIEWED OR UNAUDITED]`; `[K-1 TARGET DATE]`; `[PERMITTED TRANSFERS, FOR EXAMPLE TO A FAMILY TRUST OR AFFILIATE]`; `[COMPULSORY WITHDRAWAL PRICE]`; `[COUNSEL TO SETTLE FIDUCIARY DUTY MODIFICATIONS]`; `[OUTSIDE TERM]`; `[SIDE LETTER DISCLOSURE AND MOST-FAVORED-NATION TERMS]`; `[COURTS OR ARBITRATION, AND VENUE]`; `[SIGNATORY TITLE]`; `[INVESTOR SIGNATORY NAME]`; `[INVESTOR SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[STATE OF FORMATION]`; `[LLC OR SERIES LLC]`; `[TARGET COMPANY]`; `[3(c)(1) OR 3(c)(7)]`; `[INVESTOR LIMIT]`; `[MANAGER NOTICE EMAIL]`; `[AUTHORIZED SIGNATORY]`; `[CLASS]`; `[COMMITMENT DATE]`

### 02. Subscription Agreement

**File:** [02_subscription_agreement.docx](02_subscription_agreement.docx)

**Counsel must decide**

- Which date is the first sale for Form D: investor signature, acceptance, or another point
- Whether the subscription may be irrevocable, and for how long (1.3)
- Accredited-only, as drafted. Rule 506(b) allows up to 35 non-accredited buyers, with extra disclosure
- Which statements the Rule 506(c) investor must make, and evidence needed (2.3)
- Scope and cap of the investor indemnity (4)
- ERISA, AML and OFAC statements (2.10, 2.11)
- Consent wording for electronic K-1 delivery (6)
- State legends and any state cancellation right (7.6)

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `capital_commitment.folio_id` | Account number |
| `capital_commitment.unit_type` | Class |
| `capital_commitment.money_committed_amount` | Commitment |
| `capital_commitment.date_as_us_commitment_date` | Commitment date |
| `capital_commitment.fund_close` | Closing name |
| `fund.spv_setting.target_company` | Target company |
| `fund.spv_setting.exemption_label` | 506(b) or 506(c) |
| `fund.spv_setting.ic_exemption_label` | 3(c)(1) or 3(c)(7) |
| `fund_unit_setting.management_fee` | Management fee of this investor's class, percent |
| `fund_unit_setting.setup_fee` | Setup fee of this investor's class, percent |
| `fund_unit_setting.carry` | Carry of this investor's class, percent |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `fund.fund_signatory.full_name` | Fund signatory's name |
| `capital_commitment.commitment_date` (condition only) | Commitment date |
| `investor_kyc` (condition only) | Investor record; the form shows the individual or the entity version |
| `fund.fund_signatory` (condition only) | Fund signatory (user) |

**Blanks with no CapHive field:** `[SUBSCRIPTION EXPIRY DATE]`; `[LIMIT ON INVESTOR INDEMNITY, OR DELETE]`; `[PRIVACY NOTICE REFERENCE]`; `[IRS ELECTRONIC K-1 CONSENT LANGUAGE]`; `[STATE SECURITIES LEGENDS, IF ANY]`; `[INVESTOR SIGNATORY NAME]`; `[INVESTOR SIGNATORY TITLE]`; `[ACCEPTED COMMITMENT, IF LOWER; OTHERWISE THE AMOUNT ABOVE]`; `[SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[CLASS]`; `[COMMITMENT DATE]`; `[TARGET COMPANY]`; `[506(b) OR 506(c)]`; `[3(c)(1) OR 3(c)(7)]`; `[MANAGEMENT FEE RATE]`; `[SETUP FEE RATE]`; `[CARRY RATE]`; `[AUTHORIZED SIGNATORY]`

### 03. Investor Questionnaire

**File:** [03_investor_questionnaire.docx](03_investor_questionnaire.docx)

**Counsel must decide**

- All categories and dollar amounts in Parts 1 and 2 against the current rules, including the trust, family office and knowledgeable employee categories
- What counts as reasonable steps under Rule 506(c), including any minimum-investment method (Part 3)
- Look-through tests, including the 40% question (Part 5)
- Whether to add a qualified client question if carry is charged
- Rule 506(d) summary, and who must answer it (Part 7)
- ERISA 25% test wording (Part 6); FINRA 5130 and 5131 need (Part 8)
- How long answers stay valid

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `capital_commitment.folio_id` | Account number |
| `capital_commitment.money_committed_amount` | Commitment |
| `fund.spv_setting.exemption_label` | 506(b) or 506(c) |
| `fund.spv_setting.ic_exemption_label` | 3(c)(1) or 3(c)(7) |
| `investor_kyc` (condition only) | Investor record; the form shows the individual or the entity version |

**Blanks with no CapHive field:** `[OTHER VERIFICATION METHODS COUNSEL ACCEPTS, INCLUDING MINIMUM INVESTMENT AMOUNT]`; `[QUESTIONNAIRE VALIDITY PERIOD]`; `[INVESTOR SIGNATORY NAME]`; `[INVESTOR SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[506(b) OR 506(c)]`; `[3(c)(1) OR 3(c)(7)]`

### 04. Private Placement Memorandum

**File:** [04_private_placement_memorandum.docx](04_private_placement_memorandum.docx)

**Counsel must decide**

- Whether a PPM is needed for an accredited-only offering, or a shorter disclosure is enough
- Whether the disclosure is complete and accurate, including deal-specific risks (Sections 2, 7)
- Legends for each state and country where offers are made
- Manager status, legal history, Rule 506(d) and (e) disclosure, and paid finders or broker registration (4)
- Conflicts and expense allocation, including fees from the Target (6)
- Use of performance or example figures under the Marketing Rule, if it applies (5)
- What may be said about the Target, and whether it consents (2)
- Tax and ERISA sections, by specialist counsel (8, 9)
- How to update and redeliver the PPM after a material change

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `capital_commitment.ppm_number` | PPM copy number |
| `investor_kyc.full_name` | Investor's legal name |
| `fund.spv_setting.exemption_label` | 506(b) or 506(c) |
| `fund.spv_setting.ic_exemption_label` | 3(c)(1) or 3(c)(7) |
| `fund.spv_setting.formation_state` | State of formation, two letters |
| `fund.spv_setting.structure_label` | LLC or Series LLC |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `fund.spv_setting.target_company` | Target company |
| `fund.money_target_committed_amount` | SPV target raise |
| `fund.date_as_us_first_close_date` | First close date |
| `fund.date_as_us_last_close_date` | Last close date |
| `fund.spv_setting.cap_label` | Investor cap, or "No cap" |
| `unit.name` | Class name |
| `unit.management_fee` | Class management fee, percent |
| `unit.setup_fee` | Class setup fee, percent |
| `unit.carry` | Class carry, percent |
| `entity.primary_email` | Your firm's primary email |
| `capital_commitment` (condition only) | Present when made for one investor |
| `fund.target_committed_amount` (condition only) | SPV target raise |
| `fund.first_close_date` (condition only) | First close date |
| `fund.last_close_date` (condition only) | Last close date |
| `fund.fund_unit_settings` (list only) | List of the SPV's classes |

**Blanks with no CapHive field:** `[PPM DATE]`; `[PPM VERSION]`; `[STATE AND NON-U.S. LEGENDS, IF ANY]`; `[MINIMUM SUBSCRIPTION]`; `[PREFERRED RETURN AND CATCH-UP, OR "NO PREFERRED RETURN"]`; `[DESCRIPTION OF TARGET: BUSINESS, STAGE, MANAGEMENT, COMPETITION]`; `[SECURITY TYPE AND CLASS]`; `[PRICE PER SHARE AND PRE-MONEY OR POST-MONEY VALUATION]`; `[TARGET (PRIMARY) OR EXISTING HOLDER (SECONDARY)]`; `[LIQUIDATION PREFERENCE, CONVERSION, INFORMATION AND VOTING RIGHTS]`; `[TARGET TRANSFER RESTRICTIONS, RIGHTS OF FIRST REFUSAL]`; `[DIRECT HOLDING, OR INTERMEDIATE VEHICLES AND THEIR FEES]`; `[TARGET FINANCIAL INFORMATION PROVIDED, DATE AND SOURCE]`; `[TARGET APPROVAL STATEMENT]`; `[AMOUNT TO TARGET]`; `[AMOUNT TO MANAGER]`; `[AMOUNT FOR EXPENSES]`; `[RESERVE AMOUNT]`; `[TOTAL USES]`; `[MANAGER BACKGROUND, KEY PEOPLE AND EXPERIENCE]`; `[REGISTERED ADVISER, EXEMPT REPORTING ADVISER OR OTHER BASIS]`; `[DISCLOSURE, OR "NONE"]`; `[PLACEMENT AGENTS AND COMPENSATION, OR "NONE"]`; `[FEE BASIS]`; `[FEE TIMING AND DURATION]`; `[EXPENSE CAP]`; `[EXISTING INTERESTS IN TARGET]`; `[SIDE LETTER DISCLOSURE]`; `[DEAL-SPECIFIC RISK FACTORS: TARGET, INDUSTRY, SECURITY AND SELLER]`; `[TAX COUNSEL TO REVIEW AND COMPLETE]`; `[ERISA APPROACH: KEEP BENEFIT PLAN INVESTORS UNDER 25% OF EACH CLASS, OR RELY ON AN EXCEPTION]`; `[PRIVACY NOTICE REFERENCE]`

**Blanks that appear only if the CapHive record is empty:** `[PPM COPY NUMBER]`; `[506(b) OR 506(c)]`; `[3(c)(1) OR 3(c)(7)]`; `[STATE OF FORMATION]`; `[LLC OR SERIES LLC]`; `[TARGET COMPANY]`; `[OFFERING AMOUNT]`; `[FIRST CLOSING DATE]`; `[FINAL CLOSING DATE]`; `[INVESTOR LIMIT]`; `[MANAGER NOTICE EMAIL]`

### 05. Side Letter

**File:** [05_side_letter.docx](05_side_letter.docx)

**Counsel must decide**

- Which of the nine terms to offer; delete unused paragraphs before signing
- Whether preferential terms must be disclosed to other investors
- MFN scope, size tiers and exclusions (3)
- Whether a fee cut needs a separate class so the ledger charges the agreed rate (1)
- ERISA and tax covenants the Manager can really keep (6, 7)
- Public records and policy excuse wording (8, 9)

**Merge fields**

| Field | Prints |
|---|---|
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `fund.name` | SPV name |
| `capital_commitment.folio_id` | Account number |
| `capital_commitment.money_committed_amount` | Commitment |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `fund_unit_setting.management_fee` | Management fee of this investor's class, percent |
| `fund_unit_setting.setup_fee` | Setup fee of this investor's class, percent |
| `fund_unit_setting.carry` | Carry of this investor's class, percent |
| `fund.fund_signatory.full_name` | Fund signatory's name |
| `fund.fund_signatory` (condition only) | Fund signatory (user) |
| `investor_kyc` (condition only) | Investor record; the form shows the individual or the entity version |

**Blanks with no CapHive field:** `[SIDE LETTER DATE]`; `[AGREED MANAGEMENT FEE]`; `[AGREED SETUP FEE]`; `[AGREED CARRY]`; `[CO-INVESTMENT SHARE]`; `[CO-INVESTMENT RESPONSE PERIOD]`; `[MFN DISCLOSURE PERIOD]`; `[MFN ELECTION PERIOD]`; `[MFN EXCLUSIONS]`; `[ADDITIONAL REPORTS AND TIMING]`; `[PERMITTED AFFILIATES]`; `[TAX COVENANT: LIMIT UBTI OR ECI, OR PROVIDE FILING INFORMATION]`; `[ERISA COVENANT: KEEP BELOW 25% OR OPERATE UNDER AN EXCEPTION]`; `[FUND-LEVEL INFORMATION THAT MAY BE DISCLOSED]`; `[POLICY REFERENCE]`; `[SIGNATORY TITLE]`; `[INVESTOR SIGNATORY NAME]`; `[INVESTOR SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[MANAGEMENT FEE RATE]`; `[SETUP FEE RATE]`; `[CARRY RATE]`; `[AUTHORIZED SIGNATORY]`

### 06. Capital Call Notice

**File:** [06_capital_call_notice.docx](06_capital_call_notice.docx)

**Counsel must decide**

- Notice period, and that it matches the LLC Agreement
- Default wording
- Wire fraud wording and who confirms bank details
- Whether outside-commitment fees are allowed by the LLC Agreement

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `date` | Today, printed US style on the US site |
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `capital_call.name` | Call name |
| `capital_commitment.fund.spv_setting.target_company` | Target company (this longer path is needed on notices) |
| `capital_remittance.folio_id` | Account number |
| `capital_remittance.money_due_amount` | Call plus outside fees, less received |
| `capital_call.date_as_us_due_date` | Due date |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `capital_commitment.money_committed_amount` | Commitment |
| `capital_remittance.money_call_amount` | Amount called |
| `capital_remittance.money_capital_fee` | Fees inside the commitment |
| `capital_remittance.money_other_fee` | Fees outside the commitment |
| `capital_remittance.money_collected_amount` | Received for this call |
| `fund.money_drawdown_cash_investor` | Total called from this investor to the notice date |
| `fund.money_undrawn_comm_investor` | Commitment less total called |
| `entity.primary_email` | Your firm's primary email |
| `capital_call.due_date` (condition only) | Due date |

**Blanks with no CapHive field:** `[PURPOSE OF CALL, FOR EXAMPLE INVESTMENT IN THE TARGET AND EXPENSES]`; `[COMPANY BANK NAME AND ADDRESS]`; `[COMPANY ABA ROUTING NUMBER]`; `[COMPANY BANK ACCOUNT NUMBER]`; `[COMPANY SWIFT CODE]`; `[MANAGER TELEPHONE]`; `[AUTHORIZED SIGNATORY]`; `[SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[TARGET COMPANY]`; `[DUE DATE]`; `[MANAGER NOTICE EMAIL]`

### 07. Distribution Notice

**File:** [07_distribution_notice.docx](07_distribution_notice.docx)

**Counsel must decide**

- Whether the split shown matches the LLC Agreement
- Recallable distribution and return-of-distribution wording
- Withholding wording, by tax counsel
- Whether Carried Interest must be shown per investor

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `date` | Today, printed US style on the US site |
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `capital_distribution.title` | Distribution name |
| `capital_commitment.fund.spv_setting.target_company` | Target company (this longer path is needed on notices) |
| `capital_distribution_payment.folio_id` | Account number |
| `capital_distribution_payment.date_as_us_payment_date` | Payment date |
| `capital_distribution_payment.money_net_payable` | Net amount |
| `capital_distribution_payment.money_gross_payable` | Gross amount |
| `capital_distribution_payment.money_expense_with_fees` | Expenses |
| `capital_distribution_payment.money_tax_with_fees` | Tax withheld |
| `capital_distribution_payment.money_reinvestment_with_fees` | Reinvested |
| `capital_distribution.money_gross_amount` | Whole distribution |
| `capital_commitment.money_committed_amount` | Commitment |
| `fund.money_drawdown_cash_investor` | Total called from this investor to the notice date |
| `fund.money_dist_cash_investor` | Cash distributed to this investor to date, before tax withheld |
| `entity.primary_email` | Your firm's primary email |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `capital_distribution_payment.payment_date` (condition only) | Payment date |

**Blanks with no CapHive field:** `[SOURCE OF PROCEEDS, FOR EXAMPLE SALE OF TARGET SHARES]`; `[INVESTOR SHARE BEFORE CARRY]`; `[RETURN OF CAPITAL]`; `[PREFERRED RETURN AMOUNT, OR ZERO]`; `[INVESTOR PROFIT SHARE]`; `[CARRIED INTEREST AMOUNT]`; `[RECALLABLE AMOUNT, OR ZERO]`; `[MANAGER TELEPHONE]`; `[AUTHORIZED SIGNATORY]`; `[SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[TARGET COMPANY]`; `[PAYMENT DATE]`; `[MANAGER NOTICE EMAIL]`

### 08. Closing and Welcome Letter

**File:** [08_closing_welcome_letter.docx](08_closing_welcome_letter.docx)

**Counsel must decide**

- Whether the letter should state the admission date
- Whether it creates any promise about K-1 dates or reports
- Correction period

**Merge fields**

| Field | Prints |
|---|---|
| `date` | Today, printed US style on the US site |
| `investor_kyc.full_name` | Investor's legal name |
| `investor_kyc.address` | Investor's address |
| `fund.name` | SPV name |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `capital_commitment.folio_id` | Account number |
| `capital_commitment.unit_type` | Class |
| `capital_commitment.money_committed_amount` | Commitment |
| `capital_commitment.date_as_us_commitment_date` | Commitment date |
| `capital_commitment.fund_close` | Closing name |
| `capital_commitment.money_collected_amount` | Verified money received |
| `capital_commitment.format_2_percentage` | Share of total commitments, percent |
| `fund.spv_setting.target_company` | Target company |
| `payment.date_as_us_remittance_date` | Call date |
| `payment.money_call_amount` | Amount called |
| `payment.money_collected_amount` | Amount received |
| `entity.primary_email` | Your firm's primary email |
| `fund.fund_signatory.full_name` | Fund signatory's name |
| `capital_commitment.commitment_date` (condition only) | Commitment date |
| `capital_remittances` (condition only) | This investor's verified call payments |
| `capital_remittances` (list only) | This investor's verified call payments |
| `fund.fund_signatory` (condition only) | Fund signatory (user) |

**Blanks with no CapHive field:** `[CORRECTION PERIOD]`; `[ACCEPTANCE DATE]`; `[INVESTMENT STATUS AND DATE COMPLETED OR EXPECTED]`; `[K-1 TARGET DATE]`; `[MANAGER TELEPHONE]`; `[SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[INVESTOR ADDRESS]`; `[CLASS]`; `[COMMITMENT DATE]`; `[TARGET COMPANY]`; `[MANAGER NOTICE EMAIL]`; `[AUTHORIZED SIGNATORY]`

### 09. Management Agreement

**File:** [09_management_agreement.docx](09_management_agreement.docx)

**Counsel must decide**

- Whether a separate agreement is needed, or the LLC Agreement is enough
- Adviser status, custody rule and assignment consent (5, 6, 9)
- Who signs or consents for the Company, as the Manager is on both sides
- Fee refund on early termination (10)

**Merge fields**

| Field | Prints |
|---|---|
| `fund.name` | SPV name |
| `fund.spv_setting.formation_state` | State of formation, two letters |
| `entity.name` | Your firm's account name in CapHive, used as the Manager |
| `unit.name` | Class name |
| `unit.management_fee` | Class management fee, percent |
| `unit.setup_fee` | Class setup fee, percent |
| `fund.fund_signatory.full_name` | Fund signatory's name |
| `fund.fund_unit_settings` (list only) | List of the SPV's classes |
| `fund.fund_signatory` (condition only) | Fund signatory (user) |

**Blanks with no CapHive field:** `[AGREEMENT DATE]`; `[FEE BASIS]`; `[FEE TIMING AND DURATION]`; `[CUSTODY ARRANGEMENT]`; `[REGISTERED ADVISER, EXEMPT REPORTING ADVISER OR OTHER BASIS]`; `[WHO CONSENTS FOR THE COMPANY]`; `[REFUND OF PREPAID FEES]`; `[SIGNATORY TITLE]`

**Blanks that appear only if the CapHive record is empty:** `[STATE OF FORMATION]`; `[AUTHORIZED SIGNATORY]`

## What was checked

| Check | Result |
|---|---|
| CapHive Template Check | No problems in any of the nine files |
| Sablon merge with full in-memory data and CapHive's own decorators | All render; no merge field left unfilled |
| Same with sparse data | All render; every missing value with a fallback shows its yellow blank |
| Individual and entity investor versions | Both render |
| DRAFT line | On every page of every rendered PDF |

Not checked: a run through the screens, e-signature placement, and any legal point.

## Not included

- Capital account statement: use the fund's own Investor Statement Template.
- IRS Forms W-9 and W-8: use the official forms.
- Form D, state notices, and the certificate of formation: filed outside these templates.
