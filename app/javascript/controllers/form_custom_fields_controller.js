import { Controller } from "@hotwired/stimulus"

export default class extends Controller {

    static cfe;

  connect() {
    console.log("form_custom_fields_controller connect");

    // Attach an 'input' event listener to all elements with the class 'custom_field'
    // When the input value changes, the 'valueChanged' function is called with the event target as an argument
    $( ".custom_field" ).on("input", (event)=>{
        const el = event.target;
        // Typed in: from now on leaving the field checks it (focusout below)
        el.dataset.fcfTouched = "1";
        // Re-test the format / pattern as the value changes (applyTextRule)
        this.applyTextRule(el);
        // Already flagged: re-check as it is corrected, so the message goes once the value is right (and changes if
        // it breaks a different rule) - not on the first keystroke
        if (this.hasCustomFieldError(el)) this.checkCustomField(el);
        this.valueChanged(el);
    });

    // Leaving a field you typed in checks it against all its rules, so a mistake shows before Save. A field only
    // tabbed past is left alone - no page of "is required" on the way through a new form; Save still checks it
    this.onFocusOut = (event) => {
        const el = event.target;
        if (el.classList && el.classList.contains("custom_field") && el.dataset.fcfTouched) this.checkCustomField(el);
    };
    this.element.addEventListener("focusout", this.onFocusOut);

    // Iterate over each element with the class 'custom_field'
    // If the value of the element is not an empty string, call the 'valueChanged' function with the element as an argument
    $( ".custom_field" ).each((idx, elem) => {
        if($(elem).val() !== null && $(elem).val() !== "") {
            this.valueChanged(elem);
        }
    });

    // The browser's native required-field validation only shows its own
    // tooltip, which looks inconsistent with the red field_with_errors
    // styling used for server-validated fields (eg. primary_email).
    // The 'invalid' event doesn't bubble, but it does fire during the
    // capturing phase, so we catch it at the document level and replace
    // the native UI with the same highlight used elsewhere in the app.
    document.addEventListener("invalid", (event) => {
        if ($(event.target).hasClass("custom_field")) {
            event.preventDefault();
            this.showCustomFieldError(event.target);
        }
    }, true);

    // Format shortcut and textarea pattern have no HTML constraint attribute, so the browser's own check would miss
    // them. Keep each one's verdict on the input as a custom validity, from the start and on every change: then
    // whichever check runs - the browser's when form-validation (FormCard) takes novalidate off on Save, or
    // checkCustomFields below when the form keeps it - sees a broken format with the other rules
    this.element.querySelectorAll(".custom_field").forEach((el) => this.applyTextRule(el));

    // Most record forms are built with client_side_validations (form_with validate: true), which puts novalidate on
    // the form - so the browser never checks the rules the custom field inputs carry (min/max value, min/max length,
    // pattern, required) and a value like 100 for "Max value 10" went to the server unchecked. Check them here on
    // submit instead; the backend (WithCustomField#check_custom_field_formats) still checks everything on save.
    this.onSubmit = (event) => this.checkCustomFields(event);
    this.checkedForms = [...new Set(
        Array.from(this.element.querySelectorAll(".custom_field")).map((el) => el.form).filter(Boolean)
    )];
    // Capture phase: runs before the form's own submit handlers (client_side_validations, Turbo), so a refused
    // submit is stopped before anything is sent
    this.checkedForms.forEach((form) => form.addEventListener("submit", this.onSubmit, true));
  }

  disconnect() {
    (this.checkedForms || []).forEach((form) => form.removeEventListener("submit", this.onSubmit, true));
    this.element.removeEventListener("focusout", this.onFocusOut);
  }

  // One field against its rules: a failure shows through the 'invalid' listener (checkValidity fires it), a pass
  // clears any message. Fields not on screen and files are left to Save / the server, as in checkCustomFields
  checkCustomField(el) {
    if (el.offsetParent === null || el.type === "file") return;
    this.applyTextRule(el);
    if (el.checkValidity()) this.clearCustomFieldError(el);
  }

  hasCustomFieldError(el) {
    return $(el).closest(".form-group").find(".custom-field-error-message").length > 0;
  }

  // Refuses the submit while a shown custom field breaks one of its rules. checkValidity() fires each failing
  // input's 'invalid' event, which the listener above turns into the red highlight and message
  checkCustomFields(event) {
    const form = event.target;
    // Re-test formats / patterns now (a value may have been set without an input event), so checkValidity() below
    // reports them with the rest
    form.querySelectorAll(".custom_field").forEach((el) => this.applyTextRule(el));
    const failing = Array.from(form.querySelectorAll(".custom_field")).filter((el) =>
        // Fields not on screen (hidden by a condition, another wizard step) and files (kept as documents, checked
        // on save) are left to the server, as before
        el.offsetParent !== null && el.type !== "file" && !el.checkValidity()
    );
    if (failing.length === 0) return;

    event.preventDefault();
    event.stopImmediatePropagation();
    failing[0].scrollIntoView({ behavior: "smooth", block: "center" });
    failing[0].focus({ preventScroll: true });
  }

  // Marks the input invalid (custom validity) while its value breaks its format shortcut or textarea pattern
  // - with the message the server would give, so the browser's hover text says the same
  applyTextRule(el) {
    // Hidden by its condition (a .fcf.conditional wrapper set to display:none): not checked - a stale "invalid" here
    // made the browser refuse the submit with only "An invalid form control is not focusable" in the console.
    // The wrapper's own style, not :hidden, which would also skip fields on a wizard step not open yet (COND-X1)
    const wrapper = el.closest(".fcf.conditional");
    if (wrapper && wrapper.style.display === "none") { el.setCustomValidity(""); return; }
    const failure = this.textRuleFailure(el);
    if (!failure) { el.setCustomValidity(""); return; }
    const label = this.customFieldLabel(el);
    el.setCustomValidity(el.dataset.fcfErrorMessage ||
        (failure === "format" ? `${label} is not a valid ${el.dataset.fcfFormat}` : `${label} format is invalid`));
  }

  // The field's label as the form shows it (the server's messages start with it)
  customFieldLabel(el) {
    return $(el).closest(".form-group").find("label").first().text().trim() || "This field";
  }

  // "format" / "pattern" when a non-blank value breaks the field's format shortcut or (textarea) pattern, else null.
  // Blank values are left alone, as on the server (required is checked separately)
  textRuleFailure(el) {
    const value = el.value;
    if (!value) return null;
    const { fcfFormatPattern, fcfFormatFlags, fcfPattern } = el.dataset;
    if (fcfFormatPattern && !new RegExp(fcfFormatPattern, fcfFormatFlags || "").test(value)) return "format";
    if (fcfPattern) {
      try {
        if (!new RegExp(fcfPattern).test(value)) return "pattern";
      } catch (e) {
        return null; // a pattern the browser cannot read is left to the server
      }
    }
    return null;
  }

  // The words the server uses for the same rule (WithCustomField#validate_*), or the field's own Custom Error
  // Message when it has one - so the message is the same before and after a save
  customFieldMessage(elem) {
    if (elem.dataset.fcfErrorMessage) return elem.dataset.fcfErrorMessage;
    const label = this.customFieldLabel(elem);
    const v = elem.validity;
    if (v.valueMissing) return `${label} is required`;
    if (v.rangeUnderflow) return `${label} must be at least ${elem.min}`;
    if (v.rangeOverflow) return `${label} must be at most ${elem.max}`;
    if (v.tooShort) return `${label} must be at least ${elem.minLength} characters`;
    if (v.tooLong) return `${label} must be at most ${elem.maxLength} characters`;
    if (v.patternMismatch) return `${label} format is invalid`;
    if (v.badInput && elem.type === "number") return `${label} must be a number`;
    // Format / pattern: applyTextRule already set the message
    if (v.customError) return elem.validationMessage;
    return elem.validationMessage;
  }

  // Highlights an invalid custom field with Bootstrap's own invalid styling: a red border on the input and a red,
  // regular-weight message under it (as doc_checks/_check does). Not a <label class="message"> inside
  // .field_with_errors - the theme makes labels bold and dark, which overrode the inherited red
  showCustomFieldError(elem) {
    const $group = $(elem).closest(".form-group");
    $(elem).addClass("is-invalid");
    // Replace any earlier message: a field can fail a different rule on the next try
    $group.find(".custom-field-error-message").remove();
    const message = $("<div class='invalid-feedback d-block custom-field-error-message'></div>").text(this.customFieldMessage(elem) || "can't be blank");
    $(elem).after(message);
  }

  clearCustomFieldError(elem) {
    $(elem).removeClass("is-invalid");
    $(elem).closest(".form-group").find(".custom-field-error-message").remove();
  }

  initialize() {
    // Hide all elements with the class 'fcf.conditional.hide'
    $("body").find(".fcf.conditional").hide();
    // Show all elements with the class 'fcf.conditional.show'
    // $("body").find(".fcf.conditional.show").show();
    // Initialize subcategories based on the selected category
    const categoryDropdown = this.element.querySelector(
      "select[id$='_investor_category']"
    );

    if (categoryDropdown) {
      this.updateSubcategories(categoryDropdown.value, categoryDropdown);
    }
  }

  investor_category_changed(event) {
    this.updateSubcategories(event.target.value, event.target);
  }

  // This function is called when the value of an element with the class 'custom_field' changes
  valueChanged(changed_elem) {

    // Get the id and value of the changed element
    let fcf_change_id = $( changed_elem ).attr("id");
    console.log(`fcf_change_id = ${fcf_change_id}`);
    let required_on_show = $( changed_elem ).attr("required");
    // A multi-select .val() is an array, so trim per element rather than trimming the joined
    // string — that way " Passport" is cleaned whether it arrives alone or as "Other, Passport".
    // Legacy values saved before the option lists were cleaned still carry that space, and an
    // untrimmed comparison below would leave the dependent field hidden.
    // A checkbox's .val() is its fixed value attribute ("1") whether ticked or not, so a checkbox
    // that drives a condition reports its state: its value when ticked, "0" when not - what a
    // CheckBox custom field stores. A standard field whose server-side value differs (the Document
    // "Template" toggle is "true"/"false", Document#standard_condition_values) says so with
    // data-checked-value / data-unchecked-value.
    let raw = changed_elem.type === "checkbox"
      ? (changed_elem.checked ? (changed_elem.dataset.checkedValue ?? changed_elem.value)
                              : (changed_elem.dataset.uncheckedValue ?? "0"))
      : $( changed_elem ).val();
    let val = (Array.isArray(raw) ? raw : [raw]).map(v => (v == null ? "" : v.toString().trim())).join(",");
    console.log(`required_on_show = ${required_on_show}, ${val}`);
    let fcf_change_value = val.toLowerCase();
    // console.log( `Input ${fcf_change_id} changed to ${fcf_change_value}` );

    // Iterate over each element with the class 'fcf.conditional' which is dependent on fcf_change_id
    $("body").find(`.fcf.conditional.${fcf_change_id}`).each((idx, elem) => {
        // We have a field that is dependent on the changed field
        // We have to use the criteria eq, not eq, etc. to match the value
        // We have the state show, hide
        let criteria = $(elem).attr("data-match-criteria")
        let data_match_value = $(elem).attr("data-match-value").trim().toLowerCase();
        let matched = null;
        if (fcf_change_value && criteria == "contains") {
            matched = (fcf_change_value.includes(data_match_value) || data_match_value.includes(fcf_change_value)) ? "matched" : "not-matched";
        } else if (criteria == "gt" || criteria == "lt" || criteria == "gte" || criteria == "lte") {
            const num_fcf_change_value = parseFloat(fcf_change_value);
            const num_data_match_value = parseFloat(data_match_value);

            if (!isNaN(num_fcf_change_value) && !isNaN(num_data_match_value)) {
                if (criteria == "gt") {
                    matched = num_fcf_change_value > num_data_match_value ? "matched" : "not-matched";
                } else if (criteria == "lt") {
                    matched = num_fcf_change_value < num_data_match_value ? "matched" : "not-matched";
                } else if (criteria == "gte") {
                    matched = num_fcf_change_value >= num_data_match_value ? "matched" : "not-matched";
                } else { // criteria == "lte"
                    matched = num_fcf_change_value <= num_data_match_value ? "matched" : "not-matched";
                }
            } else {
                matched = "not-matched"; // Cannot compare non-numeric values
            }
        }
        else {
            matched = data_match_value == fcf_change_value ? "matched" : "not-matched";
        }

        // Get the initial state of the element
        let initial_state = $(elem).hasClass("show") ? "show" : "hide";
        // Create a switch value to determine if the element should be shown or hidden
        let switch_val = `${matched}-${criteria}-${initial_state}`;

        console.log(`switch_val = ${switch_val}`)
        switch( switch_val ) {
            case "matched-eq-show":
            case "matched-contains-show":
            case "not-matched-not_eq-show":
            case "matched-gt-show":
            case "matched-lt-show":
            case "matched-gte-show":
            case "matched-lte-show":
                $(elem).show();
                if (required_on_show) {
                    this.require_form_elements(elem);
                }
                // Shown again: check its rules (a value it starts with may break them)
                $(elem).find(".custom_field").each((_, input) => this.applyTextRule(input));
                break;
            default:
                $(elem).hide();
                this.clear_form_elements(elem);
                break;
        }
    });
  }


  // This function is called when the conditional element is hidden.
  // It clears the form elements in the hidden element
  clear_form_elements(elem) {
    let has_file_input = $(elem).find(':file').length > 0;
    if (has_file_input) {
      // File inputs need to be handled differently
      // We should not clear the other fields associated with the file like name, send_email etc
      // see _file.html.erb custom field
      $(elem).find(':input').each((idx, input) => {
        switch(input.type) {
            case 'file':
                // jQuery(input).val('');
                break;
        }
        // Remove the required attribute from the form element
        $(input).removeAttr('required');
        this.clearCustomFieldError(input);
        // ...and any format verdict it had (applyTextRule clears it on a hidden field)
        this.applyTextRule(input);
      });
    } else {
      $(elem).find(':input').each((idx, input) => {
        const $input = jQuery(input);
        switch(input.type) {
            case 'password':
            case 'text':
            case 'textarea':
            case 'file':
            case 'select-one':
            case 'select-multiple':
            case 'date':
            case 'number':
            case 'tel':
            case 'email':
                $input.val('');
                break;
            case 'checkbox':
            case 'radio':
                input.checked = false;
                break;
        }
        // Remove the required attribute from the form element
        $input.removeAttr('required');
        this.clearCustomFieldError(input);
        // The value was cleared without an input event: clear its format verdict too (COND-X1)
        this.applyTextRule(input);
      });
    }
  }

  require_form_elements(elem) {
    let has_file_input = $(elem).find(':file').length > 0;
    if(has_file_input) {
      // File inputs need to be handled differently
      // We should not require other fields associated with the file like owner_tag, send_email etc
      // see _file.html.erb custom field
      let req = false;
      console.log("File input found");
      $(elem).find(':file').each(function() {
        let field_id = $(this).attr('id');
        if(field_id) {
          // Sometimes file has already been uploaded, so dont require it
          let req = $(`#document_required_${this.id}`).val();
          if(req == "true") {
            console.log(`Adding required to ${this.type} ${field_id}`);
            $(this).attr('required', 'required');
          }
        }
      });
      return;
    } else {
      $(elem).find(':input').each(function() {
        let required = $(this).parent(".form-group").attr('data-mandatory');
        console.log(`required = ${required}`);
        if (required == "true") {
          console.log(`Adding required to ${this.type} ${this.id}`);
          $(this).attr('required', 'required');
        }
      });
    }
  }

  updateSubcategories(selectedCategory, categoryElement) {
    const SEBI_INVESTOR_SUB_CATEGORIES_MAPPING = {
      Internal: [
        "Sponsor",
        "Manager",
        "Directors/Partners/Employees of Sponsor",
        "Directors/Partners/Employees of Manager",
        "Employee Benefit Trust of Manager",
      ],
      Domestic: [
        "Banks",
        "NBFCs",
        "Insurance Companies",
        "Pension Funds",
        "Provident Funds",
        "AIFs",
        "Other Corporates",
        "Resident Individuals",
        "Non-Corporate (other than Trusts)",
        "Trusts",
      ],
      Foreign: ["FPIs", "FVCIs", "NRIs", "Foreign Others"],
      Other: [
        "Domestic Developmental Agencies/Government Agencies",
        "Others",
      ],
    };

    // Find the subcategory dropdown within the same form
    const formElement = categoryElement.closest("form");
    const subCategoryDropdown = formElement.querySelector(
      "select[id$='_investor_sub_category']"
    );

    if (!subCategoryDropdown) {
      console.error("Subcategory dropdown not found");
      return;
    }

    // Store the existing selected value
    const existingValue = subCategoryDropdown.value;

    // Get the subcategories for the selected category
    const subCategories =
      SEBI_INVESTOR_SUB_CATEGORIES_MAPPING[selectedCategory] || [];

    // Clear the current subcategories
    subCategoryDropdown.innerHTML = "";

    // Populate the dropdown with new subcategories
    subCategories.forEach((subCategory) => {
      const option = document.createElement("option");
      option.value = subCategory;
      option.textContent = subCategory;

      // Set as selected if it matches the existing value
      if (subCategory === existingValue) {
        option.selected = true;
      }

      subCategoryDropdown.appendChild(option);
    });
  }

}


