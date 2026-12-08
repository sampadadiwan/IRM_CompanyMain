import { Controller } from "@hotwired/stimulus"
const { Dashboard, GoogleDrive, Dropbox } = Uppy

import { uppyInstance, uploadedFileData } from 'custom/uppy'

export default class extends Controller {
  static targets = [ 'input' ]
  static values = { types: Array, server: String, dropHere: String, ownerTag: String, parentModel: String }
  file_count = 0

  connect() {
    this.uppy = this.createUppy();
    console.log(`Uppy created ${this.parentModelValue}`);
    console.log(this.uppy);
    if(this.ownerTagValue == 'Seller') {
      // Hack to avoid seller docs overwriting buyer docs
      this.file_count = 100;
    }
  }

  disconnect() {
    this.uppy.close()
    // A Turbo cache restore reconnects this same element: drop the click handler and the
    // list-card class so the next connect starts from a clean, empty drop zone
    this.element.removeEventListener('click', this.zoneClickHandler)
    this.element.classList.remove('has-files')
  }

  // Height of the empty drop zone, and the most the file list grows to before it scrolls
  static EMPTY_HEIGHT = 170
  static MAX_HEIGHT = 360
  // Uppy switches from its file list to a thumbnail grid above this width (its `uppy-size--md`)
  static LIST_MAX_WIDTH = 576

  createUppy() {
    const uppy = uppyInstance({
        id: this.inputTarget.id,
        types: this.typesValue,
        server: this.serverValue,
      })
      .use(Dashboard, {
        target: this.inputTarget.parentNode,
        inline: true,
        height: this.constructor.EMPTY_HEIGHT,
        replaceTargetContent: true,
        proudlyDisplayPoweredByUppy: false,
        note: 'You can add several files at once',
        locale: {
          strings: {
            dropPasteFiles : `Drop ${this.dropHereValue} here, or %{browseFiles}`,
            // Shown while files are dragged over the zone
            dropHint: 'Release to upload',
          },
        },
      })
      // .use(GoogleDrive, { target: Dashboard, companionUrl: 'https://companion.uppy.io' })
      // .use(Dropbox, { target: Dashboard, companionUrl: 'https://companion.uppy.io' })

    this.keepListLayout(uppy)
    this.makeZoneClickable()

    // Grow the Dashboard with the file list, and mark the wrapper so the CSS can tell
    // the empty drop zone from the list card
    uppy.on('files-added', () => this.fitToFiles(uppy))
    uppy.on('file-removed', () => this.fitToFiles(uppy))

    uppy.on('upload-success', (file, response) => {

      const hiddenField = document.createElement('input')
      hiddenField.type = 'hidden'
      this.file_count += 1
      hiddenField.name = `${this.parentModelValue}[documents_attributes][${this.file_count}][file]`
      hiddenField.value = uploadedFileData(file, response, this.serverValue)
      this.element.appendChild(hiddenField)

      const hiddenFieldName = document.createElement('input')
      hiddenFieldName.type = 'hidden'
      hiddenFieldName.name = `${this.parentModelValue}[documents_attributes][${this.file_count}][name]`
      hiddenFieldName.value = file.name
      this.element.appendChild(hiddenFieldName)

      const hiddenFieldOwnerTag = document.createElement('input')
      hiddenFieldOwnerTag.type = 'hidden'
      hiddenFieldOwnerTag.name = `${this.parentModelValue}[documents_attributes][${this.file_count}][owner_tag]`
      hiddenFieldOwnerTag.value = this.ownerTagValue
      this.element.appendChild(hiddenFieldOwnerTag)

    })

    return uppy
  }

  // Uppy picks its file layout from the width it measures: above 576px it shows a grid of
  // thumbnails (3–5 per row). Cap the width it records so it always renders its one-file-per-row
  // list (name, size, progress). The Dashboard itself still fills the form's width.
  keepListLayout(uppy) {
    const dashboard = uppy.getPlugin('Dashboard')
    const setPluginState = dashboard.setPluginState.bind(dashboard)
    const maxWidth = this.constructor.LIST_MAX_WIDTH

    dashboard.setPluginState = (update) => {
      // Only the resize observer sends containerWidth; pass every other update through untouched
      if (update && update.containerWidth > maxWidth) {
        update = { ...update, containerWidth: maxWidth }
      }
      return setPluginState(update)
    }
  }

  // Uppy only opens the file picker from the "browse files" link; let a click anywhere on the
  // empty drop zone do the same
  makeZoneClickable() {
    // Kept on the instance so disconnect() can remove it
    this.zoneClickHandler = (event) => {
      const zone = event.target.closest('.uppy-Dashboard-AddFiles')
      // Leave clicks on Uppy's own buttons (browse, add more) to Uppy
      if (!zone || event.target.closest('button')) return

      zone.querySelector('.uppy-Dashboard-browse')?.click()
    }
    this.element.addEventListener('click', this.zoneClickHandler)
  }

  // Resize the Dashboard to its contents: the compact drop zone when empty, otherwise
  // the header bar + status bar (~92px) + one ~62px row per file, capped so long lists scroll
  fitToFiles(uppy) {
    const count = uppy.getFiles().length
    const { EMPTY_HEIGHT, MAX_HEIGHT } = this.constructor
    const height = count === 0 ? EMPTY_HEIGHT : Math.min(92 + 62 * count, MAX_HEIGHT)

    uppy.getPlugin('Dashboard').setOptions({ height })
    this.element.classList.toggle('has-files', count > 0)
  }
}
