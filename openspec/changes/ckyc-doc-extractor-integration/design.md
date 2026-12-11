# Design: CKYC + Doc Extractor Integration

## Design Decisions

| ID | Decision | Rationale |
|----|----------|-----------|
| D1 | Move `doc_first_wizard_for_edit?` check after CKYC/KRA checks in `edit` action | CKYC/KRA is a registry verification step that should always precede document upload. The CKYC flow pre-fills trusted government data; the doc extractor then validates that data against uploaded documents. |
| D2 | No changes to `doc_first_wizard_for_edit?` method itself | The method's conditions (no skip_doc_first, no doc_first_done, not completed/verified, entity setting enabled, agent exists, no documents) are all still correct. Only the execution order changes. |
| D3 | No changes to CKYC/KRA flow | The CKYC flow (`initial_form`, `fetch_ckyc_data`, `assign_kyc_data`) is unchanged. After it completes, it redirects to `edit_investor_kyc_path`, which re-enters the `edit` action where doc-first now has its turn. |
| D4 | Restructure `edit` action to use early return for CKYC like doc-first | Currently CKYC sets `@form = "initial_form"` and falls through to `render :edit`. Moving doc-first between CKYC check and the render requires the CKYC check to either early-return or the doc-first check to go after setup but before render. We use early return for CKYC to keep both checks as clean guard clauses. |

## Implementation Detail

### Before (current `edit` action flow):

```ruby
def edit
  # ... auth, locked checks ...
  return render :doc_first_for_edit if doc_first_wizard_for_edit?   # ← LINE 241

  # ... breadcrumbs, form_type setup, custom_fields ...
  @form = "form"
  @form = "initial_form" if ckyc_or_kra_conditions?                 # ← LINE 256
  @form = "initial_form" if params[:lookup].present? && ckyc_enabled? # ← LINE 259
  render :edit, locals: { form: @form }
end
```

### After (new flow):

```ruby
def edit
  # ... auth, locked checks ...

  # CKYC/KRA check FIRST — registry verification before document upload
  if should_show_ckyc_initial_form?
    return render :edit, locals: { form: "initial_form" }
  end

  # Doc-first check SECOND — document upload + extraction before KYC form
  return render :doc_first_for_edit if doc_first_wizard_for_edit?

  # ... breadcrumbs, form_type setup, custom_fields ...
  render :edit, locals: { form: "form" }
end
```

The CKYC check becomes an early return (like doc-first) instead of setting `@form` and falling through. This avoids running form_type/custom_fields setup when showing the initial_form (which doesn't need them).

### new.html.erb fix

The same ordering issue existed in `new.html.erb`. The view checked `doc_first` before considering whether `form` was already set to `"initial_form"` by the CKYC check. Fix: added `form != "initial_form"` to the `doc_first` condition.

```erb
<%# Before (broken): doc_first renders even when CKYC should show %>
<% doc_first = entity.kyc_doc_first_wizard? && entity.agents.kyc_doc_extractor_agent? && !skip %>

<%# After (fixed): CKYC initial_form takes priority %>
<% doc_first = form != "initial_form" && entity.kyc_doc_first_wizard? && entity.agents.kyc_doc_extractor_agent? && !skip %>
```
