# KYC Form Types and Custom Fields

How custom fields, form types, extra wizard steps, jurisdiction tags and SEBI investor categories shape the KYC form your investors fill in.

> **Where to find it:** Company menu (house icon, top right) → [**Customize Forms**](/form_types) → a form type with Form Name **IndividualKyc** or **NonIndividualKyc**. The chosen form type then shapes each KYC's form. Needs company admin.

---

## Custom Fields and Form Types

Both Individual and Non-Individual KYC records support **custom fields** that extend the standard field set. Custom fields are grouped by **Form Type** — a named configuration that defines which extra fields appear on the KYC form.

### How form types work

1. Your administrator creates Form Types under Company menu → [**Customize Forms**](/form_types), choosing `IndividualKyc` or `NonIndividualKyc` as the Form Name.
2. Each Form Type can include any number of custom field definitions (text fields, dropdowns, date fields, file uploads, etc.).
3. When a KYC record is created, you select the Form Type for that record. The custom fields for that Form Type then appear on the form.
4. The investor sees and fills in those custom fields as part of their submission.

### Individual vs Non-Individual form types

Form Types are scoped to KYC type — an Individual Form Type will not appear on a Non-Individual KYC and vice versa. This allows you to have entirely different extended field sets for persons versus entities:

- **Individual examples:** Occupation, Income Range, Politically Exposed Person (PEP) status, source of funds declaration
- **Non-Individual examples:** Entity type, date of incorporation, registered address, authorised signatory details, beneficial ownership declarations, FATCA/CRS classification


---

## Dynamic Wizard Steps (Steps 4–9)

By default the KYC wizard has three fixed steps (KYC Details, Bank Details, Confirmation) plus an optional regulatory step. You can extend the wizard to up to **nine steps** by assigning custom fields to extra steps (4–9) in the Form Type configuration.

### How it works

Each custom field has a **Step** setting that controls where on the wizard it appears:

| Step value | Wizard position | Notes |
|---|---|---|
| Step 1 | Page 1 — KYC Details | Identity, PAN, date of birth |
| Step 2 | Page 2 — Bank Details | Bank account, IFSC, address |
| Step 3 (End) | Page 3 — Confirmation | Sign-off, comments, expiry |
| Step 4 | Page 4 (extra) | Only shown when fields are assigned |
| Step 5–9 | Pages 5–9 (extra) | Only shown when fields are assigned |

Extra steps appear **only when at least one custom field is assigned to that step**. If no fields are assigned to step 5, page 5 is not rendered and the investor never sees it. The wizard automatically adjusts the number of navigation circles to match the configured steps.

### Assigning a custom field to an extra step

1. Go to Company menu → [**Customize Forms**](/form_types) and open the KYC Form Type you want to configure.
2. Click **Edit**.
3. For each custom field you want on an extra step, change its **Step** dropdown to the target step (e.g. *Step 4 (Extra)*, *Step 5 (Extra)*, …).
4. Click **Save**.

The wizard will now display that many extra pages when an investor or admin opens the KYC edit form.

### Naming the steps

The KYC form shows its steps as tabs above the form: **Identity**, **Address & Bank**, **Documents & Other**, then any extra steps (named **More details** until you name them) and, for your team only, **Reporting Fields**. You can give any of them your own name:

1. Open the KYC Form Type's page (**Show** on the [Form Types](/form_types) list).
2. Find the **Step Labels** section at the top and click its **Edit**.
3. Enter a name for each step you want to rename (e.g. *Investor details*, *Beneficial Ownership*, *FATCA Declarations*), up to 40 characters. Each box shows the name used today.
4. Leave a box blank to keep the default name.
5. Click **Save Labels**.

The names appear in the step tabs of every KYC that uses this form type, for your team and for investors. They also appear in the **Step** list when you place a custom field on a step.

### Wizard navigation flow

```mermaid
sequenceDiagram
    actor I as Investor
    participant W as KYC Wizard

    I->>W: Open the KYC edit link
    W-->>I: Show the wizard steps<br/>(3 fixed + any extra + regulatory)
    loop Each step except the last
        I->>W: Fill the fields, click Next
        W->>W: Check the step, move to the next
    end
    I->>W: Fill the final step, click Save / Submit
    W-->>I: Confirmation (interim save or full submit)
```


---

## Managing Form Types: Tabbed View and Inline Edit

The **Form Type page** gives you two ways to review and maintain custom fields.

### Tabbed view

Click **Tabs by Step** at the top of the show page to switch from the flat table to a step-grouped tab view. Each tab shows only the fields assigned to that step, with a count badge. Click **Flat List** to return to the single table.

This is useful when a form type has many fields spread across multiple steps — you can quickly check what the investor will see on each page of the wizard.

### Inline edit of a single custom field

Every row in both views has an **Edit** button (pencil icon) in the Actions column. Clicking it opens an inline editor for that field above the list on the Form Type show page — no need to navigate through the full Form Type edit form.

Use inline edit for quick changes to a single field's label, step assignment, required flag, or help text without disturbing the rest of the form type.


---

## Jurisdiction-Specific Forms: Tags (SEBI, GIFT, Default)

CapHive supports multiple regulatory environments through **form type tags**. A tag is a label applied to a Form Type that indicates which regulatory regime it belongs to.

Common tags:

| Tag | Purpose |
|---|---|
| **Default** | Standard KYC form with no special jurisdiction requirements |
| **SEBI** | Form with SEBI-mandated fields (investor category, sub-category, etc.) |
| **GIFT** | Form with GIFT City / IFSC-specific fields for GIFT-registered funds |

### How tags enable multiple KYC forms per investor type

The same investor type (Individual or Non-Individual) can have multiple Form Types distinguished only by their tag. For example:

- `IndividualKyc - Default` — used for domestic investors in non-SEBI funds
- `IndividualKyc - SEBI` — used for investors in SEBI-regulated AIFs; adds SEBI investor category and sub-category fields
- `IndividualKyc - GIFT` — used for investors in GIFT City funds; adds GIFT-specific declarations

This means the same individual investor might need a different form depending on which fund they are investing in. When creating the KYC record, select the Form Type that matches the regulatory context of the fund.

### Selecting the right form type

When creating a KYC record:

1. Look at the **fund's regulatory regime** (SEBI AIF, GIFT City, offshore, domestic non-regulated, etc.).
2. Select the Form Type with the matching tag for that regime.
3. The correct jurisdiction-specific custom fields will appear automatically.

### The form type is chosen once

A KYC's Form Type is picked when the KYC is created and can't be changed afterwards, just like its KYC type:

- **On the new KYC screen** — the **New KYC** item you click (for example **Individual (GIFT)**) picks it; with two or more forms for the KYC type, the **Form** select on the new KYC lets you pick another before the first **Save**. A New KYC item without a tag uses the KYC type's **Default** form.
- **When you send a KYC** — **New KYC → Send KYC to Stakeholder** asks for the **KYC form** before anything is created or emailed.
- **After the first save** — the edit screen shows the **KYC Type** and **Form** greyed out. No one can change them: not from the screen, a link, an import's **Update Only** row (the row fails) or the API.
- **Older KYCs** created before forms were split into Individual and Non Individual may still be on the older shared form. They stay on it, shown as **Older shared form**.

If a KYC was created on the wrong form, create a new KYC on the right form and delete the old one.


---

## SEBI Investor Category and Sub-Category

For KYC records created with a SEBI-tagged form type, CapHive captures the SEBI-mandated investor classification.

### Categories

| Category | Description |
|---|---|
| **Internal** | Internal/affiliated investors (GP, employees, etc.) |
| **Domestic** | Indian resident investors |
| **Foreign** | Foreign investors (FPI, FDI, etc.) |
| **Other** | Other categories not fitting the above |

### Sub-categories

Sub-categories are hierarchically validated — the permitted sub-categories depend on the selected category. Examples:

**Domestic sub-categories include:**
- Resident Individual
- HUF
- Private Company
- Public Company
- LLP / Partnership
- Trust
- Bank / FI
- Insurance Company
- Pension Fund
- Mutual Fund
- AIF
- Government / Statutory Body

**Foreign sub-categories include:**
- NRI (Repatriable)
- NRI (Non-Repatriable)
- FPI Category I
- FPI Category II
- FVCI

> If you select a sub-category that is not valid for the chosen category, CapHive will show a validation error and prevent saving.

SEBI category data can also be stored in a separate **SEBI Data** record linked to the KYC. This allows SEBI classification to be updated independently of the main KYC fields.

---

## Frequently Asked Questions

### Troubleshooting and edge cases

**Can I import SEBI custom fields using the import?**
Yes. Include the SEBI custom field columns in your spreadsheet alongside the standard columns, and set the **Form Tag** column to `SEBI`. The import engine will apply those values to the SEBI-tagged form type's custom fields.

**How do I add more pages to the KYC wizard?**
Assign custom fields to steps 4–9 in the Form Type configuration. The wizard automatically adds a navigation circle and page for each step that has at least one field. See [Dynamic Wizard Steps](#dynamic-wizard-steps-steps-49) for the full walk-through.

**Can I give the KYC form's steps meaningful names?**
Yes, every step. Open the KYC Form Type's page, click **Edit** in the **Step Labels** section at the top and type a name (up to 40 characters) for each step you want to rename — Identity, Address & Bank, Documents & Other, the extra steps 4–9 and the Reporting step. Blank boxes keep the default name, shown inside each box.

**Why can't I change a KYC's form after it is saved?**
The form decides which custom fields the KYC has, and the values already entered, the KYC's documents and its workflow all depend on it. Moving a saved KYC to another form would leave values under fields the new form doesn't have and skip fields it requires, so the form is fixed at the first save. On the edit screen the **Form** shows greyed out; an import **Update Only** row with a different **Form Tag** fails with "Form Tag cannot be changed once the KYC is saved". To use another form, create a new KYC on it (pick the form in the **New KYC** menu) and delete the old one.

**I assigned a field to Step 5 but the wizard only shows 4 pages.**
Check that the step was saved correctly by opening the Form Type show page and switching to the **Tabs by Step** view. If the field does not appear under the Step 5 tab, re-edit the field and confirm the Step dropdown is set to *Step 5 (Extra)*.

---

## Related Guides

- [Investor KYC](investor_kyc_user_guide) — the KYC record these form types extend.
- [Custom Fields](custom_fields_user_guide) — field types, tags and payout fields in detail.
- [Importing data](investor_kyc_user_guide#importing-kyc-records) — custom field columns in the KYC import.
