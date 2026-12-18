import { Controller } from "@hotwired/stimulus"

export default class extends Controller {

  connect() {
    console.log("DocForm controller loaded");
    this.onOrignalChange();
    this.onPdfOptChange();
    this.checkOtherName();
    this.showSignature();
    this.toggleReminderPeriod();
    // Folder is a select2 and tags are free text: both can change which append lists apply (appendListsApply).
    // select2 fires jQuery's change, not a native event a data-action would hear.
    $("#document_folder_id").on("change.docform", () => this.showSignature());
    $("#document_tag_list").on("input.docform", () => this.showSignature());
  }

  disconnect() {
    $("#document_folder_id").off("change.docform");
    $("#document_tag_list").off("input.docform");
  }

  // The "Document For" tag decides which tokens a template's document_name_pattern can use, so re-render
  // the Template section's naming panel (DocumentsController#name_pattern_help) for the tag just picked,
  // carrying the pattern typed so far. Remembered across a tag whose panel has no input (evergreen /
  // secondaries), so switching back does not lose it.
  async ownerTagChanged(event) {
    this.showSignature(); // the tag decides which append lists apply, whether or not there is a naming panel
    const panel = document.getElementById("document_name_pattern_help");
    if (!panel) return;

    const input = document.getElementById("document_properties_document_name_pattern");
    if (input) this.namePattern = input.value;
    const params = new URLSearchParams({
      owner_tag: event.target.value,
      owner_type: document.getElementById("document_owner_type")?.value || "",
      pattern: this.namePattern || ""
    });
    const response = await fetch(`/documents/name_pattern_help?${params}`, { headers: { Accept: "text/html" } });
    if (!response.ok) return;

    panel.outerHTML = await response.text();
    this.showSignature(); // the new panel follows the Template toggle like the one it replaced
  }

  onOrignalChange(event) {
    console.log("onOrignalChange");
    if($("#document_orignal").is(':checked')) {
        $('.pdfopts input:checkbox').removeAttr('checked');
        $(".pdfopts").hide();
    }
    else  {
        $(".pdfopts").show();
    }
  }

  onPdfOptChange(event) {
    console.log("onPdfOptChange");
    if($("#document_download").is(':checked') || $("#document_printing").is(':checked')) {
        $('.nonpdf input:checkbox').removeAttr('checked');
        $(".nonpdf").hide();
    }
    else  {
        $(".nonpdf").show();
    }
  }

  checkOtherName(event) {

    if($("#doc_name_select").length > 0) {
      let selected = $("#doc_name_select").val();
      console.log(`other_name = ${$("#other_name").val().length}`);

      if (selected == "Other" || $("#other_name").val().length > 0) {
        $("#doc_name_select").remove();
        $("#other_name").prop("disabled", "")
        $("#other_name").show();
      } else {
        $("#other_name").hide();
      }
    }
  }

  toggleReminderPeriod(event) {
    if($("#document_esign_email_reminders").length > 0 && !$("#document_esign_email_reminders").is(':checked')) {
      $("#esign_reminder_period_div").hide();
    } else {
      $("#esign_reminder_period_div").show();
    }
  }

  showSignature() {
    console.log("showSignature");
    console.log($("#document_template").val());
    if($("#document_template").is(':checked')) {
      $("#esign_section").show();
      $("#add_signature_btn").show();
      $("#sign_display_on_page").show();
      $("#add_stamp_paper_btn").show();
      $("#stamp_papers").show();
      $("#e_signatures").show();
      const lists = this.appendListsApply();
      $("#template_docs_to_append_div").toggle(lists.kyc);
      $("#template_commitment_docs_div").toggle(lists.commitment);
      $("#append_docs_help").toggle(lists.kyc || lists.commitment);
      // The help's :Tag card is about the commitment list only
      $("#append_docs_help_tag_rule").toggle(lists.commitment);
      $("#require_kyc_verified_div").show();
      $("#document_name_pattern_help").show();
    } else {
      // The whole eSignatures card, not just its fields, so no empty card header is left behind
      $("#esign_section").hide();
      $("#add_signature_btn").hide();
      $("#sign_display_on_page").hide();
      $("#add_stamp_paper_btn").hide();
      $("#stamp_papers").hide();
      $("#e_signatures").hide();
      $("#template_docs_to_append_div").hide();
      $("#template_commitment_docs_div").hide();
      $("#append_docs_help").hide();
      $("#require_kyc_verified_div").hide();
      $("#document_name_pattern_help").hide();
    }
  }

  // Which append lists generation from this template actually reads, so a call notice or other template
  // does not offer lists that are silently ignored. Mirrors the callers of AppendDocumentPicker:
  //   - Append commitment documents: CapitalCommitmentDocGenerator only - "Commitment Template".
  //   - Append KYC documents: the commitment generator too, plus KycDocGenerator, which generates
  //     templates from the "KYC Templates" folder (investor_kycs#generate_docs), a KYC's own templates,
  //     and SOA / investor statement templates run for an Investing Entity (Document#is_soa_template?).
  // A list that already holds a value always shows, so nothing in effect is hidden from view or edit.
  appendListsApply() {
    // A document with no owner (a firm folder) has no "Document For" select: use its saved tag
    const tagSelect = $("#document_owner_tag");
    const tag = ((tagSelect.length ? tagSelect.val() : $("#append_docs_help").data("ownerTag")) || "").trim();
    const tags = $("#document_tag_list").val() || "";
    const folderPath = $("#document_folder_id option:selected").text() || "";
    const filled = (id) => ($(id).val() || "").trim() !== "";

    // A commitment's own template stands in for the fund's one of the same name, often untagged
    const commitment = tag === "Commitment Template" || $("#document_owner_type").val() === "CapitalCommitment";
    const statement = /\b(soa|investor statement)\b/i.test(`${tag} ${tags}`);
    const kycTemplate = folderPath.split("/").map((p) => p.trim()).includes("KYC Templates") ||
                        $("#document_owner_type").val() === "InvestorKyc";

    return {
      kyc: commitment || statement || kycTemplate || filled("#document_template_docs_to_append"),
      commitment: commitment || filled("#document_template_commitment_docs_to_append")
    };
  }
}
