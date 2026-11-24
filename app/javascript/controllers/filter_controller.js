import { Controller } from "@hotwired/stimulus"

const DATE_TYPES = ["date", "datetime", "timestamp"];
// Money / Number custom fields (ApplicationHelper#ransack_filter_attribute_types). Standard
// numeric columns keep their Rails types and so keep the plain text input.
const NUMBER_TYPES = ["number"];
// Predicates that take true / false (false inverts them). Ransack drops a condition with an
// empty value, so these rows get a true / false choice instead of a text box that could be left
// empty (the row partial renders the same on reload).
const VALUELESS_PREDICATES = ["blank", "null", "not_null"];

export default class extends Controller {
  static values = { attributeTypes: Object }

  connect() {
    console.log("filter connect");
    $('form').on('click', '.remove_fields', function(event) {
        $(this).closest('.row').remove();
        event.preventDefault();
    });
    $('form').on('click', '.add_fields', function(event) {
        var time = new Date().getTime();
        var regexp = new RegExp($(this).data('id'), 'g');

        // console.log(`regexp: ${regexp}`);
        // console.log(`$(this).data('fields'): ${$(this).data('fields')}`);

        $(this).parent().before($(this).data('fields').replace(regexp, time));
        event.preventDefault();
    });
    $('form').on('change', '.attribute-select', (event) => {
        this.toggleValueField(event.target);
    });
    $('form').on('change', '.predicate-select', (event) => {
        this.togglePredicate(event.target);
    });
  }

  // Shows the true / false choice for is blank / is null / is not null; going back to a
  // predicate that takes a value restores the input for the row's attribute, empty.
  // Worked examples E16–E19 — openspec/changes/fix-custom-field-date-money-filters/design.md
  togglePredicate(predicateSelect) {
    const row = predicateSelect.closest('.row');
    const attributeSelect = row && row.querySelector('.attribute-select');
    if (!attributeSelect) return;

    const wasValueless = row.dataset.valueless === "true";
    if (VALUELESS_PREDICATES.includes(predicateSelect.value)) {
      this.applyValueless(row);
    } else if (wasValueless) {
      this.toggleValueField(attributeSelect);
    }
  }

  applyValueless(row) {
    const textWrapper = row.querySelector('.value-field-text');
    const dateWrapper = row.querySelector('.value-field-date');
    const boolWrapper = row.querySelector('.value-field-bool');
    const textInput = textWrapper && textWrapper.querySelector('input');
    const hiddenInput = dateWrapper && dateWrapper.querySelector('[data-locale-date-target="hidden"]');
    const boolSelect = boolWrapper && boolWrapper.querySelector('select');
    if (!textInput || !hiddenInput || !boolSelect) return;

    // Same one-enabled-input invariant as toggleValueField: the true / false choice submits
    textWrapper.classList.add('d-none');
    dateWrapper.classList.add('d-none');
    boolWrapper.classList.remove('d-none');
    textInput.disabled = true;
    hiddenInput.disabled = true;
    boolSelect.disabled = false;
    if (!boolSelect.value) boolSelect.value = "true";
    row.dataset.valueless = "true";
  }

  // Swaps a condition row's value input between the plain text field, a number field and
  // the locale-date widget depending on the newly selected attribute's type.
  // Only one value input (text, date or the true / false choice) is left enabled so exactly one
  // `value` param submits.
  toggleValueField(select) {
    const row = select.closest('.row');
    if (!row) return;

    const textWrapper = row.querySelector('.value-field-text');
    const dateWrapper = row.querySelector('.value-field-date');
    if (!textWrapper || !dateWrapper) return;

    // textInput/hiddenInput are the two elements the disabled-toggle invariant below
    // depends on (exactly one enabled so exactly one `value` param submits) — bail
    // out rather than risk leaving both/neither enabled if either is missing.
    const textInput = textWrapper.querySelector('input');
    const hiddenInput = dateWrapper.querySelector('[data-locale-date-target="hidden"]');
    if (!textInput || !hiddenInput) return;

    const attributeType = this.attributeTypesValue[select.value];
    const isDate = DATE_TYPES.includes(attributeType);
    const isNumber = NUMBER_TYPES.includes(attributeType);

    textWrapper.classList.toggle('d-none', isDate);
    dateWrapper.classList.toggle('d-none', !isDate);

    const displayInput = dateWrapper.querySelector('[data-locale-date-target="display"]');
    const pickerInput = dateWrapper.querySelector('[data-locale-date-target="picker"]');

    textInput.disabled = isDate;
    hiddenInput.disabled = !isDate;
    const boolWrapper = row.querySelector('.value-field-bool');
    if (boolWrapper) {
      boolWrapper.classList.add('d-none');
      const boolSelect = boolWrapper.querySelector('select');
      if (boolSelect) { boolSelect.disabled = true; boolSelect.value = "true"; }
    }
    // Worked examples H5, E3 — number box for Money / Number custom fields, text otherwise
    textInput.type = isNumber ? "number" : "text";
    if (isNumber) { textInput.step = "any"; } else { textInput.removeAttribute("step"); }

    // Clear whatever the previous attribute's value was — it doesn't carry meaning
    // for the newly selected attribute.
    textInput.value = "";
    hiddenInput.value = "";
    if (displayInput) displayInput.value = "";
    if (pickerInput) pickerInput.value = "";
    row.dataset.valueless = "false";

    // A new attribute under is blank / is null / is not null still needs no value
    const predicateSelect = row.querySelector('.predicate-select');
    if (predicateSelect && VALUELESS_PREDICATES.includes(predicateSelect.value)) this.applyValueless(row);
  }
}


