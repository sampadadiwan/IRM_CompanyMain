@custom_form_editor @core
Feature: Custom form editor
  The custom form edit page lists the fields on the left, grouped by wizard step, and shows one field's settings on
  the right. Only the screen changed: the page still submits the same nested form_custom_fields_attributes, so these
  scenarios check both what the editor shows and what ends up stored.

  Background:
    Given Im logged in as a user "" for an entity "name=Fund1;entity_type=Investment Fund"
    Given the user has role "company_admin"
    And the "Investor" custom form has the fields:
      | label    | field_type  | meta_data       | step | position |
      | Founder  | TextField   |                 | end  | 1        |
      | Domicile | Select      | Domestic,Foreign | end  | 2        |
      | Score    | NumberField |                 | one  | 3        |

  # Edge case: an untouched form must save exactly what it holds — no widget may rewrite a stored value
  Scenario: Opening and saving an untouched form changes nothing
    Given the "Investor" custom form also has a hidden calculation field at position 10
    And I note every field of the "Investor" custom form
    When I open the custom form editor for "Investor"
    And I save the custom form
    Then every field of the "Investor" custom form is unchanged

  Scenario: Fields are listed by step and one field opens at a time
    When I open the custom form editor for "Investor"
    Then the form editor lists "Score" under "Step 1"
    And the form editor lists "Founder, Domicile" under "Step 3 (Default)"
    When I open the "Domicile" field in the form editor
    Then the form editor shows the "Domicile" field's settings only

  Scenario: Choices are edited as chips and saved as text
    When I open the custom form editor for "Investor"
    And I open the "Domicile" field in the form editor
    And I add the choice "Other" in the form editor
    And I remove the choice "Foreign" in the form editor
    Then the form editor preview offers "Domestic, Other"
    When I save the custom form
    Then the "Domicile" field's meta data is "Domestic,Other"

  Scenario: Number format is picked, not typed
    When I open the custom form editor for "Investor"
    And I open the "Score" field in the form editor
    And I pick 2 decimal places in the form editor
    And I save the custom form
    Then the "Score" field's meta data is "2,comma"

  # Edge case: fields the page does not show (calculations for non-support users) keep their positions
  Scenario: Dragging a field reorders it and keeps hidden fields in place
    Given the "Investor" custom form also has a hidden calculation field at position 10
    When I open the custom form editor for "Investor"
    And I drag "Founder" below "Domicile" in the form editor
    Then the form editor shows "1 unsaved change"
    When I save the custom form
    Then the "Investor" custom form's fields are ordered "Domicile, Founder"
    And the hidden calculation field is still at position 10

  Scenario: Dropping a field on a step heading moves it to that step
    When I open the custom form editor for "Investor"
    And I drag "Founder" onto the "Step 1" heading in the form editor
    And I save the custom form
    Then the "Founder" field is on step "one"

  Scenario: A condition is set as one sentence
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I set the form editor condition to "Domicile" "is" "Foreign"
    And I save the custom form
    Then the "Founder" field shows only when "domicile" "eq" "Foreign"

  Scenario: Visible to picks users instead of typing ids
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I make the field visible only to me in the form editor
    And I save the custom form
    Then the "Founder" field is shown only to me

  # Edge case: FormCustomField#read_only_and_required — the switches never allow both
  Scenario: Required and Read only cannot both be on
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I turn on "required" in the form editor
    And I turn on "read_only" in the form editor
    Then the form editor has "read_only" on and "required" off
    And I should see "A required field can't also be read only or hidden"

  # Edge case: FormCustomField#hidden_and_required — a hidden field can't be required either
  Scenario: Required and Hidden cannot both be on
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I turn on "required" in the form editor
    And I turn on "hidden" in the form editor
    Then the form editor has "hidden" on and "required" off
    And I should see "A required field can't also be read only or hidden"

  Scenario: Hidden is saved from the form editor
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I turn on "hidden" in the form editor
    And I save the custom form
    Then the "Founder" field is hidden

  Scenario: A new field takes its stored name from its label and goes last
    When I open the custom form editor for "Investor"
    And I add the field "Source of funds" in the form editor
    Then the form editor's stored name for the new field is "source_of_funds"
    When I save the custom form
    Then the "Investor" custom form has a field "source_of_funds" placed last

  Scenario: Removing a field can be undone until saved
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I press "Remove field"
    Then I should see "This field will be removed when you save"
    When I click on "Undo"
    And I press "Remove field"
    And I save the custom form
    Then the "Investor" custom form has no field "founder"

  # Edge case: a failed save keeps what was typed and opens the field that failed
  Scenario: A failed save keeps the edits and opens the field that failed
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I change the form editor label to "Founder name"
    And I open the "Domicile" field in the form editor
    And I remove the choice "Domestic" in the form editor
    And I remove the choice "Foreign" in the form editor
    And I save the custom form expecting an error
    Then the form editor shows the "Domicile" field's settings only
    And I should see "must provide at least one option"
    When I open the "Founder name" field in the form editor
    Then the form editor label is "Founder name"

  Scenario: Leaving with unsaved changes asks first
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I change the form editor label to "Founder name"
    And I follow the "Custom Forms" breadcrumb
    Then I should see "Leave without saving?"
    When I press "Stay on this page"
    Then the form editor label is "Founder name"

  # Edge case: an older type name (text_field) is saved as the current name of the same type, never as whichever
  # option comes first (the old page's CheckBox) — the model accepts current names only
  Scenario: An older field type name is saved as its current name
    Given the "Investor" custom form's "Founder" field has the older type "text_field"
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    Then I should see "Stored under the older type name text_field"
    When I save the custom form
    Then the "Founder" field's type is "TextField"

  # ── Large forms: the page must not start a rich text editor, or render every "Only when" list, per field ──────
  # A 236-field KYC form froze the browser for ~50 s ("Page unresponsive: Wait / Kill"): every field's Trix editor
  # for "More information" started on load, each forcing a layout of the whole page, and each field repeated the full
  # "Only when" list. "More information" is now plain text; the list is sent to the page once.

  # FTE-H1 — Happy path: no rich text editor anywhere in the editor; a field holding information opens with its box
  # open and the stored text in a plain text box, not counted as a change, and saved unchanged
  Scenario: A field's more information is a plain text box
    Given the "Investor" custom form's "Domicile" field has the information "Country of tax residence"
    When I open the custom form editor for "Investor"
    Then the form editor has 0 rich text editors
    When I open the "Domicile" field in the form editor
    Then the open field's more information shows "Country of tax residence"
    And the form editor shows no unsaved changes
    When I save the custom form
    Then the "Domicile" field's information is "Country of tax residence"

  # FTE-H2 — Happy path: "More information" on a field with none opens an empty box; what is typed is saved, trimmed
  Scenario: Information typed after opening More information is saved
    When I open the custom form editor for "Investor"
    And I open the "Founder" field in the form editor
    And I write "  Name of the founding partner  " as the field's more information in the form editor
    Then the form editor shows "1 unsaved change"
    When I save the custom form
    Then the "Founder" field's information is "Name of the founding partner"

  # FTE-H3 — Happy path: on the record's own form the information is the ⓘ tooltip beside the field's label, shown
  # as text — markup typed into it is never rendered as HTML (the old rich text tooltip was rendered as HTML)
  Scenario: The information shows as plain text beside the field on the record's form
    Given the "Investor" custom form's "Founder" field has the information "Use the <b>full</b> legal name"
    When I open the new investor form
    And I hover the information icon beside "Founder"
    Then the tooltip reads "Use the <b>full</b> legal name" with no markup rendered

  # FTE-E1 — Edge case: an unopened field's settings are not in the page at all (fetched when opened, LP-H1), and a
  # stored condition on a field never opened still saves unchanged
  Scenario: A stored condition on an unopened field survives an untouched save
    Given the "Investor" custom form's "Founder" field shows only when "domicile" "eq" "Foreign"
    When I open the custom form editor for "Investor"
    Then only the open field's settings are in the page
    When I save the custom form
    Then the "Founder" field shows only when "domicile" "eq" "Foreign"

  # ── Field settings load when a field is opened ──────────────────────────────────────────────────────────────────
  # The page ships the list and each field's position and step; a field's settings are fetched when it is opened
  # (FormTypesController#field_pane). Nothing about what the editor does may change — these pin that down.

  # LP-E1 — Edge case: a field opened after the page loaded is validated as it is typed, like the first one
  Scenario: A field opened later is validated as it is typed
    When I open the custom form editor for "Investor" with debug on
    And I open the "Founder" field in the form editor
    And I clear the stored name in the form editor
    Then the open field shows the error "can't be blank" before saving

  # LP-E5 — Edge case: "Only when" offers every other field — unopened ones and a new one not saved yet
  Scenario: Only when offers every other field, opened or not
    When I open the custom form editor for "Investor"
    And I add the field "Region" in the form editor
    And I open the "Founder" field in the form editor
    Then the form editor's Only when offers "Category (standard field), Domicile, Score, Region"

  # LP-E7 — Edge case: debug-only settings (Support section, editable stored name) still show on a field opened later
  Scenario: Debug settings show on a field opened later
    When I open the custom form editor for "Investor" with debug on
    And I open the "Domicile" field in the form editor
    Then the open field shows the Support settings and an editable stored name

  # LP-H1 — Happy path: the page carries no field's settings but the open one's; opening another fetches its settings,
  # and the first stays loaded
  Scenario: A field's settings are fetched when it is opened
    When I open the custom form editor for "Investor"
    Then only the open field's settings are in the page
    When I open the "Founder" field in the form editor
    Then 2 fields' settings are in the page

  # LP-X1 — Security: a Calculation field's settings are CapHive support's only — not fetchable by URL either
  Scenario: A hidden calculation field's settings cannot be fetched by URL
    Given the "Investor" custom form also has a hidden calculation field at position 10
    When I fetch the hidden calculation field's settings by URL
    Then I should see "Access Denied"
    And I should not see "Calc total"

  # LP-X2 — Security: another firm's form type's field settings are refused
  Scenario: Another firm's field settings cannot be fetched by URL
    Given another firm has a custom form with a field "Secret note"
    When I fetch that firm's field settings by URL
    Then I should see "Access Denied"
    And I should not see "Secret note"

  # SFE-H1 — Happy path: a field row's Edit on the custom form's page opens the same settings pane (chips, preview)
  # inline, without the field list or Remove; Save updates that one field and its row, and closes the panel
  Scenario: A field's Edit on the custom form's page opens the new settings inline
    When I open the custom form's page for "Investor"
    And I scroll to the bottom of a long custom form's page
    And I edit the "Domicile" field from the custom form's page
    Then the inline field editor is scrolled into view
    And the inline field editor shows the "Domicile" field's settings only
    When I add the choice "Other" in the form editor
    And I remove the choice "Foreign" in the form editor
    Then the form editor preview offers "Domestic, Other"
    When I save the inline field editor
    Then the page says the "Domicile" custom field was saved
    And the "Domicile" field's meta data is "Domestic,Other"
    And the custom form's page row for "Domicile" shows "Metadata: Domestic,Other"

  # SFE-H2 — Happy path: More checks set in the inline editor are saved and listed in the row's Properties
  Scenario: Checks set in the inline field editor show in the field's row
    When I open the custom form's page for "Investor"
    And I edit the "Founder" field from the custom form's page
    And I set the "Max Length" check to "5" in the inline field editor
    And I save the inline field editor
    Then the page says the "Founder" custom field was saved
    And the "Founder" FCF should have validation rule "max_length" equal to "5"
    And the custom form's page row for "Founder" shows "Checks: Max length 5"


  # ── Names that are already standard fields (FormCustomField#name_not_a_column / #column_clash?) ──

  # NC-X1 — Edge case: a new field named like a standard column of the record (Investor#sector) is refused — its form
  # would show two "Sector" inputs and the field's checks would cover only one
  Scenario: A new field cannot take a standard field's name
    When I open the custom form editor for "Investor"
    And I add the field "Sector" in the form editor
    And I save the custom form expecting an error
    Then I should see "is already a standard field of Investor"
    And the "Investor" custom form has no field "sector"

  # NC-E1 — Edge case: a field saved under a standard column's name before the check is flagged, and the form still
  # saves untouched around it
  Scenario: A field saved before the check is flagged and the form still saves
    Given the "Investor" custom form has a field "sector" saved before the name check
    And I note every field of the "Investor" custom form
    When I open the custom form editor for "Investor"
    Then the form editor flags "Sector" as named like a standard field
    When I open the "Sector" field in the form editor
    Then the open field warns it is also a standard field of "Investor"
    When I save the custom form
    Then every field of the "Investor" custom form is unchanged

  # NC-H1 — Happy path: the flag's "Rename it" opens the rename card with the field's name filled in; renaming clears it
  Scenario: A flagged field is renamed from its warning
    Given the "Investor" custom form has a field "sector" saved before the name check
    When I open the custom form editor for "Investor"
    And I open the "Sector" field in the form editor
    And I follow "Rename it" in the open field
    Then the rename card's old name is "sector"
    When I rename it to "investor_sector" on the rename card
    Then I should see "Field name and data successfully changed."
    And the "Investor" custom form has no field "sector"
    And the "Investor" custom form has a field "investor_sector"

  # NC-X2 — Edge case: renaming a field to a standard column's name is refused, and no stored value is moved
  Scenario: A field cannot be renamed to a standard field's name
    When I open the rename card of the "Investor" custom form
    And I rename "founder" to "sector" on the rename card
    Then I should see "Field not renamed"
    And the "Investor" custom form has a field "founder"
    And the "Investor" custom form has no field "sector"
