# File Upload UX Improvements — Design

<!-- STYLE: bullets and diagrams, not prose. One idea per bullet; a diagram per concept (model, lifecycle, flow); table cells a phrase each — longer reasoning goes in bullets under the table. -->

> **Audience:** Engineering team.
> **Companion documents:** [Proposal](proposal.md) · [Spec](specs/)

> **Planning phase — no code changes.** This document explains HOW the proposal will be built.
> Do not edit application code while writing it; implementation happens later, in the tasks phase.

> **Design, not code.** Explain the design with mermaid diagrams and tables. Do NOT paste Ruby/JS
> class bodies, migrations, route blocks or policy code. Put real class, method, table and path
> names inside the diagrams and tables instead.

---

## Contents

- [1. The idea](#1-the-idea)
  - [What this adds](#what-this-adds)
  - [The idea in one picture](#the-idea-in-one-picture)
  - [Key concepts](#key-concepts)
  - [Walkthrough](#walkthrough-one-example-start-to-finish)
  - [Key ideas](#key-ideas)
- [2. The same picture with real names](#2-the-same-picture-with-real-names)
  - [Picture](#picture)
  - [What each box does](#what-each-box-does)
  - [One run, end to end](#one-run-end-to-end)
  - [What users see](#what-users-see)
  - [Design decisions](#design-decisions)
- [3. One card per box](#3-one-card-per-box)
  - [① ERB Partial](#①-erb-partial)
  - [② Stimulus Controller](#②-stimulus-controller)
  - [③ Uppy Instance](#③-uppy-instance)
  - [④ File Info Display](#④-file-info-display)
  - [⑤ Remove Action](#⑤-remove-action)
- [4. Reference](#4-reference)
  - [Class diagram](#class-diagram)
  - [Data model and schema changes](#data-model-and-schema-changes)
  - [Component contracts](#component-contracts)
  - [Notifications](#notifications)
  - [Cross-cutting concerns](#cross-cutting-concerns)
  - [Architecture and design patterns](#architecture-and-design-patterns)
  - [Security](#security)
  - [Worked examples](#worked-examples)
  - [Testing](#testing)
  - [Risks and open questions](#risks-and-open-questions)
  - [Post-deploy steps](#post-deploy-steps)

---

## 1. The idea

### What this adds

- Extends the existing shared file upload component (`_file.html.erb` partial + `single_upload_controller.js`) with upload feedback, file removal, and re-upload replacement
- Follows the existing Stimulus target/action pattern already used by the controller
- No new controllers, partials, routes, or models — purely extending two existing files

### The idea in one picture

```mermaid
flowchart LR
    A["① Partial<br/>renders the upload field<br/>with new targets"]
    B["② Controller<br/>manages Uppy lifecycle<br/>and new actions"]
    C["③ Uppy<br/>handles file selection<br/>and S3 upload"]
    D["④ Info Display<br/>shows filename, size,<br/>and Complete badge"]
    E["⑤ Remove<br/>clears file and resets<br/>field state"]
    A -- "targets" --> B
    B -- "creates" --> C
    C -- "upload-success" --> D
    D -- "Remove click" --> E
    E -- "resets" --> B
```

### Key concepts

**How the concepts fit together**

```mermaid
flowchart TB
    subgraph UI["The upload field"]
        P["ERB Partial<br/>renders HTML targets"]
        S["Stimulus Controller<br/>wires Uppy + actions"]
    end
    subgraph UPPY["Upload engine"]
        U["Uppy Instance<br/>manages file + upload"]
    end
    subgraph FEEDBACK["User feedback"]
        FI["File Info Bar<br/>filename + size + badge"]
        RB["Remove Button<br/>clears and resets"]
    end
    P --> S
    S --> U
    U -- "upload-success" --> FI
    FI --> RB
    RB -- "cancelAll" --> U
```

- The partial renders HTML elements with `data-single-upload-target` attributes for the controller to find
- The controller creates an Uppy instance and listens for its events to update the display
- The feedback layer (file info bar + remove button) is pure DOM manipulation — no server round-trips

**Glossary**

| Concept | What it is, in one line | Example | Stored in |
|---|---|---|---|
| File Info Bar | A div showing the uploaded filename, size, and status | "pan_card.pdf — 245.3 KB" | Not stored — DOM only |
| Complete Badge | A green checkmark confirming upload success | ✓ Complete | Not stored — DOM only |
| Remove Button | A button that clears the uploaded file from the field | Red "Remove" button | Not stored — DOM only |
| Destroy Flag | A hidden `_destroy` field marking a persisted document for deletion | `documents_attributes[N][_destroy]=1` | Submitted with form |
| Stimulus Target | A `data-single-upload-target` attribute linking a DOM element to the controller | `data-single-upload-target="fileInfo"` | HTML attribute |
| Uppy cancelAll | An Uppy API method that removes all files and resets state | Called on Remove click | In-memory Uppy state |

#### Destroy Flag — marking persisted documents for removal

- **What:** A hidden form field with `_destroy=1` that tells Rails' `accepts_nested_attributes_for` to delete the associated document on form submit
- **Why:** When a user removes a previously saved file on an edit form, the deletion must only happen when the form is submitted — not immediately

| Kind / trigger | What it does | Example |
|---|---|---|
| New upload removed | No destroy flag needed — cached file is simply unreferenced | User uploads then removes before saving |
| Persisted document removed | Destroy flag set to `1`, submitted with form | User opens edit form, removes existing file, saves |
| Re-upload over persisted doc | Destroy flag cleared (empty), new file data submitted | User replaces an existing file with a new one |

**What it does NOT cover:** Immediate deletion from S3 — Shrine handles orphaned cache files separately via a cleanup job.

```mermaid
sequenceDiagram
    actor U as User
    participant DOM as File Info Bar
    participant SF as Hidden _destroy Field
    participant Form as Form Submit
    U->>DOM: Clicks Remove on existing file
    DOM->>SF: Sets _destroy = 1
    DOM->>DOM: Hides file info bar
    U->>Form: Submits form
    Form->>Form: Rails processes<br/>_destroy = 1<br/>deletes Document record
```

**Rules**
- Destroy flag is only set when the removed document has a persisted `document_id`
- Re-uploading a new file clears the destroy flag (the old doc's nested attrs are overwritten by the new file data)
- Navigating away without submitting discards the destroy flag — no data loss

### Walkthrough: one example, start to finish

**Setup:** A fund manager opens a KYC form to upload a Tax ID document. The form has three file upload fields: Tax ID, Address Proof, and PAN of Nominee 1.

**Legend:** ● = current step (we are here), ✓ = done, ○ = not started

| # | When | What happens | Behind the scenes | Result |
|---|---|---|---|---|
| 1 | User opens form | File fields render in empty state | The partial (①) renders each field with Choose file button, hidden targets, and an invisible file info bar | Tax&nbsp;ID:&nbsp;○<br/>Address:&nbsp;○<br/>Nominee&nbsp;PAN:&nbsp;○ |
| 2 | Clicks Choose file on Tax ID | File picker opens | Browser native dialog, triggered by Uppy FileInput plugin via the controller (②) | Same as row 1 |
| 3 | Selects "pan_card.pdf" | File uploads to S3 | Uppy (③) uploads via presigned URL; on success, the controller (②) populates the info display (④) | **Tax&nbsp;ID:&nbsp;✓**&nbsp;pan_card.pdf&nbsp;245.3&nbsp;KB<br/>Address:&nbsp;○<br/>Nominee&nbsp;PAN:&nbsp;○ |
| 4 | Realizes wrong file, clicks Remove | Tax ID field resets | The remove action (⑤) calls `uppy.cancelAll()`, clears the hidden result field, hides the info bar | Tax&nbsp;ID:&nbsp;○<br/>Address:&nbsp;○<br/>Nominee&nbsp;PAN:&nbsp;○ |
| 5 | Uploads correct "tax_id_scan.pdf" | New file shown | Same as row 3 but with the correct file | **Tax&nbsp;ID:&nbsp;✓**&nbsp;tax_id_scan.pdf&nbsp;180.1&nbsp;KB<br/>Address:&nbsp;○<br/>Nominee&nbsp;PAN:&nbsp;○ |
| 6 | Uploads address proof | Second field completed | Independent Uppy instance for this field | Tax&nbsp;ID:&nbsp;✓<br/>**Address:&nbsp;✓**&nbsp;utility_bill.jpg&nbsp;1.2&nbsp;MB<br/>Nominee&nbsp;PAN:&nbsp;○ |
| 7 | Submits form | Form saved with documents | Rails processes `documents_attributes` nested params; Shrine promotes cached files to permanent storage | All ✓ |

**ASCII snapshot after step 5:**

```
Upload Tax ID :
┌──────────────┐
│  Choose file  │
└──────────────┘
┌──────────────────────────────────────────────────────┐
│  📄 tax_id_scan.pdf    180.1 KB           [ Remove ] │
└──────────────────────────────────────────────────────┘
  ✓ Complete
  Upload a clear image or scan of your Tax ID
```

**What to notice:**
- Each file field is independent — uploading on one doesn't affect others
- The Remove → re-upload cycle is entirely client-side, no server requests
- The file info bar uses the same visual language across all file types (no special image treatment)
- The destroy flag mechanism only matters for edit forms with existing documents

### Key ideas

| # | Idea | In one line | Card |
|---|---|---|---|
| 1 | Extend, don't replace | Add targets and actions to the existing controller, not a new one | [②](#②-stimulus-controller) |
| 2 | File info bar | A simple div with filename + size replaces the broken image preview | [④](#④-file-info-display) |
| 3 | Single-file enforcement | Uppy's `file-added` event removes the previous file, ensuring only one file per field | [③](#③-uppy-instance) |
| 4 | Destroy flag for edits | Rails `_destroy` nested attribute handles persisted document removal on form submit | [⑤](#⑤-remove-action) |
| 5 | No server round-trips | All feedback is client-side Stimulus — upload status comes from Uppy events | [②](#②-stimulus-controller) |

**FAQ**

| Question | Answer |
|---|---|
| Why not create a new Stimulus controller? | The existing `single_upload_controller` already manages the Uppy lifecycle; adding targets and actions is simpler and avoids duplicating wiring |
| Why suppress the image thumbnail? | Document upload forms are not photo galleries; consistent filename display for all file types is cleaner and avoids the "nothing shown for PDFs" problem |
| Does this need a Turbo Frame? | No — all updates are DOM manipulation within the Stimulus controller scope; no server rendering needed |

---

## 2. The same picture with real names

### Picture

```mermaid
flowchart LR
    classDef new fill:#d4edda,stroke:#2e7d32,color:#000
    classDef mod fill:#fff3cd,stroke:#b8860b,color:#000
    classDef reuse fill:#eceff1,stroke:#90a4ae,color:#000
    A["① _file.html.erb<br/><i>renders targets +<br/>file info bar HTML</i>"]:::mod
    B["② single_upload_controller.js<br/><i>new targets, actions,<br/>display logic</i>"]:::mod
    C["③ uppyInstance (custom/uppy.js)<br/><i>file selection + upload</i>"]:::reuse
    D["④ fileInfo / fileName / fileSize<br/><i>DOM elements showing<br/>upload result</i>"]:::new
    E["⑤ removeFile action<br/><i>clears file + resets<br/>field state</i>"]:::new
    A -- "data-controller +<br/>data-targets" --> B
    B -- "createUppy()" --> C
    C -- "upload-success<br/>event" --> B
    B -- "populates" --> D
    D -- "data-action<br/>click" --> E
    E -- "cancelAll() +<br/>clear result" --> B
```

Colour = footprint: **green** new, **amber** modified, **grey** reused unchanged.

### What each box does

| # | Box | Real parts | What it does | When it runs | What it decides | Details |
|---|---|---|---|---|---|---|
| ① | ERB Partial | `form_custom_fields/_file.html.erb` | Renders file input, hidden fields, file info bar, remove button, destroy flag | On page load (server render) | Whether to show file info (existing doc) or empty state | [card ① →](#①-erb-partial) |
| ② | Stimulus Controller | `single_upload_controller.js` | Manages Uppy lifecycle, populates file info on success, handles remove | On Stimulus `connect` | How to display upload result, when to restore required | [card ② →](#②-stimulus-controller) |
| ③ | Uppy Instance | `custom/uppy.js` → `uppyInstance()` | Creates Uppy with autoProceed, handles S3/XHR upload | On controller connect | File validation (types), upload strategy (S3 vs XHR) | [card ③ →](#③-uppy-instance) |
| ④ | File Info Display | `fileInfo`, `fileName`, `fileSize` targets | Shows filename, file size, Complete badge | After `upload-success` event | Nothing — pure display | [card ④ →](#④-file-info-display) |
| ⑤ | Remove Action | `removeFile()` method on controller | Clears Uppy state, hidden fields, file info, sets destroy flag | On Remove button click | Whether to set `_destroy` (only for persisted docs) | [card ⑤ →](#⑤-remove-action) |

### One run, end to end

```mermaid
sequenceDiagram
    actor U as User
    participant P as _file.html.erb
    participant S as single_upload_controller
    participant Up as Uppy Instance
    participant S3 as S3 / Upload Server
    participant DOM as File Info Bar
    P->>S: connect() — targets wired
    S->>Up: createUppy()
    U->>Up: Clicks Choose file, selects pan_card.pdf
    Up->>Up: file-added: remove previous files
    Up->>S3: Upload via presigned URL
    S3-->>Up: upload-success response
    Up->>S: upload-success event
    S->>DOM: Show "pan_card.pdf — 245.3 KB"
    S->>DOM: Show ✓ Complete badge
    U->>S: Clicks Remove button
    S->>Up: cancelAll()
    S->>DOM: Hide file info bar
    S->>S: Clear hidden result field
```

### Lifecycles

N/A — no stored or derived status. The file info bar is purely transient DOM state managed by the Stimulus controller.

### What users see

**At a glance**

| Where in CapHive | Today | After this change | Who sees it |
|---|---|---|---|
| Any file upload field (KYC, secondaries, KPI, offers) | Choose file button; no feedback after upload; image preview for JPGs; no remove option | Choose file + file info bar (filename, size, badge, Remove button) for all file types | Every user who fills a form with file uploads |

**Main journey**

```
  Upload Tax ID :
  ┌──────────────┐
  │  Choose file  │  ← ① Uppy FileInput plugin replaces the native input
  └──────────────┘
  ┌──────────────────────────────────────────────────────┐
  │  📄 pan_card.pdf    245.3 KB           [ Remove ]   │  ← ④ File info bar (② populates on success)
  └──────────────────────────────────────────────────────┘
    ✓ Complete                                              ← ④ Complete badge
    Upload a clear image or scan of your Tax ID             ← ① Help text (unchanged)
```

| Step | The user… | They see |
|---|---|---|
| 1 | Opens a form | Choose file button for each file field; empty state |
| 2 | Clicks Choose file | Native file picker dialog |
| 3 | Selects a file | Brief progress bar, then filename + size + ✓ Complete + Remove button |
| 4 | (Optional) Clicks Remove | File info disappears; field returns to empty Choose file state |
| 5 | (Optional) Clicks Choose file again | New file replaces old; display updates |
| 6 | Opens edit form with existing file | Clickable filename link + size + Remove button already visible |

**Screen standards**

| Screen | Kind | Copies | Breadcrumbs | Tabs | Turbo | Stats cards | Filter + search | Actions | Help | Full width |
|---|---|---|---|---|---|---|---|---|---|---|
| File upload field component | Inline widget within form | Existing `_file.html.erb` (self — modified) | N/A (inline) | N/A | N/A (no server requests) | N/A | N/A | Remove button (new) | Field-level help text (unchanged) | N/A |

### Design decisions

**At a glance**

| # | Decision | Why, in one line |
|---|---|---|
| D1 | Suppress image thumbnail for all file types | Consistent filename display; document uploads are not photo galleries |
| D2 | Use `_destroy` nested attribute for persisted document removal | Rails-native pattern already supported by `WithFolder` concern |
| D3 | Keep Choose file button visible after upload | Allows re-upload without requiring Remove first |
| D4 | Store original required state in controller property | Needed to restore validation after Remove on required fields |
| D5 | Remove previous file on `file-added` event | Ensures single-file-per-field invariant without user action |

#### D1. Suppress image thumbnail

- **Problem:** JPG/PNG uploads show a 300px raw image; PDFs show nothing — inconsistent and confusing
- **Decision:** The `thumbnail:generated` event handler no longer makes the preview visible; all file types show filename + size
- **Why:**
  - Document upload forms are not image galleries
  - Consistent display for all file types eliminates confusion
  - The preview `<img>` target remains in the DOM (required by ThumbnailGenerator plugin) but stays hidden
- **Not chosen:** Optional thumbnail toggle — adds complexity for minimal benefit; can be added later if needed
- **Where:** `single_upload_controller.js` — `thumbnail:generated` handler

#### D2. Use `_destroy` nested attribute

- **Problem:** When a user removes a previously saved file on an edit form, the Document record must be deleted — but only on form submit, not immediately
- **Decision:** A hidden field `documents_attributes[N][_destroy]` is set to `1` on Remove, submitted with the form
- **Why:**
  - `WithFolder` concern already declares `accepts_nested_attributes_for :documents, allow_destroy: true`
  - No new backend code needed
  - Navigating away without saving discards the destruction — safe
- **Not chosen:** AJAX delete endpoint — would require a new route, controller action, and CSRF handling
- **Where:** `_file.html.erb` — hidden `_destroy` field; `single_upload_controller.js` — `destroyFlag` target

#### D3. Keep Choose file visible after upload

- **Problem:** Should the Choose file button be hidden once a file is uploaded?
- **Decision:** Keep it visible so users can re-upload directly
- **Why:**
  - Reduces clicks for the "wrong file, replace it" flow (1 click vs 2)
  - Uppy's FileInput plugin always renders the button — hiding it would fight the library
- **Not chosen:** Hide button, show only Remove + "Replace" link — more UI elements for the same result
- **Where:** `_file.html.erb` — Uppy FileInput rendering; `single_upload_controller.js` — no change to button visibility

#### D4. Store original required state

- **Problem:** Uppy removes the `required` attribute on `upload-success` (so the form can submit); on Remove, it must be restored — but only if the field was originally required
- **Decision:** Store `this.originalRequired = this.inputTarget.hasAttribute('required')` in `connect()`
- **Why:**
  - The existing `document_required` hidden field is unreliable (it stores the string "true"/"false" and is disabled)
  - A controller property is simpler and more reliable
- **Not chosen:** Read from the hidden `document_required` field — it has quirks (disabled, string value)
- **Where:** `single_upload_controller.js` — `connect()` method, `removeFile()` action

#### D5. Remove previous file on `file-added`

- **Problem:** Uppy defaults to accumulating files; a second upload adds a file instead of replacing
- **Decision:** In the `file-added` event, remove any file whose ID differs from the newly added one
- **Why:**
  - Enforces single-file-per-field invariant
  - Prevents stale Uppy state from carrying duplicate files
- **Not chosen:** Set Uppy `maxNumberOfFiles: 1` — this causes Uppy to reject the second file with an error instead of replacing
- **Where:** `single_upload_controller.js` — `file-added` handler in `createUppy()`

**FAQ**

| Question | Answer |
|---|---|
| Why not use `maxNumberOfFiles: 1` on Uppy? | It rejects the second file with an error message instead of replacing — worse UX than silently swapping |
| What happens to orphaned S3 cache files? | Shrine's existing cache cleanup job handles them — no change needed |
| Does the `_destroy` field affect new record forms? | No — the `destroyFlag` target only sets `_destroy` when it has a `data-document-id` attribute (only present for persisted documents) |

---

## 3. One card per box

> Same order and numbers as the picture.

### ① ERB Partial

The shared file upload partial that every form renders via the `file_fields` helper method.

| Owns | Reads / receives | Produces |
|---|---|---|
| HTML structure: input, hidden fields, file info bar, remove button, destroy flag | `document` (existing persisted Document, if any), `field` (FormCustomField config), `for_model` (model name) | DOM elements with `data-single-upload-target` attributes for the controller |

**Changes to the partial:**

| Element | Current state | New state |
|---|---|---|
| Inline filename on label (line 22) | Shows filename next to label when document exists | Removed — filename moves to file info bar |
| Image preview `<img>` | 300px thumbnail, visible for images | Zero-width, always hidden (`d-none`) — kept as a required target |
| File info bar | Does not exist | New div: file icon + filename (link if persisted) + file size + Remove button |
| Destroy flag | Does not exist | New hidden field: `documents_attributes[N][_destroy]` |
| Complete badge | Does not exist | Conditional: shown when document is persisted |

**Routes and build notes:**
- No routes — this is a partial rendered within existing forms
- The file info bar is conditionally visible: shown (`d-flex`) when a persisted document exists, hidden (`d-none`) otherwise
- The filename for persisted documents is a link (`<a>`) to `document.file.url` with `target="_blank"`
- Uses `number_to_human_size` Rails helper for existing document file size display

**Worked examples:** H1, H2, H3, E1, E2, E3, E4, X1

**FAQ**

| Question | Answer |
|---|---|
| Why keep the preview `<img>` in the DOM? | Uppy's ThumbnailGenerator plugin expects the target to exist; removing it would cause a JS error. It stays hidden with `d-none` and zero width. |
| Why use `number_to_human_size` for existing files but JS formatting for new uploads? | Existing file size comes from the Document model server-side; new upload size comes from the Uppy file object client-side. Each uses the tool available in its context. |

### ② Stimulus Controller

The existing `single_upload_controller` manages the Uppy lifecycle for each file field. Extended with new targets and actions.

| Owns | Reads / receives | Produces |
|---|---|---|
| Uppy instance creation, event handling, `removeFile()` action, `_formatSize()` helper | Uppy events (`upload-success`, `file-added`, `thumbnail:generated`), Remove button click | File info bar content (filename, size), hidden field values, `upload:complete` custom event |

**New targets:**

| Target | Element | Purpose |
|---|---|---|
| `fileInfo` | The file info bar div | Show/hide on upload/remove |
| `fileName` | Span or link inside file info bar | Display the filename text |
| `fileSize` | Span inside file info bar | Display the human-readable file size |
| `destroyFlag` | Hidden `_destroy` field | Set to `1` on remove of persisted doc, clear on re-upload |

**New action:** `removeFile` — wired via `data-action="single-upload#removeFile"` on the Remove button

**New property:** `originalRequired` — set in `connect()`, read in `removeFile()`

**Modified events:**

| Event | Current behavior | New behavior |
|---|---|---|
| `upload-success` | Sets hidden result field, dispatches custom event | Also: populates fileInfo bar, hides preview, clears destroy flag |
| `file-added` | Console log only | Removes any previously added file (single-file enforcement) |
| `thumbnail:generated` | Shows 300px preview image | No-op (intentionally suppressed) |

**Worked examples:** H1, H2, H3, H4, E1, E2, E5, X1

**FAQ**

| Question | Answer |
|---|---|
| Why store `originalRequired` instead of reading the DOM? | The `required` attribute is removed by Uppy on success; we need the original value to decide whether to restore it on Remove |
| Does `cancelAll()` trigger `upload-error`? | No — `cancelAll()` removes files and resets state without firing error events |

### ③ Uppy Instance

The existing `uppyInstance()` factory in `custom/uppy.js`. **Not modified** — reused as-is.

| Owns | Reads / receives | Produces |
|---|---|---|
| Uppy Core instance, upload plugins (S3/XHR), submit button disable/enable | File selection, upload config (types, server) | `upload-success`, `upload-error`, `file-added` events |

- The only change is in how the controller (②) responds to Uppy events — the Uppy instance itself is unchanged
- `autoProceed: true` remains — files upload immediately on selection

**Worked examples:** H1, E5

**FAQ**

| Question | Answer |
|---|---|
| Why not modify uppy.js? | The upload engine works correctly; only the display layer (the controller) needs changes |

### ④ File Info Display

The file info bar: a new set of DOM elements rendered by the partial (①) and populated by the controller (②).

| Owns | Reads / receives | Produces |
|---|---|---|
| Visual feedback: filename, size, Complete badge | From controller: file.name, file.size on `upload-success`; from server: document.uploaded_file_name, document.file.size on initial render | User confidence that the upload succeeded |

**Structure:**
- A flex container with: file icon (ti-file), filename text/link, file size text, Remove button
- For persisted documents: filename is a link; size uses `number_to_human_size`; Complete badge shown
- For new uploads: filename is plain text; size formatted by `_formatSize()` JS method; Complete badge shown after upload

**Worked examples:** H1, H2, H3, E1, E2, E3, E4

**FAQ**

| Question | Answer |
|---|---|
| Why not show a progress percentage during upload? | Uppy's StatusBar plugin already shows a progress bar — the file info bar only appears after completion |

### ⑤ Remove Action

The `removeFile()` method on the Stimulus controller, triggered by the Remove button.

| Owns | Reads / receives | Produces |
|---|---|---|
| File removal logic, state reset | Remove button click, `destroyFlag` target, `originalRequired` property | Cleared Uppy state, hidden file info, restored required validation, `_destroy=1` for persisted docs |

**Decision flowchart:**

```mermaid
flowchart TD
    A["Remove clicked"] --> B["uppy.cancelAll()"]
    B --> C["Clear hidden result field"]
    C --> D["Hide file info bar"]
    D --> E{"destroyFlag has<br/>document_id?"}
    E -- "yes" --> F["Set _destroy = 1"]
    E -- "no" --> G["Skip destroy flag"]
    F --> H{"originalRequired?"}
    G --> H
    H -- "yes" --> I["Restore required attribute"]
    H -- "no" --> J["Done"]
    I --> J
```

**Worked examples:** H4, E1, E2, E3, X1

**FAQ**

| Question | Answer |
|---|---|
| What if the user clicks Remove on a new form (no persisted doc)? | The destroy flag has no `data-document-id`, so `_destroy` is not set — the cached S3 file is simply unreferenced and cleaned up by Shrine's cache cleanup |
| Can the user undo a Remove? | They can re-upload a file. For persisted docs, re-uploading clears the `_destroy` flag. There is no "undo" button — the simplicity is intentional. |

---

## 4. Reference

> Whole-system material that spans several boxes.

### Class diagram

```mermaid
classDiagram
    namespace FormCustomFields {
        class FilePartial {
            <<ERB Partial>>
            +file_fields(name, model, form, ...)
            +renders fileInfo targets
            +renders destroyFlag hidden field
        }
    }
    namespace StimulusControllers {
        class SingleUploadController {
            <<Stimulus Controller>>
            +targets: input, result, preview, fileInfo, fileName, fileSize, destroyFlag
            +originalRequired: boolean
            +connect()
            +createUppy(): Uppy
            +removeFile()
            -_formatSize(bytes): string
        }
    }
    namespace UppyCustom {
        class UppyInstance {
            <<JS Module>>
            +uppyInstance(id, types, server): Uppy
            +uploadedFileData(file, response, server): string
        }
    }
    SingleUploadController --> UppyInstance : creates
    FilePartial --> SingleUploadController : wires via data attributes
```

### Data model and schema changes

N/A — no database schema changes. The `_destroy` nested attribute is already supported by the existing `WithFolder` concern's `accepts_nested_attributes_for :documents, allow_destroy: true`.

### Component contracts

| From → To | Contract | Direction rule |
|---|---|---|
| `_file.html.erb` → `single_upload_controller` | HTML elements with `data-single-upload-target` attributes | Partial renders; controller reads targets on connect |
| `single_upload_controller` → Uppy | `createUppy()` returns Uppy instance; controller listens for `upload-success`, `file-added`, `thumbnail:generated` | Controller creates; Uppy emits events |
| `single_upload_controller` → DOM | Populates `fileInfo`, `fileName`, `fileSize` targets; shows/hides with `d-none` class | Controller writes; DOM displays |
| Remove button → `single_upload_controller` | `data-action="single-upload#removeFile"` | Button triggers; controller handles |
| `_file.html.erb` → Rails form | Hidden fields for `documents_attributes` including `_destroy` | Partial renders; form submits |

### Notifications

None — this change is purely frontend display logic within forms. No emails, in-app alerts, or messages are sent, added, changed, or suppressed. The change affects how file uploads are displayed to the user filling the form; it does not trigger any notifications to other users.

### Cross-cutting concerns

#### Transactions and queries

N/A — no new server-side queries or transactions. The `_destroy` processing happens within the existing form submission transaction managed by Rails' nested attributes.

#### Exception handling and monitoring

N/A — no new error paths. Uppy's existing `upload-error` event and Informer plugin handle upload failures. The new `removeFile` action has no failure mode (it only manipulates DOM and Uppy state).

#### Performance

- **No new server requests** — all file info display and removal is client-side DOM manipulation
- **No new queries** — the existing `model.documents.where(name: document_name).first` query is unchanged
- **Minimal DOM cost** — adding 4-5 lightweight elements (a div, two spans, a button, a hidden field) per file upload field

**Query budget**

| Page / frame / job | Rows | Queries budget | Preloads / grouped queries | Per-row lookups avoided |
|---|---|---|---|---|
| Any form with file upload fields | N/A (unchanged) | 0 new queries (all display is client-side) | Existing `model.documents` association | None — no new queries |

#### Architecture and design patterns

| Pattern | How this design applies it | Existing example reused | Where |
|---|---|---|---|
| Pack boundaries (Packwerk) | Modified files are in `misc/form_custom_fields` (partial) and `app/javascript/controllers` (global Stimulus) — no cross-pack changes | Same pack as today | ①, ② |
| Thin controllers, skinny models | No backend changes — this is frontend only | N/A | — |
| Single responsibility, deep modules | The controller manages one concern (file upload lifecycle); the partial renders one concern (file field HTML) | Existing separation maintained | ①, ② |
| Reuse before you add | Extends existing partial and controller; uses existing `_destroy` mechanism from `WithFolder`; uses Uppy's existing event system | `WithFolder`, `single_upload_controller`, `custom/uppy.js` | All boxes |
| Configuration as data | Not needed — no configurable behavior | N/A | — |
| Explicit state machines | Not needed — no stored status | N/A | — |
| Append-only audit records | Not needed — file uploads already tracked through Document model | N/A | — |
| Background work | Not needed — all synchronous, client-side | N/A | — |
| Notifications | Not needed — no notifications | N/A | — |
| UI | Stimulus targets and actions (the core pattern); no new Turbo Frames or Streams | Existing `single_upload_controller` | ②, ④, ⑤ |
| Queries and data | No new queries | N/A | — |
| AI | Not needed | N/A | — |
| Rollout | No per-entity enablement needed — this is a universal UX fix | N/A | — |
| YAGNI / DRY | No new abstractions; extends two existing files | N/A | ①, ② |

### Security

| # | Item | How this design meets it | Where | Test |
|---|---|---|---|---|
| 1 | Authorization (Pundit) | No new actions or endpoints — file uploads go through existing authorized form submissions | Existing controllers | Existing tests |
| 2 | Tenant isolation | No change — file fields render within tenant-scoped forms | Existing scoping | Existing tests |
| 3 | Mass assignment | The `_destroy` field is submitted as part of `documents_attributes` which is already in strong params via `WithFolder` | `WithFolder` concern | H4, E3 |
| 4 | No code from data | No `eval`, `send`, or dynamic code execution. `_formatSize()` is pure arithmetic | ② controller | — |
| 5 | Injection | No user input is inserted as `innerHTML` — filename and size use `textContent` (safe from XSS). File URLs come from `document.file.url` (Shrine-generated, not user-controlled) | ②, ① | H1, H3 |
| 6 | Background jobs | N/A — no new jobs | — | — |
| 7 | Files and documents | N/A — no change to upload validation, storage, or serving. Existing Shrine type/size validation and authorized URLs unchanged | — | — |
| 8 | AI / LLM | N/A — no AI involvement | — | — |
| 9 | Webhooks, tokens, links | N/A — no new tokens or external links | — | — |
| 10 | Rate limiting and cost | N/A — no new endpoints | — | — |
| 11 | Audit and logging | N/A — no new sensitive changes; document creation/deletion already audited by existing model callbacks | — | — |
| 12 | Verification | No new controller actions; Brakeman/bundler-audit unaffected | — | CI check |
| 13 | Stored paths and merge fields | N/A — no stored paths | — | — |
| 14 | File names from data | Filename displayed via `textContent` (not `innerHTML`), so a malicious filename like `<script>alert(1)</script>.pdf` is safely escaped | ② controller | E4 |
| 15 | Hosts and URLs | File URLs generated by Shrine's `file.url` method (signed S3 URLs or authenticated app URLs) — not user-controlled | ① partial | — |
| 16 | Enforce at the endpoint | N/A — no new UI controls that need server enforcement | — | — |
| 17 | Impersonation | N/A — no credential or access changes | — | — |
| 18 | Second person on money | N/A — no money-related changes | — | — |
| 19 | Verification flags | N/A — no verified/approved fields | — | — |
| 20 | Security events | N/A — no role or credential changes | — | — |
| 21 | PII and secrets | N/A — no new PII columns | — | — |
| 22 | Emails that carry access | N/A — no emails | — | — |
| 23 | Front end | Filename displayed via `textContent`, not `innerHTML`; no CDN scripts added; no user-controlled HTML rendering | ② controller | E4 |
| 24 | Inbound and switch-on | N/A — no inbound processing or feature flags | — | — |

### Worked examples

**Shared setup:**

| Entity | User | Form | Existing document |
|---|---|---|---|
| Entity 892 | FM1 (fund manager) | Individual KYC form | Tax ID: "pan_card.pdf" (245 KB, persisted) |
| | | | Address Proof: none |
| | | | PAN of Nominee 1: none |

**Happy Path**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| H1 | Upload shows filename and size | Empty file field on new KYC form | User uploads "pan_card.pdf" (245 KB) | File info bar shows "pan_card.pdf — 245.0 KB", ✓ Complete badge, Remove button visible | Upload confirmation display / Filename and size shown after upload | `file_upload_feedback.feature` |
| H2 | Edit form shows existing file | KYC with persisted Tax ID document | User opens edit form | File info bar shows "pan_card.pdf" as clickable link, file size, Remove button | Existing file display / Edit form shows existing file with clickable link | `file_upload_feedback.feature` |
| H3 | Re-upload replaces file | File already uploaded (new or persisted) | User clicks Choose file, selects "tax_id_v2.pdf" (180 KB) | File info bar updates to "tax_id_v2.pdf — 180.0 KB"; only new file submitted | File replacement / Re-upload replaces the previous file | `file_upload_feedback.feature` |
| H4 | Remove on new upload | File just uploaded (not yet saved) | User clicks Remove | File info bar hidden; field returns to empty Choose file state; no file submitted | File removal / Remove a just-uploaded file | `file_upload_feedback.feature` |

**Edge Cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| E1 | Remove restores required | Required file field with uploaded file | User clicks Remove | Required validation restored; form cannot submit without a file | File removal / Remove restores required validation | `file_upload_feedback.feature` |
| E2 | Remove on optional field | Optional file field with uploaded file | User clicks Remove | Field clears; no required validation added; form can submit | File removal / Remove a just-uploaded file | `file_upload_feedback.feature` |
| E3 | Remove persisted document | Edit form with existing Tax ID | User clicks Remove, then submits form | `_destroy=1` sent; Document record deleted on save | File removal / Remove a previously saved file on edit form | `file_upload_feedback.feature` |
| E4 | Filename with special characters | Empty file field | User uploads "tax<id>&'proof.pdf" | Filename displayed safely (no XSS); `textContent` escapes HTML entities | Upload confirmation display / Filename and size shown after upload | `file_upload_feedback.feature` |
| E5 | Multiple fields independent | Form with 3 file fields | User uploads on field 1, removes on field 2 | Field 1 shows file info; field 2 is empty; field 3 unaffected | Independent field operation / Multiple file fields operate independently | `file_upload_feedback.feature` |

**Error Cases**

| # | Scenario | Given | When | Then | Spec scenario | Feature |
|---|---|---|---|---|---|---|
| X1 | Upload fails (network error) | Empty file field | User selects file; upload fails | Uppy shows error via Informer plugin; file info bar not shown; Remove not shown | (Uppy built-in error handling — not in spec) | `file_upload_feedback.feature` |

### Testing

- **Cucumber only** — all scenarios in a single feature file `features/misc/file_upload_feedback.feature`
- **Shared setup:** KYC form with file upload fields (new and edit), using existing step definitions for form filling and document attachment
- **New step definitions:** Verify file info bar content, verify Remove button presence/absence, verify filename link on edit
- **Traceability:** Every scenario carries a comment naming its H/E/X ID and path

### Risks and open questions

- **Risk:** Uppy version upgrade could change event names or ThumbnailGenerator behavior
  - **Mitigation:** The preview target remains in the DOM; if Uppy changes, only the controller's event handlers need updating
- **Risk:** `_destroy` not in permitted params for some models
  - **Mitigation:** `WithFolder` already permits `_destroy` through `accepts_nested_attributes_for allow_destroy: true` — verify all models using `file_fields` include `WithFolder`
- No open questions — all design decisions are resolved

### Post-deploy steps

None — this is a pure frontend change. No feature flags, rake tasks, environment variables, or manual actions needed. The change is immediately active for all users on all forms after deploy.

**FAQ**

| Question | Answer |
|---|---|
| Do we need to clear browser caches? | Asset fingerprinting handles this — the modified JS and ERB compile to new asset paths |
| Any data migration needed? | No — existing documents display correctly with the new partial; no stored data changes |
