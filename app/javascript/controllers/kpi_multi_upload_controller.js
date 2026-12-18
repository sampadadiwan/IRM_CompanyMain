/**
 * KPI multi-file upload controller — manages the file list, add/remove/reorder
 * for multi-file KPI workbook uploads on the KPI report form (Step 3).
 *
 * Operates in two modes (design.md D7):
 *   - Edit page (persisted report): server-side add/remove/reorder via Turbo Streams
 *   - New page (unpersisted report): client-side file collection in hidden fields;
 *     Documents created on form save (create action reads kpi_file_data[])
 *
 * @see openspec/changes/kpi-multi-file-upload/lld.md#file-map
 * H1–H4 upload/reorder/remove UI; E2 max files; E7 remove last resets; H3 dedup display
 */
import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["fileRow", "addButton", "emptyState", "fileCount", "hiddenFields", "addMoreButton"];
  static values = {
    addUrl: String,         // POST add_kpi_file path (empty on New page)
    removeUrl: String,      // DELETE remove_kpi_file path (empty on New page)
    reorderUrl: String,     // PATCH reorder_kpi_files path (empty on New page)
    validateUrl: String,    // POST validate_upload path
    maxFiles: { type: Number, default: 10 },
    uploadId: String,       // matches the Uppy upload widget's id
    hasExistingKpis: { type: Number, default: 0 }, // KPI count on Edit page — drives the revised-file warning popup (T14)
  };

  connect() {
    // Changed: track client-side files for New page mode (D7)
    this.clientFiles = [];
    this.clientFileCounter = 0;
    this.handleUploadBound = this.handleUpload.bind(this);
    document.addEventListener("upload:complete", this.handleUploadBound);
    this.updateUI();
    this.hookUppyProgress();
    // Prevent any focusable element inside the hidden Uppy container from stealing
    // focus — the blinking cursor appears when Uppy's file input gets focused after
    // the file dialog closes and the browser returns focus to the triggering element.
    this.defocusHiddenInputs();
    // Disable legacy single-file documents_attributes hidden fields — multi-file
    // management uses dedicated add/remove endpoints, not nested attributes on save.
    this.clearUppyResult();
  }

  // Stimulus target lifecycle: called when a fileRow target is added to the DOM
  // (e.g. by a Turbo Stream append from add_kpi_file). Ensures the dropzone/button
  // state stays in sync even when the DOM mutation happens asynchronously.
  fileRowTargetConnected() { this.updateUI(); }
  fileRowTargetDisconnected() { this.updateUI(); }

  disconnect() {
    document.removeEventListener("upload:complete", this.handleUploadBound);
  }

  /**
   * Whether the controller is in client-side mode (New page, no persisted report).
   * @returns {boolean} true when addUrl is empty (report not yet saved)
   */
  get isClientMode() {
    return !this.addUrlValue;
  }

  /**
   * Handles the upload:complete event from the Uppy file upload widget.
   * Routes to server-side or client-side add depending on mode.
   * After handling, clears Uppy's completed file so the input accepts new files.
   * @param {CustomEvent} event - upload:complete event with file data
   */
  handleUpload(event) {
    const { uploadedData, uploadId, file } = event.detail || {};
    // Changed: only filter by uploadId, not by addUrl presence (D7 — New page has no addUrl)
    if (uploadId && this.uploadIdValue && uploadId !== this.uploadIdValue) return;
    if (!uploadedData) return;

    if (this.isClientMode) {
      // Changed: New page — collect file client-side (D7)
      this.addFileClient(uploadedData, file);
      this.removeProcessingRow();
    } else {
      this.addFileServer(uploadedData);
    }

    // Clear Uppy's completed files so the input accepts new selections
    this.resetUppyForNextUpload();
  }

  /**
   * Client-side file add for the New page (D7). Stores the Shrine cache JSON
   * in a hidden field and renders a file row in the DOM without a server call.
   * @param {string} uploadedData - Shrine cached-file JSON from Uppy
   * @param {File} [file] - the raw File object (for filename display)
   */
  addFileClient(uploadedData, file) {
    if (this.clientFiles.length >= this.maxFilesValue) {
      this.showError(`Maximum ${this.maxFilesValue} files allowed.`);
      return;
    }

    this.clientFileCounter += 1;
    const clientId = `new_${this.clientFileCounter}`;
    const position = this.clientFiles.length + 1;

    // Changed: parse Shrine cache JSON for filename fallback
    let filename = file?.name || "Uploaded file";
    try {
      const parsed = JSON.parse(uploadedData);
      if (parsed.metadata?.filename) filename = parsed.metadata.filename;
    } catch (_e) { /* use file.name fallback */ }

    // Changed: store in client-side array for tracking
    this.clientFiles.push({ clientId, uploadedData, filename, position });

    // Changed: add hidden field for form submission (kpi_file_data[])
    this.addHiddenField(clientId, uploadedData);

    // Changed: render file row in DOM (same visual as server-rendered row)
    this.renderClientRow(clientId, position, filename);

    this.updateUI();

    // Changed: clear the Uppy hidden result field so the same file isn't also
    // submitted via documents_attributes (the old single-file path)
    this.clearUppyResult();
  }

  /**
   * Server-side file add for the Edit page (persisted report).
   * POSTs add_kpi_file to create a Document and append a Turbo Stream row.
   * @param {string} uploadedData - Shrine cached-file JSON from Uppy
   */
  async addFileServer(uploadedData) {
    // Warn once per batch when the report already has KPIs — revised values will be staged (T14).
    // _batchConfirmed prevents the confirm dialog from firing for each file in a multi-file upload.
    if (this.hasExistingKpisValue > 0 && !this._batchConfirmed) {
      const confirmed = window.confirm(
        "KPIs will be re-extracted. Where approved KPIs exist, " +
        "a revised value will show up as staged, requiring your approval."
      );
      if (!confirmed) {
        this._batchConfirmed = false;
        this.removeProcessingRow();
        this.resetUppyForNextUpload();
        return;
      }
      this._batchConfirmed = true;
    }

    const body = new FormData();
    body.append("file_data", uploadedData);

    try {
      const response = await this.fetchWithCSRF(this.addUrlValue, "POST", body);
      this.removeProcessingRow();
      if (response.ok) {
        const html = await response.text();
        if (window.Turbo) window.Turbo.renderStreamMessage(html);
        this.updateUI();
        this.markFilesChanged();
      } else {
        const data = await response.json().catch(() => ({}));
        this.showError(data.error || `Upload failed (HTTP ${response.status})`);
      }
    } catch (err) {
      this.removeProcessingRow();
      this.showError(`Upload failed: ${err.message}`);
    }
    this.clearUppyResult();
  }

  /**
   * Removes a file. Routes to client-side or server-side remove depending on mode.
   * @param {Event} event - click event from the remove button with data-document-id
   */
  async remove(event) {
    event.preventDefault();
    const documentId = event.currentTarget.dataset.documentId;
    if (!documentId) return;

    if (this.isClientMode || documentId.startsWith("new_")) {
      // Changed: client-side remove for New page (D7)
      this.removeFileClient(documentId);
    } else {
      await this.removeFileServer(documentId);
    }
  }

  /**
   * Client-side file remove for the New page (D7). Removes the hidden field
   * and DOM row, then renumbers remaining files.
   * @param {string} clientId - the client-generated id (e.g. "new_1")
   */
  removeFileClient(clientId) {
    // Changed: remove from tracking array
    this.clientFiles = this.clientFiles.filter((f) => f.clientId !== clientId);

    // Changed: remove hidden field
    const hiddenField = this.hiddenFieldsTarget?.querySelector(
      `input[data-client-id="${clientId}"]`
    );
    if (hiddenField) hiddenField.remove();

    // Changed: remove DOM row
    const row = document.getElementById(`kpi_file_row_${clientId}`);
    if (row) row.remove();

    // Changed: renumber positions after removal
    this.renumberClientFiles();
    this.updateUI();
  }

  /**
   * Server-side file remove for the Edit page (persisted report).
   * @param {string} documentId - the Document id to remove
   */
  async removeFileServer(documentId) {
    if (!this.removeUrlValue) return;

    // Changed: use & when the URL already has query params (e.g. signed_id for magic-link users)
    const separator = this.removeUrlValue.includes("?") ? "&" : "?";
    const url = `${this.removeUrlValue}${separator}document_id=${documentId}`;
    try {
      const response = await this.fetchWithCSRF(url, "DELETE");
      if (response.ok) {
        const html = await response.text();
        if (window.Turbo) window.Turbo.renderStreamMessage(html);
        this.updateUI();
        this.markFilesChanged();
      } else {
        this.showError("Could not remove the file. Please try again.");
      }
    } catch (err) {
      this.showError(`Remove failed: ${err.message}`);
    }
  }

  /**
   * Moves a file up in the list (decreases position).
   * On Edit page, persists to server; on New page, reorders client-side.
   * @param {Event} event - click event from the move-up button
   */
  moveUp(event) {
    event.preventDefault();
    const row = event.currentTarget.closest("[data-kpi-multi-upload-target='fileRow']");
    if (!row || !row.previousElementSibling) return;
    row.parentNode.insertBefore(row, row.previousElementSibling);

    if (this.isClientMode) {
      this.syncClientOrderFromDOM();
    } else {
      this.persistOrder();
    }
  }

  /**
   * Moves a file down in the list (increases position).
   * On Edit page, persists to server; on New page, reorders client-side.
   * @param {Event} event - click event from the move-down button
   */
  moveDown(event) {
    event.preventDefault();
    const row = event.currentTarget.closest("[data-kpi-multi-upload-target='fileRow']");
    if (!row || !row.nextElementSibling) return;
    row.parentNode.insertBefore(row.nextElementSibling, row);

    if (this.isClientMode) {
      this.syncClientOrderFromDOM();
    } else {
      this.persistOrder();
    }
  }

  /**
   * Syncs the client-side file array and hidden fields to match the current DOM order.
   * Called after moveUp/moveDown on the New page (D7).
   */
  syncClientOrderFromDOM() {
    const rows = this.fileRowTargets;
    const reordered = [];

    rows.forEach((row, index) => {
      const docId = row.dataset.documentId;
      const entry = this.clientFiles.find((f) => f.clientId === docId);
      if (entry) {
        entry.position = index + 1;
        reordered.push(entry);
      }
    });

    this.clientFiles = reordered;
    // Changed: rebuild hidden fields in new order so kpi_file_data[] array matches positions
    this.rebuildHiddenFields();
    this.renumberPositionBadges();
  }

  /**
   * Sends the current file order to the server via PATCH reorder_kpi_files.
   * Edit page only — reads document ids from the DOM in their current visual order.
   */
  async persistOrder() {
    if (!this.reorderUrlValue) return;

    const documentIds = this.fileRowTargets.map(
      (row) => row.dataset.documentId
    );

    const body = new FormData();
    documentIds.forEach((id) => body.append("document_ids[]", id));

    try {
      const response = await this.fetchWithCSRF(this.reorderUrlValue, "PATCH", body);
      if (response.ok) {
        const html = await response.text();
        if (window.Turbo) window.Turbo.renderStreamMessage(html);
        this.markFilesChanged();
      }
    } catch (err) {
      this.showError(`Reorder failed: ${err.message}`);
    }
  }

  /**
   * Triggers validate_all to re-check all files. Called after adding a file
   * or manually via the "Re-check all" button.
   */
  async validateAll() {
    if (!this.validateUrlValue) return;

    const body = new FormData();
    body.append("validate_all", "true");

    try {
      const response = await this.fetchWithCSRF(this.validateUrlValue, "POST", body);
      if (response.ok) {
        const html = await response.text();
        if (window.Turbo) window.Turbo.renderStreamMessage(html);
      }
    } catch (err) {
      console.error("Validate all failed:", err);
    }
  }

  // --- Private helpers: client-side file management (D7) ---

  /**
   * Adds a hidden input for a client-side file so it's submitted with the form.
   * @param {string} clientId - client-generated id for removal tracking
   * @param {string} uploadedData - Shrine cache JSON string
   */
  addHiddenField(clientId, uploadedData) {
    if (!this.hasHiddenFieldsTarget) return;
    const input = document.createElement("input");
    input.type = "hidden";
    input.name = "kpi_file_data[]";
    input.value = uploadedData;
    input.dataset.clientId = clientId;
    this.hiddenFieldsTarget.appendChild(input);
  }

  /**
   * Rebuilds all hidden fields from the clientFiles array in current order.
   * Called after reorder so the kpi_file_data[] array matches visual positions.
   */
  rebuildHiddenFields() {
    if (!this.hasHiddenFieldsTarget) return;
    this.hiddenFieldsTarget.innerHTML = "";
    this.clientFiles.forEach((entry) => {
      this.addHiddenField(entry.clientId, entry.uploadedData);
    });
  }

  /**
   * Renders a client-side file row in the file list DOM (New page only).
   * Mirrors the server-rendered _kpi_file_row.html.erb layout.
   * @param {string} clientId - client-generated id
   * @param {number} position - 1-based position in the file list
   * @param {string} filename - display filename (escaped via textContent)
   */
  renderClientRow(clientId, position, filename) {
    const list = document.getElementById("kpi_file_list");
    if (!list) return;

    const row = document.createElement("div");
    row.id = `kpi_file_row_${clientId}`;
    row.className = "list-group-item d-flex align-items-center justify-content-between gap-2";
    row.dataset.kpiMultiUploadTarget = "fileRow";
    row.dataset.documentId = clientId;

    // Changed: build inner HTML with textContent for filename to prevent XSS
    const infoDiv = document.createElement("div");
    infoDiv.className = "d-flex align-items-center gap-2 flex-grow-1 min-w-0";

    const badge = document.createElement("span");
    badge.className = "badge bg-light text-dark border flex-shrink-0";
    badge.textContent = position;

    const icon = document.createElement("i");
    icon.className = "ti ti-file-spreadsheet text-success flex-shrink-0";

    const nameSpan = document.createElement("span");
    nameSpan.className = "text-truncate";
    nameSpan.title = filename;
    nameSpan.textContent = filename;

    infoDiv.appendChild(badge);
    infoDiv.appendChild(icon);
    infoDiv.appendChild(nameSpan);

    // Changed: action buttons — same layout as _kpi_file_row.html.erb
    const actionsDiv = document.createElement("div");
    actionsDiv.className = "d-flex align-items-center gap-1 flex-shrink-0";

    actionsDiv.appendChild(this.createActionButton("Move up — files lower in the list take precedence for duplicate KPIs", "ti-arrow-up", "kpi-multi-upload#moveUp", clientId, "btn-outline-secondary"));
    actionsDiv.appendChild(this.createActionButton("Move down — files lower in the list take precedence for duplicate KPIs", "ti-arrow-down", "kpi-multi-upload#moveDown", clientId, "btn-outline-secondary"));
    actionsDiv.appendChild(this.createActionButton("Remove file", "ti-trash", "kpi-multi-upload#remove", clientId, "btn-outline-secondary"));

    row.appendChild(infoDiv);
    row.appendChild(actionsDiv);
    list.appendChild(row);
  }

  /**
   * Creates an action button element for a file row.
   * @param {string} title - button title/tooltip
   * @param {string} iconClass - Tabler icon class (e.g. "ti-arrow-up")
   * @param {string} action - Stimulus action string
   * @param {string} documentId - document id for the data attribute
   * @param {string} btnClass - Bootstrap button variant class
   * @returns {HTMLButtonElement}
   */
  createActionButton(title, iconClass, action, documentId, btnClass) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = `btn btn-sm ${btnClass}`;
    btn.title = title;
    btn.dataset.bsToggle = "tooltip";
    btn.dataset.bsPlacement = "top";
    btn.dataset.action = action;
    btn.dataset.documentId = documentId;
    const icon = document.createElement("i");
    icon.className = `ti ${iconClass}`;
    btn.appendChild(icon);
    return btn;
  }

  /**
   * Renumbers client-side files and updates position badges + hidden field order.
   * Called after a remove to keep positions contiguous.
   */
  renumberClientFiles() {
    this.clientFiles.forEach((entry, index) => {
      entry.position = index + 1;
    });
    this.rebuildHiddenFields();
    this.renumberPositionBadges();
  }

  /**
   * Updates the position badge text in each visible file row to match current order.
   */
  renumberPositionBadges() {
    this.fileRowTargets.forEach((row, index) => {
      const badge = row.querySelector(".badge");
      if (badge) badge.textContent = index + 1;
    });
  }

  /**
   * Marks all focusable elements inside the hidden Uppy container as non-focusable
   * so the browser cannot park the cursor there after the file dialog closes.
   */
  defocusHiddenInputs() {
    if (!this.hasAddButtonTarget) return;
    this.addButtonTarget.querySelectorAll("input, button, a, select, textarea").forEach((el) => {
      el.setAttribute("tabindex", "-1");
    });
  }

  /**
   * Clears Uppy's completed files and resets the FileInput so new files can be
   * selected immediately — including re-uploading the same filename.
   */
  resetUppyForNextUpload() {
    // Reset the batch-confirm flag after a 2s debounce — allows all files in the
    // current Uppy batch to share one confirm dialog before the flag clears.
    clearTimeout(this._batchResetTimer);
    this._batchResetTimer = setTimeout(() => { this._batchConfirmed = false; }, 2000);
    if (!this.hasAddButtonTarget) return;
    const singleUploadEl = this.addButtonTarget.querySelector("[data-controller='single-upload']");
    const uppyCtrl = singleUploadEl && this.application.getControllerForElementAndIdentifier(singleUploadEl, "single-upload");
    if (uppyCtrl?.uppy) {
      const files = uppyCtrl.uppy.getFiles();
      files.forEach((f) => {
        if (f.progress?.uploadComplete) {
          uppyCtrl.uppy.removeFile(f.id);
        }
      });
    }
    // Also clear the native file input value so the browser fires change on re-select
    this.addButtonTarget.querySelectorAll("input[type='file']").forEach((input) => {
      input.value = "";
      input.blur();
    });
    // Blur any Uppy-created inputs and re-mark them non-focusable
    this.addButtonTarget.querySelectorAll("input, button").forEach((el) => el.blur());
    this.defocusHiddenInputs();
    // Final safety: blur whatever the browser focused after a short delay
    setTimeout(() => {
      if (document.activeElement && this.element.contains(document.activeElement)) {
        document.activeElement.blur();
      }
    }, 50);
  }

  /**
   * Sets the files_changed hidden field so the update action knows to auto-trigger
   * KPI re-extraction on save (T11).
   */
  markFilesChanged() {
    const field = document.querySelector('input[name="kpi_report[files_changed]"]');
    if (field) field.value = "true";
  }

  /**
   * Disables the old single-file documents_attributes hidden fields so they don't
   * conflict with multi-file management via add/remove endpoints on form submit.
   * Clears the Uppy result field and disables all nested-attribute inputs in the
   * Uppy container (name, id, orignal, user_id, etc.).
   */
  clearUppyResult() {
    const uppyContainer = document.getElementById(`custom_file_kp_is`);
    if (!uppyContainer) return;
    uppyContainer.querySelectorAll("input[name*='documents_attributes']").forEach((input) => {
      input.disabled = true;
      input.value = "";
    });
  }

  // --- Shared UI helpers ---

  /**
   * Hooks into the Uppy instance to show a processing row when a file is picked.
   * Retries briefly since the single-upload controller may initialize after us.
   */
  hookUppyProgress() {
    const tryHook = (attempts = 0) => {
      if (!this.hasAddButtonTarget) return;
      const singleUploadEl = this.addButtonTarget.querySelector("[data-controller='single-upload']");
      const uppyCtrl = singleUploadEl && this.application.getControllerForElementAndIdentifier(singleUploadEl, "single-upload");
      if (uppyCtrl?.uppy) {
        uppyCtrl.uppy.on("file-added", (file) => {
          this.showProcessingRow(file.name || "Uploading...");
        });
        uppyCtrl.uppy.on("upload-error", () => {
          this.removeProcessingRow();
        });
      } else if (attempts < 10) {
        setTimeout(() => tryHook(attempts + 1), 200);
      }
    };
    tryHook();
  }

  /**
   * Shows a processing placeholder row in the file list while a file is being added.
   * @param {string} filename - display filename for the placeholder
   */
  showProcessingRow(filename) {
    const list = document.getElementById("kpi_file_list");
    if (!list) return;

    // Remove any existing processing row (multi-file: update filename to latest)
    const existing = document.getElementById("kpi_file_processing_row");
    if (existing) existing.remove();

    // Hide dropzone if visible
    if (this.hasEmptyStateTarget) {
      this.emptyStateTarget.classList.add("d-none");
    }

    const row = document.createElement("div");
    row.id = "kpi_file_processing_row";
    row.className = "list-group-item d-flex align-items-center gap-2 text-muted";
    row.innerHTML = `
      <div class="spinner-border spinner-border-sm text-primary" role="status">
        <span class="visually-hidden">Processing...</span>
      </div>
      <i class="ti ti-file-spreadsheet text-success flex-shrink-0"></i>
      <span class="text-truncate">${this.escapeHTML(filename)}</span>
      <span class="text-muted small ms-auto">Processing...</span>
    `;
    list.appendChild(row);
  }

  /**
   * Removes the processing placeholder row after the file has been added.
   */
  removeProcessingRow() {
    const row = document.getElementById("kpi_file_processing_row");
    if (row) {
      row.remove();
      this.updateUI();
    }
  }

  /**
   * Triggers the hidden Uppy file input, allowing the user to select files.
   * Called by the dropzone click and the "Add More Files" button.
   * Temporarily makes the hidden widget interactive so the click reaches the input.
   */
  triggerUpload(event) {
    if (event) event.preventDefault();
    if (!this.hasAddButtonTarget) return;

    // Blur the trigger element immediately to prevent a lingering blinking cursor
    if (event?.currentTarget) event.currentTarget.blur();
    document.activeElement?.blur();

    // The single-upload controller hides the native <input type="file"> with d-none
    // and Uppy's FileInput plugin creates its own input inside .uppy-FileInput-container.
    // We click Uppy's input — it's the only functional one.
    const uppyInput = this.addButtonTarget.querySelector(".uppy-FileInput-input");
    if (uppyInput) {
      uppyInput.click();
      // After file dialog closes, browser may refocus the trigger — blur it again
      setTimeout(() => document.activeElement?.blur(), 100);
      return;
    }

    // Fallback: if Uppy hasn't initialized yet, click the native input directly.
    // Temporarily remove d-none so the click opens the file dialog.
    const nativeInput = this.addButtonTarget.querySelector("input[type='file']");
    if (nativeInput) {
      const wasHidden = nativeInput.classList.contains("d-none");
      if (wasHidden) nativeInput.classList.remove("d-none");
      nativeInput.click();
      if (wasHidden) nativeInput.classList.add("d-none");
      setTimeout(() => document.activeElement?.blur(), 100);
    }
  }

  /**
   * Prevents the browser's default file-open behavior on dragover so the
   * dropzone can receive the file.
   */
  dragOver(event) {
    event.preventDefault();
    event.stopPropagation();
  }

  /**
   * Highlights the dropzone on drag enter.
   */
  dragEnter(event) {
    event.preventDefault();
    event.stopPropagation();
    event.currentTarget.style.opacity = "0.7";
  }

  /**
   * Removes the highlight when dragging leaves the dropzone.
   */
  dragLeave(event) {
    event.preventDefault();
    event.stopPropagation();
    event.currentTarget.style.opacity = "";
  }

  /**
   * Handles files dropped onto the dropzone — feeds them into the Uppy instance
   * on the single-upload controller so they go through the same upload pipeline.
   */
  drop(event) {
    event.preventDefault();
    event.stopPropagation();
    event.currentTarget.style.opacity = "";

    const files = event.dataTransfer?.files;
    if (!files || files.length === 0) return;

    // Find the Uppy instance inside the hidden upload widget
    if (!this.hasAddButtonTarget) return;
    const singleUploadEl = this.addButtonTarget.querySelector("[data-controller='single-upload']");
    const uppyController = singleUploadEl && this.application.getControllerForElementAndIdentifier(singleUploadEl, "single-upload");

    if (!uppyController?.uppy) return;

    Array.from(files).forEach(file => {
      try {
        uppyController.uppy.addFile({
          name: file.name,
          type: file.type,
          data: file,
          source: "Local",
          isRemote: false,
        });
      } catch (err) {
        if (!err.message?.includes("already been added")) {
          this.showError(`Could not add ${file.name}: ${err.message}`);
        }
      }
    });
  }

  /**
   * Updates the UI state: hides/shows the dropzone, "Add More Files" button,
   * hidden upload widget, and file count indicator.
   */
  updateUI() {
    const count = this.fileRowTargets.length;
    const atMax = count >= this.maxFilesValue;

    // Hidden Uppy widget — hide at max files
    if (this.hasAddButtonTarget) {
      this.addButtonTarget.classList.toggle("d-none", atMax);
    }

    // Dropzone — show when no files, hide when files exist
    if (this.hasEmptyStateTarget) {
      this.emptyStateTarget.classList.toggle("d-none", count > 0);
    }

    // "Add More Files" button — show when files exist and not at max
    if (this.hasAddMoreButtonTarget) {
      this.addMoreButtonTarget.classList.toggle("d-none", count === 0 || atMax);
    }

    // File count indicator
    if (this.hasFileCountTarget) {
      this.fileCountTarget.textContent = count > 0
        ? `${count} file${count !== 1 ? "s" : ""} attached`
        : "";
    }

    // Remove lingering focus from any element in this controller to prevent a blinking cursor
    if (document.activeElement && this.element.contains(document.activeElement)) {
      document.activeElement.blur();
    }
  }

  /**
   * Shows an error message in the validation panel area.
   * @param {string} message - error message to display
   */
  showError(message) {
    const panel = document.getElementById("kpi_validation_panel");
    if (!panel) return;
    panel.innerHTML = `<div class="alert alert-danger mb-0 mt-2">${this.escapeHTML(message)}</div>`;
  }

  /**
   * Escapes HTML to prevent XSS when rendering error messages.
   * @param {string} str - string to escape
   * @returns {string} escaped string
   */
  escapeHTML(str) {
    const div = document.createElement("div");
    div.textContent = str;
    return div.innerHTML;
  }

  /**
   * Fetches a URL with CSRF token and Turbo Stream accept header.
   * @param {string} url - request URL
   * @param {string} method - HTTP method
   * @param {FormData} [body] - optional request body
   * @returns {Promise<Response>}
   */
  async fetchWithCSRF(url, method, body = null) {
    const headers = {
      Accept: "text/vnd.turbo-stream.html",
      "X-CSRF-Token":
        document.querySelector('meta[name="csrf-token"]')?.content || "",
    };

    return fetch(url, { method, headers, body, credentials: "same-origin" });
  }
}
