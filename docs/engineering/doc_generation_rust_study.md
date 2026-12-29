# Document generation: should it move to Rust?

**Answer: no, not now.** Keep it in Ruby, time each step, then fix the slowest one.

| | |
|---|---|
| **Status** | Study only. Nothing has been built or changed |
| **Date** | 25 December 2026 |
| **Pick this up when** | Large runs feel slow, the Sidekiq memory alert returns, or the Rust project grows past lists and dashboards |
| **First step** | [Step 1](#6-what-to-do-in-order): add timers. Every later decision depends on them |

How far to trust the numbers:

- **Measured** = counted in the development copy of the production database, or timed in a test.
- **Estimate** = judged from reading the code.
- **Checked** = the code reference was looked at a second time while writing this document.

---

## 1. Key concepts

| Term | Meaning |
|---|---|
| **Template** | A Word file a client wrote, with fields such as an investor's name or a call amount |
| **Merge** | Filling those fields with one record's data. Done by **Sablon**, a Ruby library |
| **Context** | The data handed to the merge: records, sums and tables |
| **TemplateDecorator** | Our wrapper around each record. It lets a field ask for things like a sum, a formatted amount or an amount in words |
| **LibreOffice** | A separate program (not Ruby) that turns the Word file into a PDF |
| **Capsule** | A group of Sidekiq queues with its own number of threads |

---

## 2. How a document is made today

```mermaid
flowchart LR
  A[Job loops over<br/>records and templates] --> B[Download<br/>template]
  B --> C[Build the data<br/>MySQL + Ruby]
  C --> D[Merge<br/>Sablon]
  D --> E[Fix fonts<br/>and indents]
  E --> F[Make the PDF<br/>LibreOffice]
  F --> G[Headers, footers,<br/>stamp papers]
  G --> H[Upload and save<br/>the Document]
  H --> A
  style C fill:#dbeafe,stroke:#1d4ed8,color:#111
  style D fill:#dbeafe,stroke:#1d4ed8,color:#111
  style E fill:#dbeafe,stroke:#1d4ed8,color:#111
  style F fill:#fee2e2,stroke:#b91c1c,color:#111
```

- **Blue** steps are Ruby work, the only part Rust could speed up. In "Build the data", the time spent in MySQL would stay.
- **Red** is LibreOffice. Rust would call the same program and wait just as long.

| Step | Code (under `app/packs/`) |
|---|---|
| The loop, one document after another | `core/documents/jobs/doc_gen_job.rb` (`generate`) |
| Merge, fonts, PDF, headers, upload | `core/documents/helpers/document_generator_base.rb` |
| Font and indent fixes | `core/documents/services/docx_formatting_preserver.rb` (747 lines) |
| Field helpers | `core/base/decorators/template_decorator.rb` |

---

## 3. What we know

### Volume and speed (measured, to 15 December 2026)

About **21,400 documents** in runs of three or more since December 2025, about **33 hours** in total. The largest run was 290 documents. Seconds are the gap between two saved documents, so they include every step.

| Job | Typical seconds per document | Where the time probably goes (estimate) |
|---|---|---|
| Investor statements (`CapitalCommitmentSoaJob`) | 3.9 | Many queries and sums, then PDF |
| KYC statements and documents (`KycDocGenJob`, `KycLevelSoaGenJob`) | 2.8 | The same |
| Call notices (`CapitalRemittanceDocJob`) | 2.0 | PDF, and the call's fees rebuilt for every notice |
| Distribution notices (`CapitalDistributionPaymentDocJob`) | 6.1 | Building the data |
| Commitment agreements (`CapitalCommitmentDocJob`) | 46, not reliable | PDF and attached KYC files. Small runs, and the gap may include people waiting |
| Portfolio reports | 1.4, few runs | Data, charts, AI text |
| Offer, interest and allocation agreements; expressions of interest | Too few to say | The same steps |
| Evergreen notes (`EvergreenDocumentsJob`) | Not measured | The same steps |

`FundDocGenJob` exists, but nothing in the app starts it.

### Memory (measured)

- About **325 MB** extra for one 7.2 MB template, mostly given back afterwards. We decided on 14 December 2026 to leave this as it is.
- Only **16 of 590** Word templates are over 1 MB.

### Merge on a very large template (measured)

On a 4.8 MB document, reading the XML took 0.26 s and finding its 28 fields took 1.73 s, because Sablon visits every node in Ruby.

### One thread does all of this (checked)

`config/initializers/sidekiq.rb` puts three queues in one capsule with **one thread per Sidekiq process**:

| Queue | Examples |
|---|---|
| `serial` | Imports, capital calls, distributions, remittance counters, Excel reports |
| `doc_gen` | The document jobs above |
| `ai_checks` | AI checks |

So a long import holds up documents, and a long document run holds up imports.

### Not measured

**How the time splits between data, merge, fonts, PDF and upload.** There are no timers. A code comment says a normal LibreOffice conversion takes 3–45 s, yet whole call notices finish in about 2 s, so that comment can't be right for small documents.

---

## 4. Why a Rust port is hard

| Part | Difficulty | What would have to match exactly |
|---|---|---|
| Fields can call almost any Ruby method | **Very high** | Every name on every model, plus custom fields and account entry names only known while running. `FundTemplateDecorator` alone has about 586 methods |
| Clients' own templates | **High** | 590 Word templates across 44 firms. A wrong figure would land in a legal document |
| Saving the document | High | Audit trail, folders, search index, follow-up jobs, e-signatures, file storage. Our Rust project only reads the database today |
| Merge engine | Medium to high | About 2,950 lines of Sablon plus our patches, including its oddities. We found no Rust library that reads these Word fields |
| Field helpers | Medium | About 23 prefixes that can be combined: rounding, brackets for negatives, amounts in Indian and Western words, dates |
| PDF | Leave as is | The Rust converters we found are not ready for production |

The merge itself is the smaller problem. **The fields are the large one**: templates ask Ruby objects for answers, so a port has to copy the objects too. In 31 sample templates we counted 298 different expressions using 131 method names. Clients' stored templates were not read, and will use more.

---

## 5. Options

| Option | Gain (estimate) | Risk | What it takes |
|---|---|---|---|
| **A. Move everything to Rust** | 1–3 s per document where building the data dominates; less memory | High | Merge engine, fund calculations, saving, a Rust job worker |
| **B. Ruby builds the data, Rust does the merge** | Under 1 s on normal templates, a few seconds on very large ones. Most of the 325 MB leaves Sidekiq | Medium | Merge engine and font fixes. Ruby still has to work out every field first |
| **C. Keep Ruby, fix the slowest step** ✅ | Large runs up to about half the time with two workers, plus smaller savings | Low | The steps below |
| **D. Leave it** | None | None | A fair choice at 33 hours a year |

**Decision to make later:** choose B over C only if the timers show the merge and font fixes together take more than about 40% of the time. That threshold is a judgement, not a measurement.

---

## 6. What to do, in order

| # | Step | Why | Check first |
|---|---|---|---|
| 1 | **Log the time of each step**: data, merge, fonts, PDF, upload | Tells us which of the steps below is worth doing | Log lines only: no names or amounts in them |
| 2 | **Give `doc_gen` its own thread** | Imports and documents stop holding each other up | ⚠️ See the warning below |
| 3 | **Split large runs between two workers** | The largest gain for users | Server load: LibreOffice is heavy, and the same servers serve web pages. The end-of-run message and error email need rework |
| 4 | **Download each template once per run** | Avoids repeating the same download | – |
| 5 | **Work out a call's fees once per run** | `call_notice_folio_level_fees_context` in `capital_remittance_doc_generator.rb` rebuilds them from every remittance, for every notice | Figures must stay identical |
| 6 | **Find fields with one search** instead of visiting every node | Saves up to about 2 s, on very large templates only | Merged Word file must stay identical |
| 7 | **Run the merge in a separate process** | Memory goes back to the server after each document | Only if the memory alert returns |

> ⚠️ **Before step 2.** The shared thread also runs capital call, distribution and remittance jobs. Today a document can't be generated in the same process while one of those is changing the figures. With separate threads it could. Before splitting them, find out which documents rely on that order and make them wait for it.

```mermaid
flowchart TD
  T[Step 1: add timers] --> Q{Which step<br/>takes the most time?}
  Q -->|PDF| P[Two workers<br/>step 3]
  Q -->|Building the data| D[Compute shared figures once<br/>step 5]
  Q -->|Merge and fonts<br/>over about 40%| R[Look at option B:<br/>Rust merge]
  Q -->|Waiting behind imports| W[Own thread<br/>step 2]
  style T fill:#dcfce7,stroke:#15803d,color:#111
```

Waiting time happens before a job starts, so step 1 should log it as well as the steps themselves.

---

## 7. How to prove nothing changed

For any option, before it reaches a client:

1. Generate the same documents with the old and new code, on the same records, for **every template in use**.
2. Compare the merged Word files. The XML must be identical.
3. Compare the PDFs by text, page count and page images. PDFs carry timestamps, so they never match byte for byte.
4. Any difference stops the change until it is explained.

---

## 8. Still open

| Question | How to answer it |
|---|---|
| How does the time split between steps? | Step 1 |
| Which fields do clients' stored templates use? | Read the templates in storage and list their fields, names only |
| Is there room on the production servers for a second worker? | CPU and memory graphs during a large run |
| Which documents rely on running after a call or distribution job? | Trace what starts each document job |

---

## 9. Questions

**Would Rust make the PDFs faster?** No. LibreOffice makes nearly all of them, whichever language calls it.

**The Rust lists are much faster than Rails. Why not documents?** A list is mostly our own code reading rows and drawing HTML. A document is mostly outside programs, plus fields that depend on Ruby objects.

**Does this rule out Rust for good?** No. The timers could show that the merge is the slow part, and then option B is worth a proper design.

**Related:** the Rust project's own notes reached the same view on PDFs: write our own merge if we port, and keep LibreOffice (`docs/DECISIONS.md`, D19, in the irm-rs repository).
