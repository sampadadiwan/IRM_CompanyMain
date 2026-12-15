# Document not generated — agreement, call or distribution notice, statement, KYC document

Use this guide for "the agreement / notice / statement was not generated", "Generate did nothing", "some investors
have no document", "I generated it again but it did not change".

A document is made from one Word template and one record. A run goes investor by investor: it skips the ones it
cannot make and makes the rest. At the end it says how many had problems and emails the list to whoever started it.

## Step 1 — find the record

| Document | Filed on | Find it with |
|---|---|---|
| Agreement (Commitment Template) | the commitment | `list_capital_commitments` |
| Call notice (Call Template) | the investor's remittance in that call | `list_capital_calls`, then `list_capital_remittances` |
| Distribution notice | the investor's payment in that distribution | `list_capital_distributions`, then `list_capital_distribution_payments` |
| KYC document | the KYC | `list_investor_kycs` |

## Step 2 — ask what is there, and what stops it

Call `list_record_documents` with the record.

- The document is in the list → it was generated. Say when, and link it. "Waiting for approval" means investors
  cannot see it yet, which is often the real question.
- For a commitment, **generation_blockers** lists each Commitment Template and the reasons it cannot be made now.
  Give those reasons. If a template can be generated, nobody has generated it since the last change.
- For a remittance, distribution payment or KYC there is no such list: check the causes below.
- A template or document that prints wrong text or shows «fields»: use the guide document_templates.

## Step 3 — the causes

| Cause | Applies to | What to do |
|---|---|---|
| There is no template with the right tag | all | Upload the Word template on the fund's documents, marked as a template, with the tag the document needs |
| No KYC is linked | all | Link a KYC to the commitment |
| The KYC is not verified | all | Verify it (guide kyc_not_verified). Or, for a document investors get before KYC, edit the template and untick "Generate only when KYC is verified" |
| An approved document already exists | all | Expected: an approved document is never replaced. Open it, choose UnApprove, then generate again |
| A signed document already exists | all | Expected: a signed document is never replaced |
| A document is out for e-signature | all | It is not replaced while signing is open (guide esign_stuck) |
| The template has a problem that stops it | all | Open the template and read its Template check card; fix the Word file (guide document_templates) |
| Skip Doc Gen is Yes on the commitment | call and distribution notices | Edit the commitment if this investor should get notices |
| The commitment was given its own template at onboarding | agreements | Expected: it gets only that template. The run warns which folios it left out |

To tell which applies: `list_investor_kycs` for verified; `explain_notice_status` names Skip Doc Gen for a notice;
`check_document_template` for the template.

## Step 4 — where to generate

| Document | Button |
|---|---|
| One commitment | the commitment › Actions › Generate All Documents, or Generate with the template's name |
| Investor statement | the commitment › Actions › Generate Investor Statement |
| Every call notice | the capital call › Actions › Generate Documents. Shown only while the call is not approved |
| One call notice | the remittance › Generate Documents |
| Every distribution notice | the distribution › Generate Documents |
| One distribution notice | the distribution payment › Generate Documents |

Generating again replaces the earlier document of the same name, unless it was approved or signed.
The commitment's generate buttons are not shown once the commitment's e-signing is complete.

## How to answer

- Lead with the one reason that applies, naming the investor and the document.
- Then the one thing to do, with the record as a link.
- If the document exists and waits for approval, say that first.
- Never list causes you did not check.
