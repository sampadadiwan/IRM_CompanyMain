# File Upload UX Improvements — Proposal

<!-- STYLE: bullets and diagrams, not prose. One idea per bullet; a diagram per concept (model, lifecycle, flow); table cells a phrase each — longer reasoning goes in bullets under the table. -->

> **Audience:** Business team, product, QA, support — non-technical.
> **Companion document:** [Design](design.md)
> **New to this? Start with the [Workflow Journey](#workflow-journey)** — every action, in order, from start to the outcome.

> **Planning phase — no code changes.** This document proposes and explains the change. Do not
> edit application code while writing it; implementation happens later, in the tasks phase.

---

## Why

- Every file upload field across CapHive (KYC forms, secondaries, KPI reports, offers) uses the same shared "Choose file" component
- After uploading a file, the user sees **no feedback** — no filename, no file size, no confirmation that the upload succeeded
- There is **no way to remove** an attached file once uploaded — the user is stuck with it
- When re-uploading a different file to replace the first one, the old file is **not visually cleared** — the display doesn't update
- For image files (JPG/PNG), a raw 300px image preview is shown inline instead of a clean filename — inconsistent with document-upload context

```mermaid
flowchart LR
    A["User clicks Choose file"] --> B["Selects a file"]
    B --> C["File uploads to server"]
    C --> D["No visible feedback"]
    D --> E["User unsure if it worked"]
    classDef problem fill:#fdecea,stroke:#c62828,color:#000
    class D,E problem
```

---

## What Changes

- After uploading a file, the user sees the **filename, file size**, and a green "Complete" badge
- A **Remove button** appears next to every uploaded file — clicking it clears the file and lets the user upload a new one
- Re-uploading a file **replaces** the previous one and updates the displayed filename immediately
- Image files (JPG/PNG) are shown as a **filename** like any other file — no raw image preview
- Already-attached files (on edit forms) show the filename as a clickable link to view/download the file
- These changes apply **globally** to every form that uses the file upload component

### Key concepts

```mermaid
flowchart TD
    FI["File Upload Field"] --> UI["Upload Indicator"]
    UI --> FN["Filename + Size"]
    UI --> CB["Complete Badge"]
    UI --> RB["Remove Button"]
    FI --> RE["Re-upload"]
    RE --> |replaces| FN
```

| Concept | What it means for you | Example |
|---|---|---|
| Upload Indicator | A visible bar showing the uploaded filename, size, and status | "pan_card.pdf — 245.3 KB" with a green checkmark |
| Remove Button | A button to detach the uploaded file and start over | Red "Remove" button next to the filename |
| Re-upload | Picking a new file replaces the previous one — no duplicates, no stale display | Upload "pan_v2.pdf" to replace "pan_v1.pdf" — display updates instantly |
| Complete Badge | Green checkmark confirming the upload succeeded | ✓ Complete |

### Flow Diagram

**Before (current):**

```mermaid
flowchart LR
    A["User clicks Choose file"] --> B["Selects file"]
    B --> C["File uploads silently"]
    C --> D{"Image file?"}
    D -- "yes" --> E["Raw 300px image shown"]
    D -- "no" --> F["Nothing shown"]
    G["Want to remove?"] --> H["No option available"]
    classDef manual fill:#fdecea,stroke:#c62828,color:#000
    class E,F,H manual
```

**After (proposed):**

```mermaid
flowchart LR
    A["User clicks Choose file"] --> B["Selects file"]
    B --> C["File uploads"]
    C --> D["Filename + size + Complete badge shown"]
    D --> E{"Want to remove?"}
    E -- "yes" --> F["Click Remove → field cleared"]
    F --> A
    E -- "no" --> G["Submit form"]
    E2{"Want to replace?"} --> H["Choose file again → old file replaced"]
    H --> D
    D --> E2
    classDef improved fill:#d4edda,stroke:#2e7d32,color:#000
    class D,F,H improved
```

---

## Workflow Journey

### Who is involved

| Person | Role | What they do in the journey |
|---|---|---|
| The user | Any CapHive user filling a form with file uploads (fund manager, investor, admin) | Uploads, reviews, removes, or replaces files on any form |

### The journey on one page

```mermaid
flowchart TD
    subgraph P0["Before you start (exists today)"]
        Z1["User opens a form with file upload fields"]
    end
    subgraph PA["Part A — Upload a file"]
        A1["A1 Click Choose file"] --> A2["A2 Select file from device"]
        A2 --> A3["A3 File uploads automatically"]
        A3 --> A4["A4 Filename + size + Complete badge appear"]
    end
    subgraph PB["Part B — Remove or replace"]
        B1{"B1 Want to remove?"}
        B1 -- "yes" --> B2["B2 Click Remove"]
        B2 --> B3["B3 Field returns to empty Choose file state"]
        B3 --> A1
        B1 -- "no" --> B4{"B4 Want to replace?"}
        B4 -- "yes" --> B5["B5 Click Choose file again"]
        B5 --> B6["B6 New filename replaces old one"]
        B4 -- "no" --> B7["B7 Continue filling form"]
    end
    subgraph PC["Part C — Edit existing record"]
        C1["C1 Open saved record for editing"]
        C1 --> C2["C2 Previously uploaded file shown with clickable filename"]
        C2 --> C3{"C3 Want to change it?"}
        C3 -- "yes" --> B1
        C3 -- "no" --> B7
    end
    P0 --> A1
    A4 --> B1
    classDef once fill:#e3f2fd,stroke:#1565c0,color:#000
    classDef every fill:#d4edda,stroke:#2e7d32,color:#000
    classDef edit fill:#fff3e0,stroke:#e65100,color:#000
    class A1,A2,A3,A4 once
    class B1,B2,B3,B4,B5,B6,B7 every
    class C1,C2,C3 edit
```

### Before you start

| Needed | Why | Where it comes from |
|---|---|---|
| A form with file upload fields | The file upload component must be present | KYC forms, secondaries offers/interests, KPI reports, or any form using the shared file_fields helper |
| A file to upload | The user needs a document to attach | User's device (PDF, JPG, PNG, DOC, etc.) |

### Part A — Upload a file

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| A1 | User | Form page › "Choose file" button | Clicks the Choose file button | Opens the device's file picker | Native file browser dialog |
| A2 | User | File picker dialog | Selects a file | File picker closes, upload begins immediately | Progress bar appears briefly |
| A3 | — | — | (automatic) | File uploads to server (S3 or local) | Progress bar fills and completes |
| A4 | — | — | (automatic) | Upload completes; filename and size are displayed | Filename, file size, green ✓ Complete badge, and a Remove button |

### Part B — Remove or replace

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| B2 | User | File info bar › "Remove" button | Clicks Remove | Clears the uploaded file data; resets the field | File info disappears; "Choose file" button returns to empty state |
| B5 | User | File info bar › "Choose file" button | Clicks Choose file again | Opens file picker; on selection, replaces the previous file | New filename and size replace the old ones |

### Part C — Edit existing record

| Step | Who | Where | Action | What the system does | What you see |
|---|---|---|---|---|---|
| C1 | User | Record list › Edit | Opens a saved record | Loads the form with existing data | Form fields pre-filled |
| C2 | — | File upload field | (automatic) | Shows previously uploaded file | Clickable filename (opens file in new tab), file size, Remove button |
| C3 | User | File upload field | Clicks filename link | Opens the file in a new browser tab | File displayed or downloaded |

### What the user sees

**After uploading a file:**

```
Upload Tax ID :
┌──────────────────────────────────────────────────────────┐
│  Choose file                                             │
├──────────────────────────────────────────────────────────┤
│  📄 pan_card.pdf    245.3 KB                  [ Remove ] │
├──────────────────────────────────────────────────────────┤
│  ✓ Complete                                              │
└──────────────────────────────────────────────────────────┘
  Upload a clear image or scan of your Tax ID
```

**After removing a file (back to empty state):**

```
Upload Tax ID :
┌──────────────────────────────────────────────────────────┐
│  Choose file                                             │
└──────────────────────────────────────────────────────────┘
  Upload a clear image or scan of your Tax ID
```

**On edit form with existing file:**

```
Upload Tax ID :
┌──────────────────────────────────────────────────────────┐
│  Choose file                                             │
├──────────────────────────────────────────────────────────┤
│  📄 pan_card.pdf (click to view)  245.3 KB    [ Remove ] │
├──────────────────────────────────────────────────────────┤
│  ✓ Complete                                              │
└──────────────────────────────────────────────────────────┘
  Upload a clear image or scan of your Tax ID
```

### What goes wrong

**Scenario: User uploads the wrong file**
- User uploads "electricity_bill.pdf" instead of "pan_card.pdf"
- The file info bar shows "electricity_bill.pdf — 1.2 MB"
- User clicks **Remove** → field clears back to empty "Choose file" state
- User clicks **Choose file** → selects the correct "pan_card.pdf"
- File info bar now shows "pan_card.pdf — 245.3 KB" with ✓ Complete

### Summary: the minimum actions

| # | Action | Who | How often |
|---|---|---|---|
| 1 | Click Choose file and select a document | User | Every time a file is needed |
| 2 | (Optional) Click Remove to clear an uploaded file | User | When wrong file was uploaded |
| 3 | (Optional) Click Choose file again to replace | User | When a different file is needed |

---

## User Stories

### US-1: See uploaded filename after upload

**As a** user filling a form with file uploads,
**I want** to see the filename and size of the file I just uploaded,
**So that** I can confirm the correct file was attached before submitting the form.

**Acceptance criteria:**
- After a successful upload, the filename and human-readable file size appear below the Choose file button
- A green ✓ Complete badge is shown
- For image files (JPG, PNG), only the filename is shown — no raw image preview

### US-2: Remove an uploaded file

**As a** user who uploaded the wrong file,
**I want** to click a Remove button to clear the uploaded file,
**So that** I can upload the correct file instead.

**Acceptance criteria:**
- A "Remove" button appears next to every uploaded file
- Clicking Remove clears the file and returns the field to its empty state
- If the field was originally required, the required validation is restored after removal
- On edit forms, clicking Remove on a previously saved file marks it for deletion on form submit

### US-3: Replace a file by re-uploading

**As a** user who wants to change an uploaded file,
**I want** to click Choose file again and pick a new file,
**So that** the new file replaces the old one without duplicates or stale display.

**Acceptance criteria:**
- Clicking Choose file when a file is already uploaded opens the file picker
- Selecting a new file replaces the old one
- The displayed filename and size update immediately to the new file
- Only one file is attached to the field at any time — no duplicates

### US-4: View previously uploaded file on edit

**As a** user editing a saved record,
**I want** to see the previously uploaded filename as a clickable link,
**So that** I can view or download the file before deciding whether to replace it.

**Acceptance criteria:**
- On edit forms, previously uploaded files show the filename as a clickable link
- Clicking the link opens the file in a new browser tab
- The file size is shown next to the filename
- The Remove button is available to clear the existing file

---

## UI Behavior

### File Upload Field — Empty State

```
[Label] :
┌──────────────┐
│  Choose file  │
└──────────────┘
  [Help text]
```

**Behavior notes:**
- Standard Uppy file input button
- Clicking opens the native file picker

### File Upload Field — After Upload

```
[Label] :
┌──────────────┐
│  Choose file  │
└──────────────┘
┌──────────────────────────────────────────────┐
│  📄 filename.pdf    123.4 KB      [ Remove ] │
└──────────────────────────────────────────────┘
  ✓ Complete
  [Help text]
```

**Behavior notes:**
- File info bar appears immediately after successful upload
- Choose file button remains available for re-upload
- Remove button clears everything and returns to empty state
- No page reload — all updates happen client-side via Stimulus

### File Upload Field — Edit Form with Existing File

```
[Label] :
┌──────────────┐
│  Choose file  │
└──────────────┘
┌──────────────────────────────────────────────────────┐
│  📄 filename.pdf (click to view)  123.4 KB  [ Remove ] │
└──────────────────────────────────────────────────────┘
  ✓ Complete
  [Help text]
```

**Behavior notes:**
- Filename is a clickable link opening the file in a new tab
- Remove marks the file for deletion on form submit (using Rails nested attributes `_destroy`)
- Uploading a new file replaces the existing one

---

## What This Feature Does NOT Cover

| Excluded | Covered In |
|---|---|
| Multi-file upload on a single field | Not planned — each field accepts one file |
| Drag-and-drop upload | Potential future enhancement |
| File type validation error messages | Already handled by Uppy's restriction configuration |
| File size limit enforcement | Already handled by Uppy and Shrine server-side |
| Image cropping or editing | Not planned |
| Bulk file operations (remove all, replace all) | Not needed — each field is independent |

---

## Validation Rules

| Field | Rule | Default |
|---|---|---|
| File upload (required field) | Must have a file attached before form submit | Required attribute restored if file is removed |
| File upload (optional field) | File is optional; Remove returns to empty state | No validation |
| File type | Restricted by Uppy's allowedFileTypes config (per field) | All file types allowed by default |

---

## Behavior Rules

| Scenario | What User Sees |
|---|---|
| Upload succeeds | Filename + size + Complete badge + Remove button appear |
| Upload fails (network/server error) | Uppy shows its built-in error message; file info bar does not appear |
| User clicks Remove on a just-uploaded file | File info clears; field returns to empty; required validation restored if applicable |
| User clicks Remove on a previously saved file (edit form) | File info clears; file will be deleted when form is submitted |
| User uploads a second file without removing the first | New file replaces the old one; filename and size update |
| User uploads a JPG/PNG image | Filename and size shown — no raw image preview |
| User uploads a PDF or Word doc | Filename and size shown (same as image — consistent) |
| Form has multiple file upload fields | Each field operates independently |

---

## Resolved Design Decisions

| # | Decision | Resolution |
|---|---|---|
| 1 | Should image files show a thumbnail preview? | No — consistent filename display for all file types. Document upload forms are not photo galleries. |
| 2 | Should Remove delete the file from S3 immediately? | No — on edit forms, `_destroy` is set and the file is deleted on form submit. On new forms, the cached file is simply not referenced. |
| 3 | Should Choose file button be hidden after upload? | No — it stays visible so the user can re-upload without having to Remove first. |
| 4 | Should the file info bar use a Turbo Frame? | No — it's pure client-side Stimulus; no server round-trips needed for display/remove. |

---

## Capabilities

### New Capabilities

- `forms/file-upload-feedback`: File upload fields show filename, size, and upload status after a successful upload; support file removal and replacement

### Modified Capabilities

(none — no existing spec covers the file upload input component)

---

## Impact

- **All forms with file uploads** — KYC forms (new and edit), secondaries offers and interests, KPI report uploads, and any future form using the shared file upload component
- **Shared file upload partial** — the single ERB partial used by all file upload fields
- **Shared Stimulus controller** — the single JavaScript controller managing all file upload behavior
- **No backend changes** — all changes are in the frontend (ERB partial + Stimulus controller); the `_destroy` nested attribute mechanism already exists

---

## Benefits

1. **Immediate upload confirmation** — users see the filename and size, eliminating uncertainty about whether the upload worked
2. **Self-service error correction** — the Remove button lets users fix mistakes without refreshing the page or asking support
3. **Consistent experience** — all file types (images, PDFs, docs) display the same way across all forms
4. **Faster form completion** — re-upload replaces the file in-place instead of requiring remove + re-upload
5. **Reduced support tickets** — "did my file upload?" and "how do I remove a file?" are common support questions today

---

## FAQ

| Question | Answer |
|---|---|
| Which forms are affected? | Every form in CapHive that has a file upload field — KYC, secondaries, KPI reports, offers, interests. The change is in the shared component, so it applies everywhere automatically. |
| Will existing uploaded files be affected? | No. Files already saved on records will appear with the new display (clickable filename, size, Remove button) when the record is edited. No data migration needed. |
| Can users accidentally delete files? | The Remove button only marks the file for removal — it is actually deleted when the form is submitted. If the user navigates away without submitting, nothing changes. |
| Will this change how files are stored? | No. File storage (S3, Shrine) is unchanged. This is purely a frontend display improvement. |
| Does this affect the doc-first KYC wizard? | Yes — the doc-first upload form uses the same shared component, so it gets these improvements automatically. |

---

## Design Principle for the Next Phase

- **Reuse, don't rebuild** — the Stimulus controller already manages upload lifecycle; extend it with new targets and actions rather than creating a new controller
- **Keep the shared partial shared** — all improvements go into the single `_file.html.erb` partial; do not create form-specific variants
- **No server-side changes** — the `_destroy` nested attribute pattern is already supported by the `WithFolder` concern; use it as-is
- **Watch for Uppy API surface** — ThumbnailGenerator stays wired but its display is suppressed; if Uppy is upgraded later, verify the event names still match
