import { Controller } from "@hotwired/stimulus"

// Size and alignment buttons for a pasted image in the custom notification body editor.
// Trix keeps both as attributes of the image's attachment and saves them as JSON in the figure's
// data-trix-attachment, so they survive save and reload. Trix writes width/height onto the <img>
// itself; "align" is ours - CustomNotification#body_html turns it into an aligned wrapper in the email.
//
// Trix draws nothing for "align", and doesn't even refresh the figure's data-trix-attachment in the
// editor after a change, so the editor shows alignment through a <style> this controller keeps: one
// rule per aligned image, keyed by the data-trix-id Trix puts on its figure. Changing the figures
// themselves would look like typing to Trix's mutation observer.
//
// Wired on the body's <trix-editor> in custom_notifications/_form.html.erb.

// Widths in px. 580 is the email layout's content width, so "Fit" fills it (and Outlook, which
// ignores max-width, never shows an image wider than the email)
const SIZES = [["S", 150], ["M", 300], ["L", 450], ["Fit", 580]]
const ALIGNMENTS = [["left", "Left"], ["center", "Centre"], ["right", "Right"]]
const MARGINS = { left: "margin-right: auto;", center: "margin-left: auto; margin-right: auto;", right: "margin-left: auto;" }
const EDITOR = "trix-editor.custom-notification-body"
// Trix's attachment toolbar sits on the image's top border with see-through buttons, so the border
// would run through ours: give each group a solid "pill", styled like Trix's own remove button
const BUTTON_STYLE = `
  ${EDITOR} .attachment__toolbar .trix-button-row { display: inline-flex; align-items: center; gap: 0.4em; }
  ${EDITOR} .notification-image-tools {
    height: 1.8em; overflow: hidden; background: #fff; border: 1px solid #ccc; border-radius: 0.9em;
    box-shadow: 1px 1px 6px rgba(0, 0, 0, 0.25);
  }
  ${EDITOR} .notification-image-tools__button {
    display: flex; align-items: center; height: 100%; width: auto; padding: 0 0.7em; font-size: 0.75rem; color: #444;
  }`

export default class extends Controller {
  connect() {
    this.style = document.createElement("style")
    document.head.append(this.style)
    this.showAlignment()
  }

  disconnect() {
    this.style.remove()
  }

  // trix-initialize / trix-render / trix-attachment-edit: rebuild the alignment rules from the document
  showAlignment() {
    const attachments = this.element.editor?.getDocument().getAttachments() || []
    const rules = attachments.map((attachment) => {
      const margins = MARGINS[attachment.getAttribute("align")]
      return margins && `${EDITOR} figure[data-trix-id="${attachment.id}"] { display: block; width: fit-content; ${margins} }`
    })
    this.style.textContent = [BUTTON_STYLE, ...rules.filter(Boolean)].join("\n")
  }

  // trix-attachment-before-toolbar: Trix fires it on the selected attachment's figure, with the
  // toolbar it is about to show (holding its own remove button) and the attachment
  addButtons(event) {
    const { toolbar, attachment } = event
    if (!toolbar || !attachment?.isPreviewable()) return

    const row = toolbar.querySelector(".trix-button-row") || toolbar
    row.append(this.buttonGroup(SIZES.map(([label, width]) =>
      this.button(label, `Width ${width}px`, () => attachment.getWidth() === this.targetWidth(attachment, width),
        () => this.resize(attachment, width))
    )))

    // Images pasted together sit side by side in a gallery row, where aligning one means nothing
    if (!event.target.closest(".attachment-gallery")) {
      row.append(this.buttonGroup(ALIGNMENTS.map(([align, label]) =>
        this.button(label, `Align ${label.toLowerCase()}`, () => attachment.getAttribute("align") === align,
          () => this.update(attachment, "Align image", { align }))
      )))
    }
  }

  resize(attachment, width) {
    // The size the image was pasted at, kept on the first resize so presets keep its aspect ratio
    // and never enlarge it
    const originalWidth = attachment.getAttribute("originalWidth") ?? attachment.getWidth()
    const originalHeight = attachment.getAttribute("originalHeight") ?? attachment.getHeight()
    const newWidth = this.targetWidth(attachment, width)
    const attributes = { originalWidth, originalHeight, width: newWidth }
    if (originalWidth && originalHeight) attributes.height = Math.round(newWidth * originalHeight / originalWidth)

    this.update(attachment, "Resize image", attributes)
  }

  update(attachment, description, attributes) {
    this.element.editor?.recordUndoEntry(description)
    attachment.setAttributes(attributes)
  }

  // A preset never goes past the width the image was pasted at
  targetWidth(attachment, width) {
    const originalWidth = attachment.getAttribute("originalWidth") ?? attachment.getWidth()
    return originalWidth ? Math.min(width, originalWidth) : width
  }

  buttonGroup(buttons) {
    const group = document.createElement("span")
    group.className = "trix-button-group notification-image-tools"
    group.append(...buttons)
    return group
  }

  // isActive is checked again after every click: Trix keeps the same toolbar open while the image
  // stays selected, so the highlight has to follow the change itself
  button(label, title, isActive, onClick) {
    const button = document.createElement("button")
    button.type = "button"
    button.className = "trix-button notification-image-tools__button"
    button.textContent = label
    button.title = title
    button.isActive = isActive
    button.classList.toggle("trix-active", isActive())
    button.addEventListener("click", (event) => {
      event.preventDefault()
      onClick()
      button.closest(".attachment__toolbar")?.querySelectorAll(".notification-image-tools__button")
        .forEach((other) => other.classList.toggle("trix-active", other.isActive()))
    })
    return button
  }
}
