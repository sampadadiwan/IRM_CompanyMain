import { Controller } from "@hotwired/stimulus"
// M16 (OWASP 2026-11): data-msg is inserted as HTML (two KPI messages use <br>/<small> on purpose), and callers
// interpolate user-typed names into it (KPI, template, folder names), so it is cleaned before insertion
import DOMPurify from "dompurify"
// The sign-off time under the "I understand" tick, in the app's date-time format (same as Rails-rendered times)
import { formatLocaleDateTime } from "custom/locale_date_format"

/**
 * ConfirmController manages the global confirmation modal used throughout the application.
 * It intercepts click events on buttons/links, populates a shared modal with dynamic content,
 * and handles the submission of the associated form upon user confirmation.
 *
 * @example
 * <button data-action="click->confirm#popup"
 *         data-title="Confirm Delete"
 *         data-msg="Are you sure you want to delete this?"
 *         data-method="delete"
 *         data-notification="yes"
 *         data-reversible="no"
 *         data-docs="https://example.com/docs"
 *         data-other-info="Additional context here">
 *   Delete
 * </button>
 */
export default class extends Controller {

    connect() {
        console.log("confirm connect");
        // Every close (Cancel, Proceed, Esc) clears the "I understand" checkbox, so a popup opened by other
        // code (portfolio_agent_runner_controller.js fills this modal itself) never finds Proceed disabled
        $('#confirmModal').off('hidden.bs.modal.acknowledge')
                          .on('hidden.bs.modal.acknowledge', () => {
                              this.setupAcknowledge(undefined);
                              this.setProceedLabel(undefined);
                          });
        // Automatically show alert popup if present on page load
        if( $("#alertPopupModal").length ) {
            this.popup_status();
        }
    }

    /**
     * Triggered when a confirmation-required button is clicked.
     * Populates and opens the #confirmModal.
     *
     * @param {Event} event - The click event
     */
    popup(event) {
        let btn = $(event.currentTarget);

        // Extract basic modal content from data attributes
        let title = event.currentTarget.dataset.title || "Are you sure?";
        let method = event.currentTarget.dataset.method || "delete";
        let msg = event.currentTarget.dataset.msg || "This will permanently delete this item. Proceed?" ;
        let submitForm = event.currentTarget.dataset.submitForm;

        // A button inside a form with visible fields (a select, text or date the user filled in) must submit
        // that real form on Proceed — the modal's own form below only replays the hidden inputs, so the
        // user's choices would be lost. Point submitForm at it (giving it an id if it has none).
        const ownForm = event.currentTarget.closest("form");
        if (!submitForm && ownForm &&
            ownForm.querySelector('input:not([type="hidden"]):not([type="submit"]):not([type="button"]), select, textarea')) {
            if (!ownForm.id) ownForm.id = `confirm_form_${Date.now()}`;
            submitForm = `#${ownForm.id}`;
        }

        // A popup that submits a whole form would skip the browser's own checks (required fields,
        // patterns) — run them first and only ask once the form is valid
        const formToSubmit = submitForm && document.querySelector(submitForm);
        if (formToSubmit && !formToSubmit.reportValidity()) {
            event.preventDefault();
            return;
        }

        // Extract optional additional details
        let notification = event.currentTarget.dataset.notification;
        let reversible = event.currentTarget.dataset.reversible;
        let docs = event.currentTarget.dataset.docs;
        let otherInfo = event.currentTarget.dataset.otherInfo;

        console.log(`btn.dataset.modalId: ${event.currentTarget.dataset.modalId}`);

        // Find the form containing the clicked button to replicate its action/token
        this.deleteForm = event.currentTarget.closest("form");

        // Update basic modal content
        // M16: allowed formatting (<br>, <small>, <b> …) is kept; scripts, event handlers and javascript: links are
        // removed. An undefined msg stays a no-op, as .html(undefined) was before
        $('#confirmModal #msg').html(msg === undefined ? undefined : DOMPurify.sanitize(msg));
        $('#confirmModal #title').text(title);
        $('#confirmModal #method').val(method);
        $('#confirmModal #submitForm').val(submitForm);

        // Reset and populate additional info sections
        let hasAdditionalInfo = false;
        const detailsContainer = $('#confirmModal #confirm_details');

        // Handle Notification status (Yes/No with icons)
        if (notification) {
            hasAdditionalInfo = true;
            $('#confirmModal #confirm_notification').show();
            let icon = notification === 'yes' ? '<i class="ti ti-bell-check text-success"></i> Yes' : '<i class="ti ti-bell-off text-danger"></i> No';
            $('#confirmModal #confirm_notification_icon').html(icon);
        } else {
            $('#confirmModal #confirm_notification').hide();
        }

        // Handle Reversibility status (Yes/No with icons)
        if (reversible) {
            hasAdditionalInfo = true;
            $('#confirmModal #confirm_reversible').show();
            let icon = reversible === 'yes' ? '<i class="ti ti-refresh text-success"></i> Yes' : '<i class="ti ti-alert-triangle text-danger"></i> No';
            $('#confirmModal #confirm_reversible_icon').html(icon);
        } else {
            $('#confirmModal #confirm_reversible').hide();
        }

        // Handle Documentation link
        if (docs) {
            hasAdditionalInfo = true;
            $('#confirmModal #confirm_docs').show();
            $('#confirmModal #confirm_docs_link').attr('href', docs);
        } else {
            $('#confirmModal #confirm_docs').hide();
        }

        // Handle generic Other Info text
        if (otherInfo) {
            hasAdditionalInfo = true;
            $('#confirmModal #confirm_other_info').show();
            $('#confirmModal #confirm_other_info_text').text(otherInfo);
        } else {
            $('#confirmModal #confirm_other_info').hide();
        }

        // Show/hide the entire details section if any additional info exists
        if (hasAdditionalInfo) {
            detailsContainer.show();
        } else {
            detailsContainer.hide();
        }

        // The word on the modal's button: data-proceed, else the usual "Proceed"
        this.setProceedLabel(event.currentTarget.dataset.proceed);

        // Optional "I understand" checkbox (data-acknowledge = its label): Proceed stays disabled until it is
        // ticked. Reset on every open, so a tick from an earlier popup never carries over
        this.setupAcknowledge(event.currentTarget.dataset.acknowledge);

        // Configure the modal's hidden form to match the triggering button's form
        $("#confirm_submit").attr("action", this.deleteForm.action);

        // Handle Turbo configuration
        $("#confirm_submit").attr("data-turbo", true);
        if(btn.attr("data-turbo") == "false") {
            $("#confirm_submit").attr("data-turbo", false);
        }
        // Keep the original form's frame target, so a confirmed change answers like an
        // unconfirmed one (e.g. the Report Builder settings panel's Turbo Streams)
        const frame = this.deleteForm.dataset.turboFrame;
        if (frame) {
            $("#confirm_submit").attr("data-turbo-frame", frame);
        } else {
            $("#confirm_submit").removeAttr("data-turbo-frame");
        }

        // Sync the CSRF authenticity token
        let at = $(this.deleteForm).find('input[name="authenticity_token"]').val();
        $("#confirm_submit").find("#confirm_at").val(at);

        // Copy any extra hidden params (e.g. relation, id) from the original form
        $("#confirm_submit .extra-param").remove();
        $(this.deleteForm).find('input[type="hidden"]')
            .not('[name="_method"]')
            .not('[name="authenticity_token"]')
            .each(function() {
                $("#confirm_submit").append(
                    $("<input>").attr({ type: "hidden", name: $(this).attr("name"), value: $(this).val(), class: "extra-param" })
                );
            });

        // Initialize and display the Bootstrap modal
        var myModal = new bootstrap.Modal(document.getElementById('confirmModal'), {});
        myModal.show();

        event.preventDefault();
    }


    /**
     * Triggered when the "Proceed" button in the modal is clicked.
     * Submits the form or triggers a specific form submission if defined.
     *
     * @param {Event} event - The click event
     */
    ok(event) {
        console.log("confirm clicked");
        // A popup that asks for the "I understand" tick never proceeds without it (Enter key, a stale enabled state)
        if (this.acknowledgeRequired && !$('#confirm_acknowledge_check').prop('checked')) {
            event.preventDefault();
            return;
        }
        $('#confirmModal').modal('hide');
        let formName = $('#confirmModal #submitForm').val();
        console.log(`formName: ${formName}`);

        if ( formName ) {
            event.preventDefault();
            $(formName).submit();
        }
    }


    /**
     * Shows the "I understand" checkbox with the given label and disables Proceed until it is ticked,
     * or hides it and enables Proceed when the trigger asks for no acknowledgement.
     *
     * @param {string|undefined} label - The trigger's data-acknowledge text
     */
    setupAcknowledge(label) {
        // Remembered for ok(), which double-checks the tick
        this.acknowledgeRequired = !!label;
        // Always start unticked, with no sign-off time
        $('#confirm_acknowledge_check').prop('checked', false);
        $('#confirm_signoff_at').text('');
        if (label) {
            // text(), not html(): the label is plain words
            $('#confirm_acknowledge_label').text(label);
            $('#confirm_acknowledge').show();
            $('#confirm_proceed').prop('disabled', true);
        } else {
            $('#confirm_acknowledge').hide();
            $('#confirm_proceed').prop('disabled', false);
        }
    }

    /**
     * Names the modal's button after the action (data-proceed), or puts its own label back.
     *
     * @param {string|undefined} label - The trigger's data-proceed text
     */
    setProceedLabel(label) {
        const button = document.getElementById('confirm_proceed');
        if (!button) return;
        // The label the page was drawn with (translated), kept for the popups that name none
        button.dataset.defaultLabel ||= button.textContent;
        button.textContent = label || button.dataset.defaultLabel;
    }

    /**
     * Ticking or unticking the "I understand" checkbox enables or disables Proceed.
     */
    acknowledged(event) {
        const ticked = event.currentTarget.checked;
        $('#confirm_proceed').prop('disabled', !ticked);
        // The sign-off reads "Signed off by <name> on <now>" while ticked; just the name once unticked
        $('#confirm_signoff_at').text(ticked ? ` on ${formatLocaleDateTime(new Date())}` : '');
    }

    /**
     * Utility method to copy text to clipboard and show a notification.
     *
     * @param {Event} event - The click event
     */
    copy(event) {
        // currentTarget: the button itself, also when the click lands on the icon inside it
        const button = event.currentTarget;
        // Get the text field
        let target = $(button).data('target');
        let notify_span = $(button).data('notify');

        console.log(target);

        let copyText = $(target)[0];
        let notifyText = $(notify_span)[0];

         // Copy the text inside the text field
        navigator.clipboard.writeText(copyText.innerText);
        console.log(copyText.innerText);

        // Alert the copied text and animate
        console.log("Copied the text: " + copyText.innerText);
        $(copyText).animate({color:'blue', 'font-size': '110%'}, 1000);
        // data-copied: what to say instead of the copied text (e.g. how long a link works)
        $(notifyText).text(button.dataset.copied || `Copied ${copyText.innerHTML}`);
        if (button.dataset.copied) $(notifyText).removeClass('d-none');
    }

    /**
     * Directly show the alert popup modal.
     */
    popup_status(event) {
        $('#alertPopupModal').modal('show');
    }

}
