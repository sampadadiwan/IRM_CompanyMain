# Custom Fields and Form Types User Guide

Custom fields let you add your own fields to CapHive's standard records — extra KYC questions, fund-specific investor data, CRM attributes, deal notes, and more — without any change to the database. You define them on a **Form Type**, and every record of that kind in your organisation then shows the extra fields on its form, its page, and its list filters.

> **Where to find it:** Company menu (the house icon at the top right) → [**Customize Forms / Design Personalized Form**](/form_types); open a Form Type with **Show** and add fields with **Edit** → **Add Field**, or create one with [**New Form Type**](/form_types/new). The menu item needs the *Form Types* permission on your login, and creating or editing Form Types needs the company admin role.

This guide is written for company administrators. It covers where to find Form Types, how to create one, how to add and configure custom fields, the field types available, multi-step forms, conditional visibility, regulatory fields, and how the data is stored.

**Quick answer — how to add a custom field:**

1. Open the **Company menu** (the house icon at the top right of every page) and click **Customize Forms**. This opens the [**Form Types**](/form_types) list.
2. Click the Form Type for the record you want to extend (for example **Investor**), or click **New Form Type** if none exists yet.
3. Click **Edit**, then **Add Field**.
4. Type a **Label**, choose a **Type**, and if you need them set **Help text**, **Choices**, **Required**, **Show in filter** and, under **When it shows**, the step.
5. Click **Save**. The field now appears on every record of that kind.

Details for each step are below.

---

## Table of Contents

1. [Key Concepts](#key-concepts)
2. [What a Form Type Is](#what-a-form-type-is)
3. [Where to Find Form Types](#where-to-find-form-types)
4. [Which Records Support Custom Fields](#which-records-support-custom-fields)
5. [Creating a Form Type](#creating-a-form-type)
6. [Several Form Types for One Record](#several-form-types-for-one-record)
7. [Adding Custom Fields](#adding-custom-fields)
8. [Custom Field Settings](#custom-field-settings)
9. [Field Types](#field-types)
10. [Ordering Fields](#ordering-fields)
11. [Changing Fields from a Record or Form](#changing-fields-from-a-record-or-form)
12. [Choosing a List's Columns](#choosing-a-lists-columns)
13. [Multi-Step Forms](#multi-step-forms)
14. [Extra KYC Steps (4–9)](#extra-kyc-steps-49)
15. [Reviewing a Form Type](#reviewing-a-form-type)
16. [Required and Read-Only Fields](#required-and-read-only-fields)
17. [Conditional Visibility](#conditional-visibility)
18. [Regulatory Fields](#regulatory-fields)
19. [Payout Fields (SWIFT, IBAN)](#payout-fields-swift-iban)
20. [Showing a Field to Specific Users](#showing-a-field-to-specific-users)
21. [How the Data Is Stored](#how-the-data-is-stored)
22. [Renaming a Field](#renaming-a-field)
23. [Importing Custom Field Data](#importing-custom-field-data)
24. [Worked Example](#worked-example)
25. [Frequently Asked Questions](#frequently-asked-questions)

---

## Key Concepts

| Term | Meaning |
|------|---------|
| **Form Type** | The container for custom fields. One Form Type belongs to one kind of record (Investor, Investor KYC, Capital Commitment…) and holds every custom field for that kind. |
| **Custom Field** | A single extra field defined inside a Form Type — for example "Tax Registration Number" on Investor. |
| **Form Name** | The kind of record a Form Type applies to. Chosen from a fixed list when you create the Form Type. |
| **Tag** | A short label that tells several Form Types for the same record kind apart (for example "Individual" vs "Institutional" commitments). |
| **Field Type** | The kind of input — text, number, date, dropdown, money, file, and so on. |
| **Step** | Which page of a multi-step form (KYC, onboarding) the field appears on. |
| **Condition** | A rule that shows a field only when another field has a certain value. |
| **Regulatory Field** | A compliance field mandated by a regulator (SEBI, MAS…), pre-loaded by CapHive. You can't change its definition; your team fills in its value. |

---

## What a Form Type Is

A **Form Type** is the definition of "what extra fields does this kind of record have in my organisation". Think of it as the blueprint for the custom part of a form:

- It is tied to exactly **one record kind** (the **Form Name**, e.g. `Investor`).
- It holds an **ordered list of custom fields**, each with a type, label, step, and rules.
- It applies to **every record of that kind** in your entity — existing records pick it up as soon as it is saved, and new records use it automatically.
- It controls where the fields show up: on the record's **create/edit form**, on the record's **page**, in **list filters** (for fields marked *Show in Filter*), in **imports and exports**, and in the [Report Builder](report_builder_user_guide).

Most record kinds have **one** Form Type per organisation. A few (commitments, KYC, offers, interests) can have several, distinguished by **Tag**, so that different categories of the same record can carry different fields.

```mermaid
graph LR
    Entity[Your organisation] --> FormType[Form Type<br/>Form Name = Investor]
    FormType --> F1[Custom Field<br/>Relationship Tier · Select]
    FormType --> F2[Custom Field<br/>AUM · Money]
    FormType --> F3[Custom Field<br/>Onboarded On · Date]
    FormType -.applies to.-> Records[Every Investor record<br/>form · page · filters · reports]
```

---

## Where to Find Form Types

Form Types live under the **Company menu** in the top bar:

1. Click the **Company menu** icon at the top right of any page.
2. Click **Customize Forms** ("Design Personalized Form").

This opens the [**Form Types**](/form_types) list. Each row is one Form Type; click a row to open it. The **New Form Type** button at the top creates a new one.

**Who can see it:** the menu entry appears only for users whose role has the *Form Types* permission enabled. Creating, editing and deleting Form Types requires the **Company Admin** role. Investor users never see it.

---

## Which Records Support Custom Fields

The **Form Name** dropdown on a new Form Type lists every record kind that supports custom fields. The most commonly used are:

| Record (Form Name) | Typical use |
|--------------------|-------------|
| **Investor** (Stakeholder) | CRM fields — relationship tier, AUM, source of introduction. |
| **InvestorKyc / IndividualKyc / NonIndividualKyc** | Extra onboarding and compliance questions on the KYC wizard. |
| **CapitalCommitment** | Fund-specific commitment data. |
| **CapitalCall / CapitalRemittance / CapitalDistribution / CapitalDistributionPayment / CapitalRemittancePayment** | Operational metadata on calls, remittances and distributions. |
| **PortfolioInvestment / AggregatePortfolioInvestment** | Deal-specific investment data. |
| **Deal / DealInvestor / InvestmentOpportunity / ExpressionOfInterest** | Pipeline and deal-flow attributes. |
| **Offer / Interest / SecondarySale** | Secondary-sale participant data. |
| **Fund / FundUnitSetting / FundReport / FundRatio** | Fund-level attributes and reporting fields. |
| **Kpi / KpiReport / InvestorKpiMapping / Valuation / InvestmentInstrument** | Portfolio monitoring and valuation fields. |
| **Document / Task / Approval / ApprovalResponse / AccountEntry / User / InvestorAccess / SupportAgent** | Custom attributes on supporting records. |

If a record kind is not in the dropdown, custom fields are not available for it.

---

## Creating a Form Type

You only need to do this once per record kind (unless the kind allows several, see the next section). If a Form Type for the record already exists in the list, open it and skip to [Adding Custom Fields](#adding-custom-fields).

1. Go to [**Company menu → Customize Forms**](/form_types).
2. Click **New Form Type**.
3. The form is titled **Customize: New**. Fill in:

| Field | Notes |
|-------|-------|
| **Form Name** | Pick the record kind from the dropdown — `Investor`, `InvestorKyc`, `CapitalCommitment`, and so on. This cannot be changed later. |
| **Tag** | Required (defaults to `Default`). A short label for this Form Type. For record kinds that allow only one Form Type, anything descriptive (e.g. `Default`) is fine. For kinds that allow several, the tag is what tells them apart and must be unique per record kind. |

4. You can add custom fields right away in the **Custom Fields** section using **Add Field** (see below), or save the empty Form Type and add fields later.
5. Click **Save**.

On save, the Form Type is linked to every existing record of that kind in your organisation, and the Form Type opens on its own page.

> **Regulatory fields** pre-load the standard compliance fields for KYC and investment-instrument Form Types. They are not on this form: company admins add the SEBI set from the Form Types list with **Add Reporting Fields → SEBI**; the other environments (CRISIL, IFSC, MAS) are set up by CapHive support. See [Regulatory Fields](#regulatory-fields).

---

## Several Form Types for One Record

Most record kinds have a single Form Type per organisation, and the system prevents a second one. These kinds may have **several**, distinguished by **Tag**, so different investor categories or commitment types can carry different field sets:

- Capital Commitment
- Investor KYC (individual / non-individual)
- Offer and Interest
- Support Agent

Each record is assigned to one of the Form Types for its kind; the fields it shows come from that Form Type.

---

## Adding Custom Fields

Custom fields are added from the Form Type's edit screen.

1. Go to [**Company menu → Customize Forms**](/form_types) and click the Form Type (for example **Investor**).
2. Click **Edit**. The page is titled **Customize: Investor**. The fields are listed on the left, grouped by step; the field you click opens on the right.
3. Click **Add Field** under the list. A new field is added at the end and opens on the right.
4. Type its **Label** — the **Stored as** name fills itself in from it — and choose a **Type**. The other settings are described in [Custom Field Settings](#custom-field-settings).
5. Repeat **Add Field** for as many fields as you need. The bar at the bottom counts the unsaved changes.
6. Click **Save**.

```mermaid
flowchart LR
    List["Left: Fields<br/>grouped by step<br/>search, drag to reorder"] -->|click a field| Pane["Right: one field<br/>1 What it is · 2 Options<br/>3 Rules · 4 When it shows<br/>+ live preview"]
    Pane --> Save["Bottom bar<br/>N unsaved changes · Save"]
```

The new fields are now shown on every record of that kind — on the create/edit form, on the record's page, and (if *Show in Filter* is ticked) as a filter on the list page.

**Editing a single field later:** open the Form Type page and click the **Edit** (pencil) icon on the field's row. An inline editor opens above the list, with the same settings and validation as the full editor. Use this for quick fixes — a label, a step, toggling *Required* — without opening the whole form.

**Bulk add / edit:** on the Form Type page, **Download Custom Fields** exports the field definitions to Excel and **Upload Custom Fields** imports them back, so you can set up many fields in a spreadsheet.

---

## Custom Field Settings

Click a field in the list to open its settings on the right. They are in four sections, with a live preview of the field beside them. Only the **Stored as** name and the **Type** are mandatory.

| Section | Setting | What it does |
|---------|---------|--------------|
| 1 · What it is | **Label** | What users see on the form. Leave blank to derive it from the stored name ("Tax Registration Number"). |
| | **Type** | The kind of input. See [Field Types](#field-types). |
| | **Help text** | A hint displayed below the field. |
| | **Stored as** | The internal name and the column name used in imports and exports. Filled in from the label for a new field — "Tax Registration Number" is stored as `tax_registration_number`. **Cannot be changed after saving** (see [Renaming a Field](#renaming-a-field)). |
| 2 · Options | **Choices** | Select, Radio, DataList and MultiSelect: the options, added one at a time (type, then Enter) and removed with ×. Required for those types. *Start with nothing picked* leaves the dropdown empty until someone chooses. |
| | **Number format** | Number fields: decimal places and thousands separator. *As typed* applies no formatting. |
| | **Currency** | Money fields: an ISO code such as `USD`, to override the record's own currency. Blank uses the record's currency. |
| | **Edit as text** | Shows the stored value as text (comma-separated choices, `2,comma`). A value the choices or number boxes can't show exactly always opens as text, so it is never rewritten. |
| 3 · Rules | **Required** | The record can't be saved until the field is filled. |
| | **Read only** | Investors see it on the form but can't change it; your team can. The saved value is kept. *Required* on a Read only field applies to your team only. |
| | **Hidden** | Not shown on the form at all, but its value is still saved with it — e.g. a value set by an import or default that the person filling the form shouldn't see. Turning it on turns *Required* off. |
| | **Internal** | For your team only: investors don't see it on forms, including the KYC email link, but your team can still fill it in. *Required* on an Internal field applies to your team only. It still shows on the record's details page. |
| | **Show in filter** | Adds the field as a filter on the record's list page. Not available for File, Header, Grid Columns or Calculation fields. |
| | **More checks** | Validation rules that fit the type: length, pattern and format for text; range for numbers, money and dates; number of picks for multi-select; *Unique*; a custom error message. |
| 4 · When it shows | **On … of the form** | Which page of a multi-step form the field is on — Step 1, 2, 3, or Steps 4–9 (extra, KYC only). "Step 3 (Default)" puts it on the last fixed page. Single-page forms ignore this. |
| | **Only when** | Conditional visibility as one sentence: *Only when [field] [is] [value]*. See [Conditional Visibility](#conditional-visibility). |
| | **Visible to** | *Everyone*, or *Only these users…* picked from your company's users. See [Showing a Field to Specific Users](#showing-a-field-to-specific-users). |
| Below the sections | **More information about this field** | Optional plain text, shown when someone hovers the ⓘ beside the field's label on the form. Use it for guidance too long for **Help text** (which sits under the field). Line breaks are kept; formatting such as bold or links is not — anything typed shows exactly as typed. Opens by itself when the field already has some. |

---

## Field Types

| Field type | What the user gets | Options (section 2) |
|------------|--------------------|-----------|
| **TextField** | Single-line free text (the default). | — |
| **TextArea** | Multi-line free text. | — |
| **NumberField** | A number, formatted on display. | Optional **Number format**. |
| **Money** | A monetary amount in the record's currency. | Optional **Currency** to override, e.g. `USD`. |
| **DateField** | A date picker in the user's locale format. | — |
| **CheckBox** | A yes/no tick box. | — |
| **Select** | A dropdown with a single choice. | Required: the **Choices**. |
| **Radio** | Radio buttons with a single choice. | Required: the **Choices**. |
| **MultiSelect** | A dropdown allowing several choices. | Required: the **Choices**. |
| **DataList** | A text box with suggested values; the user can type anything or pick a suggestion. | Required: the suggestions, under **Choices**. |
| **File** | A file upload attached to the record. | — |
| **Header** | Not an input — a section heading placed between fields to group them. | — |
| **GridColumns** | Tabular data entry. Configured by CapHive support; hidden from the normal editor. | — |
| **Calculation** | A value computed from other fields by a formula. Configured by CapHive support; hidden from the normal editor. | — |

---

## Ordering Fields

Fields appear in the order of the list on the Form Type's edit page. Drag a field (by ⋮⋮) above or below another to move it; drop it on a step's heading to move it to the top of that step, which also changes its step. Fields the page doesn't show you (calculations, internal fields) keep their places. You can also use the inline **Edit** on the Form Type page to move one field. Use a **Header** field to put a titled divider between groups of fields. You can also drag fields into order in the side panel described next.

---

## Changing Fields from a Record or Form

You don't have to leave a record to fix its fields. Company admins see a small form icon:

- on a record's page, beside the minimize button of the card that shows its custom fields (for example an investor's page);
- on a record's new or edit form, on the right of the form's header.

Clicking it opens a side panel listing the record's Form Type fields in form order. In it you can:

- drag a field to reorder it;
- click a label to rename it;
- switch **Required**, **Read only** and **Internal** (hidden from investors) on or off;
- open ⌄ to edit the help text;
- remove a field (✕; click ↶ to keep it before saving);
- add a field — a label and a type (Text, Number, Date, Text area, Check box, Select with comma-separated options, or Money in your company's currency).

```mermaid
flowchart LR
    A["Record page or form"] --> B["Click the form icon"]
    B --> C["Side panel:<br/>reorder, rename,<br/>flags, add, remove"]
    C --> D{"Save?"}
    D -- "Cancel / Esc" --> A
    D -- "Save" --> E["Every record on the<br/>Form Type changes"]
    E --> F["Page refreshes<br/>in place"]
```

Nothing changes until you click **Save**; Cancel or Esc closes the panel without saving. After saving, the page refreshes where you were. The change applies to every record on that Form Type. Calculation fields are shown locked (only CapHive support can change them), regulatory fields are not listed, and conditions, validation rules and steps stay on the full Form Type page (the ↗ link in the panel).

---

## Choosing a List's Columns

Lists of records (Investors, Capital Commitments, Capital Calls, Funds, Distributions and many more) have a columns button (▦) right of the list's search box. It opens a side panel with the list's columns, where company admins can drag columns into order, rename a heading, remove a column, add one (the record's fields, your custom fields, or fields of related records), set a column's data type and alignment, add a derived field (a column whose value is a path you type), or reset to the standard columns. **Save** stores the whole list at once and only that list reloads, keeping your search, sort and page.

```mermaid
flowchart LR
    A["List with a search box"] --> B["Columns button"]
    B --> C["Side panel:<br/>drag, rename,<br/>add, remove"]
    C --> D["Save"]
    D --> E["Only this list reloads,<br/>search and page kept"]
    D --> F["Every list of this<br/>kind in your company"]
```

The columns belong to your company and the record kind, not to one person: every list of that kind shows the change. When a saved report with its own columns is open, the panel edits the report's columns instead. **Configure Grids** on the Form Type page shows the same list on a full page, with **Show**, **Edit** and **Delete** for each saved column.

---

## Multi-Step Forms

Custom fields can be placed on numbered steps, ending with a fixed review step. KYC forms can add extra steps beyond that.

```mermaid
graph LR
    S1[Step 1<br/>Basic info] --> S2[Step 2<br/>Additional details]
    S2 --> S3[Step 3<br/>Compliance]
    S3 --> SEnd[Review & submit]
    SEnd --> S4[Step 4<br/>Extra]
    S4 --> SN[Steps 5–9<br/>Extra]
```

| Step | Use |
|------|-----|
| Step 1 | First page (basic/required fields). |
| Step 2 | Additional details. |
| Step 3 | Compliance or supplementary. "Step 3 (Default)" is where fields land if no step is chosen. |
| Review | The final fixed step. |
| Steps 4–9 | Extra pages (KYC only). |

Multi-step forms are used for investor onboarding and KYC, where the fields don't fit on one page. On records with a single-page form the step is ignored.

---

## Extra KYC Steps (4–9)

For **Investor KYC** form types, the wizard can run up to nine pages. Any step (4–9) that has at least one field assigned becomes a live page automatically.

**To set up extra steps:**

1. Edit the Investor KYC form type.
2. Click each field and, under **4 · When it shows**, set **On … of the form** to the target step (Step 4 … Step 9).
3. Save.
4. Optionally, open the Form Type page and click **Edit** in the **Step Labels** section at the top. On a KYC form you can rename every step, including **Identity**, **Address & Bank** and **Documents & Other** (up to 40 characters, e.g. "Beneficial Ownership"). An extra step left blank is called **More details**. Labels are specific to your entity.

The wizard then shows extra navigation steps and renders the pages in order, skipping any step that has no fields.

```mermaid
sequenceDiagram
    actor A as Admin/Investor
    participant W as KYC Wizard

    A->>W: Open KYC
    W-->>A: Show steps (3 fixed + any extras)
    loop Steps 1–3
        A->>W: Fill + Next
    end
    loop Steps 4–9 (only those with fields)
        A->>W: Fill + Next
    end
    A->>W: Save on the final step
```

---

## Reviewing a Form Type

The Form Type page (click a row in the [**Form Types**](/form_types) list) lists every field with its position, import column name, label, type, properties, condition and step. When fields span more than one step, two views are available:

- **Tabs by Step** — one tab per step, with a field count, to audit what appears on each wizard page and spot fields on the wrong step. **Flat List** switches back.
- **Inline edit** — every field row has an **Edit** action to quickly fix a label, change a step, or toggle "required", with the same validation as the full editor.

Buttons at the bottom of the page: **Edit** (the full editor, where you add fields), **Delete** (permanently removes the Form Type and its field definitions — there is no restore — but keeps the data already saved on records), **Configure Grids** (the list-column editor for this record kind — the same list as the columns button on a list, plus Show / Edit / Delete per column; see [Choosing a List's Columns](#choosing-a-lists-columns)), **Download Custom Fields** and **Upload Custom Fields** (Excel export/import of the field definitions).

---

## Required and Read-Only Fields

- **Required** fields must be filled before the form can be submitted — including when editing existing records created before the field was made required (unless the field is hidden by its condition).
- **Read only** fields are locked for investors: text, number, money and date boxes can't be typed in, and drop-downs, check boxes and choice buttons are greyed out. Your team edits them as usual. Saving keeps the stored value.
- **Hidden** fields are not shown on the form, but the value already stored in them is sent with the form and kept.
- **Internal** fields are not shown to investors on a form. Your team sees and fills them as usual, and they still show on the record's details page. An Internal field can be Required: that asks your team for it, never the investor.
- On a KYC, required custom fields hold back only the investor's **Submit KYC**. Your own team can save and verify with them blank.
- **Required** on a Read only or Internal field asks your team only, never the investor.

---

## Conditional Visibility

A field can appear only when another field has a particular value. Open the field and, under **4 · When it shows**, complete the sentence *Only when [field] [is] [value]*:

| Part | Meaning |
|------|---------|
| **Only when** | The controlling field, picked from a list: a standard field (Investor *Category*, Investor KYC *KYC type*) or another custom field in the same Form Type. *— always —* means no condition. |
| **is / is not / contains / is less than / is at most / is more than / is at least** | How to compare. |
| **value** | The value to compare against. When the controlling field is a dropdown, its choices are suggested as you type. |

The field is shown when the sentence holds and hidden otherwise.

```mermaid
flowchart LR
    Parent[e.g. KYC type<br/>Individual / Non-Individual] -->|value matches| Child[e.g. Date of Birth<br/>shown only for Individual]
```

Rules:

- Conditions can be nested at most **two levels deep** — a conditional field can't depend on a field that is itself conditional on a third.
- A hidden field is not validated as required.
- While the controlling field is blank, the conditional field stays hidden, even with *is not*.

---

## Regulatory Fields

Regulatory fields are standard compliance fields mandated by a regulator. Setting a **regulatory environment** on a form type pre-loads the standard set for that jurisdiction:

| Environment | Use |
|-------------|-----|
| **SEBI** | SEBI KYC and investment fields. |
| **CRISIL** | CRISIL reporting fields. |
| **IFSC** | Banking IFSC code fields. |
| **MAS** | Singapore MAS compliance fields. |

These apply to Individual KYC, Non-Individual KYC and Investment Instrument Form Types. Company admins add the **SEBI** set themselves: on the [**Form Types**](/form_types) list, use **Add Reporting Fields → SEBI** on the Form Type's row and confirm. CRISIL, IFSC and MAS are set up by CapHive support. The field definitions are maintained by CapHive and can't be edited by entity admins.

---

## Payout Fields (SWIFT, IBAN)

Some firms keep payout details that are not in the KYC's own bank fields — a SWIFT/BIC code or an IBAN for a foreign account — in custom text fields. Marking such a field as a **payout field** makes a change to it count as a bank change, exactly like a change of the account number: **Bank Verified** goes off, a verified KYC is unverified, the change is recorded and emailed to the investor and the firm's approvers, and a different KYC approver must verify the KYC (see [KYC Verification Checks](kyc_verification_checks_user_guide#when-the-bank-details-change)).

| Choice | Use it for | How a change is shown in emails and on the KYC page |
|---|---|---|
| **Bank code (shown in full)** | SWIFT/BIC, routing number, sort code | In full, like the IFSC: "SWIFT Code EBILAEADXXX → NBADAEAAXXX" |
| **Account identifier (last 4 only)** | IBAN or another account number | Last 4 characters only: "IBAN ending 3456 → ending 8901" |

- **Where:** the **Payout field** choice on a text field of an Individual or Non-Individual KYC form — in Form Types › **Edit** (under **3 · Rules**), on the field's own edit form, and in the custom fields side panel opened from a KYC page (the bank icon on the row; the choice is in the row's details).
- **Who:** a company admin, or CapHive support. Only text fields on KYC forms can be marked.
- **Unmarking:** removing the mark, or deleting a marked field, is done only by CapHive support — otherwise one person could unmark a SWIFT field, change it alone and mark it again. A company admin can still switch a marked field between the two kinds.
- **Marking changes no KYC:** nobody is unverified and no email is sent when you mark a field. The rules apply to changes saved after the mark; edits made before it stay in the audit trail only.
- A mark applies only to the form it was set on: mark the field on both the Individual and the Non-Individual form if both have it.

---

## Showing a Field to Specific Users

A field can be restricted to named users — useful for sensitive internal fields. Open the field and, under **4 · When it shows**, set **Visible to** to *Only these users…*, then tick the users (search by name or email). Leave it on *Everyone* to show the field to everyone. The setting holds about eight users; past that the editor says the limit is reached.

---

## How the Data Is Stored

Custom field values are stored against the record under each field's name, for example:

```json
{
  "tax_registration_number": "ABC1234",
  "annual_income": 5000000,
  "date_of_birth": "1980-05-15"
}
```

This means:

- No database changes are needed to add a field.
- Values are preserved even if the field definition is later deleted (the definition itself is deleted permanently; add a field with the same **Name** to show the values again).
- Values can be pulled into the [Report Builder](report_builder_user_guide).

---

## Renaming a Field

Field names can't be changed in the UI once created, because the stored data is keyed by the original name. If you genuinely need to rename a field (which requires migrating existing values), ask CapHive support to perform it. You can change the **Label** at any time.

---

## Importing Custom Field Data

When you import records, any custom-field columns in the file are detected automatically, and fields are created as **TextField**s for any new columns not already defined — so imported data is immediately visible and editable. Change their field types afterwards if needed. Review what was created under **Import Uploads**.

---

## Worked Example

Adding a FATCA declaration to non-individual KYC, shown only for foreign entities:

1. **Company menu → Customize Forms**, open the `NonIndividualKyc` Form Type (or **New Form Type** with Form Name `NonIndividualKyc` and a tag).
2. Click **Edit → Add Field**: **Label** *Country of Tax Residence*, **Type** **Dropdown**, and the countries under **Choices**.
3. **Add Field** again: **Label** *FATCA Reference*, a text **Type**, and under **4 · When it shows** put it on **Step 4** and complete *Only when [Country of Tax Residence] [is not] [your home country]*.
4. Save, then on the Form Type page click **Edit** in the **Step Labels** section and set Step 4 to "FATCA Declarations".
5. The KYC wizard now shows a "FATCA Declarations" page, and the FATCA Reference field appears only when a foreign tax residence is selected.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I find custom fields in CapHive?**
Click the house icon at the top right to open the Company menu, then **Customize Forms** ("Design Personalized Form"). It opens the [**Form Types**](/form_types) list, one row per Form Type with its **Name** and **Tag**. See [Where to Find Form Types](#where-to-find-form-types).

**How do I open one Form Type and its fields?**
On the [**Form Types**](/form_types) list click **Show** on the row. The page lists every field with position, name, label, type, properties, condition and step, and has **Flat List** / **Tabs by Step** views plus **Edit**, **Delete**, **Configure Grids**, **Download Custom Fields** and **Upload Custom Fields** at the bottom. See [Reviewing a Form Type](#reviewing-a-form-type).

**Where do the custom fields show up once added?**
On the create and edit form of every record of that kind (on the chosen step for multi-step forms such as KYC), on the record's page, as list filters for fields with **Show in Filter**, in imports and exports, and in the Report Builder. See [What a Form Type Is](#what-a-form-type-is).

**I can't see Customize Forms in the menu.**
The item needs the *Form Types* permission on your own login and is never shown to investor logins. Ask your company administrator to switch the permission on for your user (Company menu → [**User / Company Employees**](/users)); creating and editing whole Form Types also needs the company admin role.

**Who can manage Form Types and custom fields?**
Company admins create, edit and delete Form Types and add fields in the full editor. Any user with the *Form Types* permission can open the list, view a Form Type, download its definitions and use the inline **Edit** on a single field. **Calculation** fields can only be changed by CapHive support.

### Creating, updating and managing custom fields

**How do I add a custom field?**
Company menu → [**Customize Forms**](/form_types) → open the Form Type for the record → **Edit** → **Add Field** → type its **Label** and choose a **Type** → **Save**. See [Adding Custom Fields](#adding-custom-fields).

**How do I make a custom field required only in some cases?**
Tick **Required** and, under **4 · When it shows**, complete *Only when [field] [is] [value]*. The field is then required only while it is shown. For example, *Guardian name* can be required only when *Investor is a minor* is Yes. While the first field is still blank, the second stays hidden and is not asked for.

**How do I check the format of a custom field, such as an email, PAN or IFSC?**
Click the field and open **More checks** under **3 · Rules**. Text fields can have a minimum and maximum length and a format such as email, phone, PAN, GSTIN or IFSC; numbers and dates can have a lowest and highest value. You can also require a **Unique** value and write your own error message.

**How do I move a custom field to another step of the KYC form?**
Drag it under another step in the list on the left, or click it and change **On … of the form** under **4 · When it shows**. Then **Save**. Answers already given are kept.

**How do I add longer guidance to a custom field?**
Use **More information about this field** at the bottom of the field's settings. It shows when someone points at the ⓘ beside the label. For one short line under the field, use **Help text** instead.

**How do I create a Form Type?**
On the [**Form Types**](/form_types) list click **New Form Type**, choose the **Form Name** (record kind), keep or change the **Tag** (it defaults to `Default`), optionally add fields with **Add Field**, and **Save**. See [Creating a Form Type](#creating-a-form-type).

**How do I edit an existing custom field?**
For one field, open the Form Type page and click the field row's **Edit** (pencil) action; for several, click **Edit** at the bottom of the page, click each field in the list and change it on the right, then **Save** once. The stored name cannot be changed there. See [Custom Field Settings](#custom-field-settings).

**How do I delete a custom field?**
Open the Form Type → **Edit**, click the field in the list, click **Remove field** and **Save**. Until you save, **Undo** brings it back. The definition is deleted; values already stored on records stay in place but are no longer shown. See "What happens when I delete a custom field?" below.

**How do I delete a whole Form Type?**
Open it and click **Delete**, then confirm the prompt "Delete custom form? Note this will not delete the custom data in saved …". The Form Type and all its field definitions are removed permanently.

**How do I set up many fields at once?**
On the Form Type page click **Download Custom Fields** for an Excel file of the current definitions, edit or add rows, then **Upload Custom Fields**, which opens the import form (import type Form Custom Field) with a sample file. Rows with an **Id** update that field; rows without one create a new field.

**How do I get an import template that includes my custom fields?**
On the [**Form Types**](/form_types) list click **Import Template** on the Form Type's row. It downloads an Excel template for importing records of that kind with a column for each custom field. See [Importing Custom Field Data](#importing-custom-field-data).

**How do I change which columns show in a record list?**
Click the columns button (▦) right of the list's search box (company admins only), change the list in the side panel and click **Save**; only that list reloads. The same editor is on **Configure Grids** on the Form Type row or page. The change applies to every list of that record kind in your company. See [Choosing a List's Columns](#choosing-a-lists-columns).

**Can I change a record's custom fields from its page or form?**
Yes, if you are a company admin: click the form icon beside the minimize button of the card showing the fields, or on the right of a form's header. Reorder, rename, switch Required / Read only / Internal, edit help text, remove or add fields, then **Save**; the page refreshes in place. See [Changing Fields from a Record or Form](#changing-fields-from-a-record-or-form).

**Why don't I see the columns button or the form icon?**
Both are shown only to company admins of the company that owns the list or record, and never while you act as an investor. A list whose record kind has no standard columns, and a list of fields chosen elsewhere (such as a KYC's reporting fields), have no button.

**How do I add SEBI regulatory fields?**
On the [**Form Types**](/form_types) list, rows for Individual KYC, Non-Individual KYC and Investment Instrument Form Types have **Add Reporting Fields → SEBI** for company admins; confirm the prompt. Other environments (CRISIL, IFSC, MAS) are set up by CapHive support. See [Regulatory Fields](#regulatory-fields).

**How do I label extra KYC steps?**
Open the KYC Form Type's page and click **Edit** in the **Step Labels** section at the top. You can rename every step of a KYC form, not only the extra ones, up to 40 characters each. An extra step with no label is called **More details**. See [Extra KYC Steps (4–9)](#extra-kyc-steps-49).

### Why use custom fields

**Why should I use custom fields?**
They let you capture data your organisation needs (relationship tier, tax residency, fund-specific terms) on CapHive's own records instead of in side spreadsheets, with validation, filters, imports, exports and reports working on it. No development or database change is needed.

**What can I do with custom fields that I cannot do otherwise?**
Add extra questions to the KYC wizard on up to nine pages, show fields only when another answer matches, give different commitment or KYC categories different fields, restrict sensitive fields to named users, compute values with calculations, and use the fields as list filters, report columns and document-template data.

**Who typically uses custom fields?**
Company administrators and operations leads design the forms, usually with CapHive support for complex setups; fund and IR teams fill the fields in on records; stakeholders (investors) fill KYC custom fields on the portal; reporting teams pull the values into reports and generated documents.

**What happens if I don't set up custom fields?**
Records only have CapHive's standard fields. Anything extra has to live outside the platform, cannot be filtered or reported on, and cannot be collected from investors through the KYC wizard.

### What happens when I …

**What happens when I mark a custom field as a payout field?**
Nothing changes on existing KYCs: nobody is unverified and no email is sent. From then on, a change of that field from one value to another on a KYC of that form is a bank change: Bank Verified goes off, the change is recorded and emailed to the investor and your approvers, and a different KYC approver must verify the KYC. See [Payout Fields](#payout-fields-swift-iban).

**What happens when I save a new Form Type?**
The Form Type is created for your company, and every existing record of that kind that had no Form Type is linked to it straight away, so its fields appear on those records' forms and pages. A second Form Type for the same record kind is refused unless the kind allows several. No one is notified.

**What happens when I remove a field in the side panel and save?**
The field's definition is deleted, as **Delete** on the Form Type page does: it disappears from forms and pages for every record on that Form Type. Values already entered stay stored on the records, unseen; adding a field with the same name later shows them again. The panel warns you before you save.

**What happens to my form when I save the fields panel from it?**
The page refreshes after saving so the form shows the new fields, so anything you typed in the form and had not saved yet is lost. The panel says so above its list — save the record first if you have changes.

**What happens when I add a custom field?**
The field appears immediately on every record of that kind; existing records simply show it empty. Nothing is written to the records until someone fills it in. If you tick **Required**, see the next question.

**What happens when I make a field Required?**
From then on a record of that kind cannot be saved from its form without a value in that field (unless the field is hidden by its condition). That includes editing existing records that were created before the field existed, so fill the value in or leave the field optional until your data is complete.

**Does a required custom field stop my team from saving or verifying a KYC?**
No. On a KYC only the investor is held to required fields, when they click **Submit KYC**. Your team sees the red star but can save and verify with the field blank. On other records, such as stakeholders and commitments, a required field must be filled before anyone can save.

**What happens when I delete a custom field?**
The definition is removed, but the stored values remain on each record — just no longer shown or editable through the form. There is no restore; add a field with exactly the same **Name** to show and edit the values again.

**What happens when I delete a Form Type?**
The Form Type and all its field definitions are deleted permanently; the values already saved on records are kept. The records stop showing those fields until a Form Type with fields of the same names is created again.

**What happens when I import records with columns that are not custom fields yet?**
Any extra column in the import file is added to the record kind's Form Type as a **TextField** labelled with the column header (a Form Type is created if none exists), so the imported values are visible and editable at once. Review and change the field types afterwards.

**Are a custom field's rules checked when I import records?**
Yes. Formats, lengths, ranges and unique values are checked, and a row that breaks a rule fails with the field's message in the results file. In a KYC import, only the values you filled in are checked; a required field left blank does not fail the row.

**What happens when I upload custom field definitions?**
Each spreadsheet row creates a new field or, if it carries an existing field's **Id**, updates that field in your Form Type. Rows that fail validation are reported in the import's results file. Existing record values are not changed.

### Troubleshooting and edge cases

**Why can't I unmark a payout field or remove it in the side panel?**
Removing the payout mark, or deleting a marked field, is done only by CapHive support, because after it one person could change the SWIFT or IBAN alone. The side panel shows a **Support** chip and no ✕ on a marked field, and saving "No" is refused with "Payout fields can only be unmarked by CapHive support." You can still switch it between **Bank code** and **Account identifier**.

**Why is there no Payout field choice on my custom field?**
The choice is shown only on text fields of an Individual or Non-Individual KYC form, and only to company admins and CapHive support. Check boxes, selects, text areas and fields on other forms can't be payout fields; sending a mark for one is refused with "Only text fields on a KYC form can be payout fields".

**What is the difference between a bank code and an account identifier payout field?**
A **bank code** (SWIFT/BIC, routing number) is shown in full in the change emails and on the KYC page, like the IFSC. An **account identifier** (IBAN) holds the account number itself, so only its last 4 characters are ever shown, like the bank account number.

**Can I add custom fields to any record?**
Only the record kinds listed in the **Form Name** dropdown. See [Which Records Support Custom Fields](#which-records-support-custom-fields).

**Can I rename a custom field?**
Not from the normal screens: the **Name** is the key under which values are stored. CapHive support can rename a field and migrate its stored values; ask them, ideally outside peak hours. You can change the **Label** at any time. See [Renaming a Field](#renaming-a-field).

**Can I make a single-select dropdown?**
Yes — use the **Dropdown** (Select) type, or **Radio buttons**, and add the options under **Choices**. **MultiSelect** allows several choices.

**Can conditional fields chain together?**
Up to two levels deep — a field can depend on another conditional field, but no further.

**I imported data and see values but no field exists — what now?**
Add a custom field with the same name; the existing values will then display and become editable.

**Can different investor categories have different fields?**
Yes for Capital Commitment, Investor KYC, Offer and Interest — create several Form Types for the same record kind, distinguished by tag, and assign each record to the right one. Other record kinds allow one Form Type.

**Can I add more than three KYC steps?**
Yes — up to nine wizard pages. Assign fields to steps 4–9; each step with at least one field becomes a page. See [Extra KYC Steps](#extra-kyc-steps-49).

**The form type page is too long — can I see it by step?**
Switch to **Tabs by Step** at the top of the page.

**Saving a Form Type fails with "Duplicate names detected". Why?**
Two fields normalise to the same stored name (for example "Tax ID" and "tax_id"). Stored names must be unique within a Form Type; change or remove one and save again. After a failed save your edits stay on the page, and the field that failed is opened and marked with a red dot in the list.

**Why does my new custom field say it is already a standard field?**
Its stored name is the same as a field CapHive already has on that record, so the form would show two boxes for one name. Give it a different name, for example *Tax PAN copy* instead of *PAN*. Older fields that clash keep working and show a warning.

**Why is my conditional custom field never shown?**
The field it depends on is blank, or its value is not exactly the one in *Only when*. A blank answer hides the field even when the condition is *is not*. When the first field is a dropdown, pick the value from the suggestions instead of typing it.

**I get an error when saving a Select, Radio, DataList or MultiSelect field.**
These types need at least one option under **Choices**. A **Money** field's **Currency**, if set, must be a valid code such as `USD`.

**Why can't I tick both Required and Hidden?**
A field that nobody can fill in on the form can't also be mandatory: the form could never be saved. So turning on **Hidden** turns **Required** off, and turning on **Required** turns **Hidden** off. A **Read only** or **Internal** field can be Required: that asks your team, never the investor.

**How do I keep a field from investors but still fill it in myself?**
Turn on **Internal**. Investors don't see it on forms, and your team does. **Hidden** would take it off the form for your team too, and **Read only** shows it to investors, locked. Internal does not remove the value from the record's details page.

**What is the difference between Read only and Hidden?**
**Read only** is about investors: they see the field but can't change it, while your team can. **Hidden** takes the field off the form for everyone. In both cases the stored value is kept when the form is saved.

**My Calculation field edit was rejected. Why?**
Calculation fields (and adding them) are restricted to CapHive support users because their formulas run on every save of the record. Ask support to change the formula.

## Related Guides

- [Investor KYC](investor_kyc_user_guide) — the KYC wizard where extra steps and regulatory fields appear.
- [Stakeholders (Investors)](investors_user_guide) — the most common record kind to extend with CRM fields.
- [Capital Commitments](capital_commitments_user_guide) — several commitment Form Types distinguished by tag.
- [Report Builder](report_builder_user_guide) — using custom field values as report columns.
- [Validation Rule Engine](validation_rule_engine_user_guide) — additional data checks on top of Required fields.
- [Approvals](approvals_user_guide) — response custom fields such as `approved_amount` read when a fund approval closes.
- [Audit Trail](audit_trail_user_guide) — seeing when a custom field value changed and who changed it.
