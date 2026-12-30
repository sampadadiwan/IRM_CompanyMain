import { Controller } from "@hotwired/stimulus"
import { checkVisibleCustomFields } from "custom/custom_field_checks"

export default class extends Controller {
    // startStep: the step to open on, e.g. "#step-spv" when the form comes back with an error there
    static values = { startStep: String };

    connect() {
        this.initialize();
        if (this.startStepValue) this.openStep(this.startStepValue);
        $(".wizard_form").enableClientSideValidations();
        console.log("Wizard controller connected");
    }

    initialize() {
        console.log("WizardController: initialize called");
        let validateFields = this.validateFields.bind(this);
        let validateSection = this.validateSection.bind(this);

        let submitBtn = $(".wizard_form").find("input[type='submit'], button[type='submit']");
        submitBtn.off("click").on("click", (e) => {
            console.log("WizardController: submitBtn clicked");
            // A Save on a middle step (data-wizard-submit-here) submits once its own step is valid,
            // instead of moving on to the next step like every other wizard submit does
            if (e.currentTarget.hasAttribute("data-wizard-submit-here")) {
                if (!validateSection(e.currentTarget, validateFields, false)) e.preventDefault();
                return;
            }
            if (validateSection(e.currentTarget, validateFields)) {
                e.preventDefault();
            }
        });

        var navListItems = $('div.setup-panel div a'),
            allWells = $('.setup-content'),
            allNextBtn = $('.nextBtn'),
            allPrevBtn = $('.prevBtn');

        allWells.hide();

        // The step tabs (StepPills :tabs design) replace the numbered circles on screen; rebuilt here because
        // fund_type / portfolio_report_extract_editor call initialize() again after adding or moving steps
        this.buildStepTabs();
        const controller = this;

        navListItems.off("click").on("click", function (e) {
            e.preventDefault();
            console.log("WizardController: navListItem clicked", $(this).attr('href'));
            var $target = $($(this).attr('href')),
                $item = $(this);

            if (!$item.hasClass('disabled')) {
                navListItems.removeClass('btn-primary').addClass('btn-default');
                $item.addClass('btn-primary');
                allWells.hide();
                $target.show();
                $target.find('input:eq(0)').focus();
                controller.markStepTabs($item.attr('href'));
            }
        });

        allNextBtn.off("click").on("click", function () {
            console.log("WizardController: nextBtn clicked");
            validateSection(this, validateFields);
        });

        // Back navigation is not validated — the step being left already passed validation to get here.
        // Keep focus in the field on mousedown: blurring it would run its blur validation, and the error
        // message that inserts can shift Back out from under the pointer before the click lands.
        // Server-rendered step tabs (KYC form): a step already completed can be clicked to go back to it
        $(this.element).off("click.stepTabs").on("click.stepTabs", "nav[data-step-tabs-static] .step-tab-done", function () {
            const step = $(this).attr("data-step");
            const link = $('div.setup-panel div a[href="#step-' + step + '"]');
            if (link.length && !link.hasClass('disabled')) link.trigger('click');
        });

        allPrevBtn.off("mousedown").on("mousedown", (e) => e.preventDefault());
        allPrevBtn.off("click").on("click", function () {
            console.log("WizardController: prevBtn clicked");
            var curStep = $(this).closest(".setup-content"),
                curStepBtn = curStep.attr("id"),
                prevStepWizard = $('div.setup-panel div a[href="#' + curStepBtn + '"]').parent().prev().children("a");

            if (prevStepWizard.length && !prevStepWizard.hasClass('disabled')) {
                prevStepWizard.trigger('click');
            }
        });

        $('div.setup-panel div a.btn-outline-primary').first().trigger('click');
    }

    // Opens a step other than the first; the steps before it count as already completed
    openStep(href) {
        const links = Array.from(this.element.querySelectorAll("div.setup-panel a[href^='#']"));
        const index = links.findIndex((link) => link.getAttribute("href") === href);
        if (index < 0) return;
        links.slice(0, index + 1).forEach((link) => link.classList.remove("disabled"));
        links[index].click();
    }

    // ---- Step tabs ---------------------------------------------------------------------------------
    // Every wizard shows the same step row as the KYC form: icon over title, a chevron between steps, each
    // step underlined (grey upcoming, green done, primary current). Styles: custom/step_tabs.scss.
    // Title: the step panel's data-step-title, else the circle's caption unless it is just "Step N", else the
    // panel's card header without its "1." prefix. Icon: data-step-icon, else picked from the title's words.
    buildStepTabs() {
        const root = this.element;
        if (root.querySelector("[data-step-tabs-static]")) return; // server-rendered tabs (KYC form)
        root.querySelectorAll("nav[data-wizard-step-tabs]").forEach((n) => n.remove());

        const setupPanel = root.querySelector("div.setup-panel");
        const bar = setupPanel?.closest(".stepwizard");
        if (!bar) return;
        const links = Array.from(setupPanel.querySelectorAll(".stepwizard-step a[href^='#']"));
        if (links.length < 2) return;

        const nav = document.createElement("nav");
        nav.setAttribute("data-wizard-step-tabs", "");
        nav.setAttribute("aria-label", "Form steps");
        // Same column as the circles it replaces, so it lines up with the step cards
        const cols = Array.from(bar.classList).filter((c) => /^(col|offset)-/.test(c));
        // With many steps (an open-ended fund's New Fund has ~13) only the current step shows its title
        nav.className = ["step-tabs", "mb-3", ...cols, links.length > 7 ? "step-tabs-compact" : null].filter(Boolean).join(" ");
        const ol = document.createElement("ol");
        ol.className = "list-unstyled d-flex mb-0";
        ol.setAttribute("data-testid", "wizard-step-tabs");

        links.forEach((link, index) => {
            const href = link.getAttribute("href");
            const panel = root.querySelector(href) || document.querySelector(href);
            const title = this.stepTitle(link, panel, index);
            const icon = panel?.dataset.stepIcon || link.dataset.stepIcon || this.stepIcon(title);

            const li = document.createElement("li");
            li.className = "step-tab";
            li.dataset.step = href;
            li.dataset.icon = icon;
            li.title = title;
            const i = document.createElement("i");
            i.className = `ti ${icon}`;
            const label = document.createElement("span");
            label.className = "step-tab-label";
            label.textContent = title;
            li.append(i, label);
            ol.appendChild(li);

            if (index < links.length - 1) {
                const sep = document.createElement("li");
                sep.className = "step-tab-sep";
                sep.setAttribute("aria-hidden", "true");
                sep.setAttribute("role", "presentation");
                sep.innerHTML = '<i class="ti ti-chevron-right"></i>';
                ol.appendChild(sep);
            }
        });

        nav.appendChild(ol);
        bar.classList.add("d-none"); // the circles stay in the page: the step navigation runs through them
        bar.after(nav);
        this.markStepTabs(links[0].getAttribute("href"));
    }

    stepTitle(link, panel, index) {
        if (panel?.dataset.stepTitle) return panel.dataset.stepTitle;
        // A caption that is just a word and a number ("Step 2", or a translated "Step") says nothing
        const caption = link.parentElement?.querySelector("p")?.textContent.replace(/\s+/g, " ").trim();
        if (caption && !/^\D{0,20}\d+$/.test(caption)) return caption;
        const linkTitle = link.getAttribute("title")?.trim();
        if (linkTitle && !/^\D{0,20}\d+$/.test(linkTitle)) return linkTitle;
        const header = panel?.querySelector(".card-header")?.textContent.replace(/\s+/g, " ").trim();
        const fromHeader = header?.replace(/^\d+\.\s*/, "").trim();
        return fromHeader || `Step ${index + 1}`;
    }

    stepIcon(title) {
        const t = title.toLowerCase();
        const rules = [
            [/expect|intro|overview/, "ti-info-circle"],
            [/review|confirm|summary/, "ti-checklist"],
            [/attach|document|upload|file/, "ti-paperclip"],
            [/notif|email|recipient|send/, "ti-mail"],
            [/compose|message/, "ti-message"],
            [/fee/, "ti-receipt"],
            [/amount|price|quantit|unit/, "ti-coins"],
            [/sign/, "ti-writing-sign"],
            [/ratio|percent/, "ti-percentage"],
            [/commit/, "ti-file-certificate"],
            [/kyc|identity/, "ti-id"],
            [/advisor/, "ti-user-star"],
            [/stakeholder|investor/, "ti-users"],
            [/user|personal/, "ti-user"],
            [/kpi|report|chart/, "ti-chart-bar"],
            [/sale|offer|interest/, "ti-arrows-exchange"],
            [/basis|calculat/, "ti-calculator"],
            [/feature|setting|option/, "ti-adjustments"],
            [/detail/, "ti-file-description"],
        ];
        return (rules.find(([re]) => re.test(t)) || [null, "ti-circle-dot"])[1];
    }

    markStepTabs(href) {
        const tabs = Array.from(this.element.querySelectorAll("nav[data-wizard-step-tabs] .step-tab"));
        const current = tabs.findIndex((tab) => tab.dataset.step === href);
        if (current < 0) return;
        tabs.forEach((tab, index) => {
            const state = index < current ? "done" : index === current ? "current" : "todo";
            tab.classList.remove("step-tab-done", "step-tab-current", "step-tab-todo");
            tab.classList.add(`step-tab-${state}`);
            if (state === "current") tab.setAttribute("aria-current", "step");
            else tab.removeAttribute("aria-current");
            tab.querySelector("i").className = `ti ${state === "done" ? "ti-circle-check" : tab.dataset.icon}`;
        });
    }

    // Returns true when the click should not submit (moved to the next step, or invalid).
    // advance = false (a data-wizard-submit-here Save) returns whether the step is valid instead.
    validateSection(elem, validateFields, advance = true) {
        console.log("WizardController: validateSection called", elem);
        $(".wizard_form").enableClientSideValidations();

        let isValid = true;
        var curStep = $(elem).closest(".setup-content"),
            curStepBtn = curStep.attr("id"),
            nextStepWizard = $('div.setup-panel div a[href="#' + curStepBtn + '"]').parent().next().children("a"),
            curInputs = curStep.find("input[type='checkbox'],input[type='file'],input[type='text'],input[type='number'],input[type='date'],select,textarea");

        let investorInput = $(".wizard_form").find("select[id$='_kyc_investor_id']");
        let investorFormGroup = investorInput.closest(".form-group");

        if ($(".wizard_form").attr("data-client-side-validations")) {
            if ($(".wizard_form")[0].ClientSideValidations) {
                isValid = validateFields(curInputs);
            }
        } else {
            console.log("No client side validations");

            // Custom fields still have rules (format, range, length) - check this step's before moving on (KYC-X1)
            if (curStep.length && !checkVisibleCustomFields(curStep[0])) isValid = false;

            if (investorInput.length) {
                // remove old error messages
                investorFormGroup.find(".help-block.error").remove();

                if (!investorInput.val()) {
                    isValid = false;
                    investorFormGroup.addClass("field_with_errors");

                    // inject message like Rails client_side_validations does
                    investorFormGroup.append('<span class="help-block error"><strong>can\'t be blank</strong></span>');

                    $('html, body').animate({ scrollTop: investorInput.offset().top - 140 }, 100);
                } else {
                    investorFormGroup.removeClass("field_with_errors");
                }
            }
        }

        console.log("WizardController: isValid =", isValid);
        if (!advance) {
            // Stay on this step: the submit goes ahead when valid, or the errors show here
            if (!isValid) this.showErrorModal("Please correct the errors on the form before proceeding.");
            return isValid;
        }
        if (isValid) {
            if (nextStepWizard.length) {
                nextStepWizard.removeClass('disabled').trigger('click');
                return true;
            }
            return false;
        } else {
            this.showErrorModal("Please correct the errors on the form before proceeding.");
            return true;
        }
    }

    showErrorModal(message) {
        console.log("WizardController: showErrorModal called", message);
        // Check if modal already exists and is shown
        if ($('#validationErrorModal').hasClass('show')) {
            console.log("WizardController: modal already showing, skipping");
            return;
        }

        // Remove any existing modals to avoid stacking them
        $('#validationErrorModal').remove();

        const modalElement = `
            <div class="modal fade" id="validationErrorModal" tabindex="-1" aria-labelledby="validationErrorModalLabel" aria-hidden="true">
                <div class="modal-dialog">
                    <div class="modal-content">
                        <div class="modal-header">
                            <h5 class="modal-title" id="validationErrorModalLabel">Validation Error</h5>
                            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
                        </div>
                        <div class="modal-body">
                            ${message}
                        </div>
                        <div class="modal-footer">
                            <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Close</button>
                        </div>
                    </div>
                </div>
            </div>
        `;

        $('body').append(modalElement);

        const modal = new bootstrap.Modal(document.getElementById('validationErrorModal'));
        modal.show();
    }


    validateFields(curInputs) {
        let validators = $(".wizard_form")[0].ClientSideValidations.settings.validators;
        let isValid = true;
        // $(".field_with_errors").removeClass("field_with_errors");

        for (var i = 0; i < curInputs.length; i++) {
            // console.log(`Validating: ${$(curInputs[i]).attr("id")}`);
            let input_type = $(curInputs[i]).attr("type");
            let input_id = $(curInputs[i]).attr("id");
            let jq_input_id = `#${input_id}`;

            if (!$(curInputs[i]).hasClass("custom_field") && !$(curInputs[i]).isValid(validators)) {
                console.log(`Not valid: ${input_id} ${input_type}`);
                isValid = false;
            } else if (input_type == "file" || $(curInputs[i]).hasClass("custom_field") || curInputs[i].dataset.localeDateTarget == "display") {
                // Special handling for file inputs created by us using _file.html.erb
                // And for custom fields which are not under client_side_validations perview
                // And for date boxes (LocaleDateFormBuilder): the value goes in a hidden input client_side_validations
                // skips, so a blank required date was only refused by the server on save
                if (!curInputs[i].validity.valid) {
                    console.log(`Not valid: ${input_id} ${input_type}`);
                    isValid = false;
                    $(jq_input_id).closest(".form-group").addClass("field_with_errors");
                    // A custom field also gets its message under it ("Code is not a valid pan"): checkValidity()
                    // fires "invalid", which form_custom_fields_controller turns into the red message (WIZ-X1)
                    if (input_type != "file") curInputs[i].checkValidity();
                    $(jq_input_id).focus();
                    $('html, body').animate({
                        scrollTop: $(jq_input_id).offset().top - 140
                    }, 100);

                } else {
                    $(jq_input_id).closest(".form-group").removeClass("field_with_errors");
                    // Now valid: drop the message and red border an earlier Next left
                    $(jq_input_id).removeClass("is-invalid").closest(".form-group").find(".custom-field-error-message").remove();
                }
            }

        }

        return isValid;
    }


    close(event) {
        console.log("closeForm");
        $(".dynamic_form").remove();
    }
}
