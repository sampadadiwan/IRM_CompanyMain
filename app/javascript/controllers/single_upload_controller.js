// Stimulus controller for single-file upload fields using Uppy.
// Manages the Uppy lifecycle, displays upload feedback (filename, size, badge),
// handles file removal, and enforces one-file-per-field.
import { Controller } from "@hotwired/stimulus"
import { uppyInstance, uploadedFileData } from 'custom/uppy'
const { FileInput } = Uppy
const { Informer } = Uppy
const { StatusBar } = Uppy
const { ThumbnailGenerator } = Uppy


export default class extends Controller {
  static targets = [ 'input', 'result', 'preview', 'fileInfo', 'fileName', 'fileSize', 'destroyFlag', 'messages' ]
  // one-file: the picker takes a single file, and choosing again replaces it (the Quick add popup)
  static values = { types: Array, server: String, oneFile: Boolean }

  connect() {
    this.inputTarget.classList.add('d-none');
    this.previewTarget.classList.add('d-none');
    // Store whether field was originally required — needed to restore after removal
    this.originalRequired = this.inputTarget.hasAttribute('required');
    this.uppy = this.createUppy();
  }

  disconnect() {
    this.uppy.close()
  }

  createUppy() {
    const instance = uppyInstance({
        id: this.inputTarget.id,
        types: this.typesValue,
        server: this.serverValue,
      })
    // Before FileInput is drawn: it reads the limit to decide whether its dialog takes several files
    if (this.oneFileValue) {
      instance.setOptions({ restrictions: { allowedFileTypes: this.typesValue, maxNumberOfFiles: 1 } })
    }

    const uppy = instance
      .use(FileInput, {
        target: this.inputTarget.parentNode,
        locale: { strings: { chooseFiles: 'Choose file' } },
      })
      .use(Informer, {
        // Full-width messages div where the partial has one (form_custom_fields/_file), else next to the input
        target: this.hasMessagesTarget ? this.messagesTarget : this.inputTarget.parentNode,
      })
      .use(StatusBar, {
        target: `.${this.inputTarget.id}_progress`,
        hideUploadButton: false,
        // The file info row already shows a tick, so "Complete" would only repeat it. Forms without that row
        // (layouts/_single_upload) keep it: it is their only sign that the upload worked.
        hideAfterFinish: this.hasFileInfoTarget,
      })
      .use(ThumbnailGenerator, {
        thumbnailWidth: 600,
      })

    // For a form that must not be saved half-way through an upload (the Quick add popup)
    uppy.on('upload', () => this.dispatchUpload("upload:start"))
    uppy.on('upload-error', () => this.dispatchUpload("upload:failed"))
    // The ✕ on the progress bar: neither a success nor an error follows
    uppy.on('cancel-all', () => this.dispatchUpload("upload:failed"))
    // Forget the finished file, else the limit of one would refuse its replacement. After Uppy's own
    // end-of-upload bookkeeping, hence the timeout
    if (this.oneFileValue) {
      uppy.on('complete', () => setTimeout(() => uppy.getFiles().forEach(file => uppy.removeFile(file.id))))
    }

    uppy.on('upload-success', (file, response) => {
      // Set hidden field value to the uploaded file data so that it's submitted with the form
      this.resultTarget.value = uploadedFileData(file, response, this.serverValue)
      // Remove the required attribute from the input file field to allow the form to submit
      $(this.inputTarget).removeAttr('required');

      this.element.dispatchEvent(new CustomEvent("upload:complete", {
        bubbles: true,
        detail: {
          file: file.data,
          uploadId: this.element.id,
          uploadedData: this.resultTarget.value
        }
      }));

      // Show filename and size in the file info bar
      if (this.hasFileInfoTarget) {
        this.fileNameTarget.textContent = file.name;
        this.fileNameTarget.title = file.name; // the full name on hover, when the row truncates it
        this.fileSizeTarget.textContent = this._formatSize(file.size);
        this.fileInfoTarget.classList.remove('d-none');
      }

      // Always hide raw image preview — show filename instead
      this.previewTarget.classList.add('d-none');

      // Clear destroy flag if re-uploading after a remove on an edit form
      if (this.hasDestroyFlagTarget) {
        this.destroyFlagTarget.value = '';
      }
    })

    uppy.on('thumbnail:generated', (file, preview) => {
      // Intentionally not showing thumbnail — document uploads show filename only
    })

    return uppy
  }

  dispatchUpload(name) {
    this.element.dispatchEvent(new CustomEvent(name, { bubbles: true }))
  }

  // Called when user clicks the delete icon — clears the uploaded file and resets field state
  removeFile(event) {
    event.preventDefault();
    this.uppy.cancelAll();
    this.resultTarget.value = '';

    if (this.hasFileInfoTarget) {
      this.fileInfoTarget.classList.add('d-none');
    }
    this.previewTarget.classList.add('d-none');

    // Set _destroy flag if removing an already-persisted document
    if (this.hasDestroyFlagTarget && this.destroyFlagTarget.dataset.documentId) {
      this.destroyFlagTarget.value = '1';
    }

    // Restore required attribute if field was originally required
    if (this.originalRequired) {
      this.inputTarget.setAttribute('required', 'required');
    }
  }

  // Format bytes into human-readable size (e.g. 245.3 KB)
  _formatSize(bytes) {
    if (!bytes) return '';
    if (bytes < 1024) return bytes + ' B';
    if (bytes < 1048576) return (bytes / 1024).toFixed(1) + ' KB';
    return (bytes / 1048576).toFixed(1) + ' MB';
  }
}
