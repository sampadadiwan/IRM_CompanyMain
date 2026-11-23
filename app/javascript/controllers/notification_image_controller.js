import { Controller } from "@hotwired/stimulus"

// Drag-to-resize and alignment buttons for a pasted image in the custom notification body editor.
// Trix keeps both as attributes of the image's attachment and saves them as JSON in the figure's
// data-trix-attachment, so they survive save and reload. Trix writes width/height onto the <img>
// itself; "align" is ours - CustomNotification#email_image turns it into an aligned block in the email.
//
// Selecting an image shows a handle on its bottom corner: drag it to resize. The image follows the
// pointer live and keeps its proportions; the new size is set on the attachment when it is let go.
// The handle sits inside the toolbar Trix shows on the selected image: Trix marks that toolbar as
// its own to change (data-trix-mutable) and removes it on deselect, so the handle goes with it.
//
// Trix draws nothing for "align", and doesn't even refresh the figure's data-trix-attachment in the
// editor after a change, so the editor shows alignment through a <style> this controller keeps: one
// rule per aligned image, keyed by the data-trix-id Trix puts on its figure. Changing the figures
// themselves would look like typing to Trix's mutation observer.
//
// Wired on the body's <trix-editor> in custom_notifications/_form.html.erb.

// 580px is the email layout's content width: an image never needs to be wider (and Outlook, which
// ignores max-width, would otherwise show it wider than the email)
const MAX_WIDTH = 580
const MIN_WIDTH = 50
const ALIGNMENTS = [["left", "Left"], ["center", "Centre"], ["right", "Right"]]
const MARGINS = { left: "margin-right: auto;", center: "margin-left: auto; margin-right: auto;", right: "margin-left: auto;" }
const EDITOR = "trix-editor.custom-notification-body"
// Trix's attachment toolbar sits on the image's top border with see-through buttons, so the border
// would run through ours: give each group a solid "pill", styled like Trix's own remove button
const STYLE = `
  ${EDITOR} .attachment__toolbar .trix-button-row { display: inline-flex; align-items: center; gap: 0.4em; }
  ${EDITOR} .notification-image-tools {
    height: 1.8em; overflow: hidden; background: #fff; border: 1px solid #ccc; border-radius: 0.9em;
    box-shadow: 1px 1px 6px rgba(0, 0, 0, 0.25);
  }
  ${EDITOR} .notification-image-tools__button {
    display: flex; align-items: center; height: 100%; width: auto; padding: 0 0.7em; font-size: 0.75rem; color: #444;
  }
  ${EDITOR} .notification-image-resize {
    position: absolute; width: 14px; height: 14px; margin: -7px 0 0 -7px; box-sizing: border-box;
    background: #fff; border: 2px solid #4e73df; border-radius: 3px; box-shadow: 0 1px 3px rgba(0, 0, 0, 0.3);
    touch-action: none; z-index: 2;
  }
  ${EDITOR} .notification-image-resize--se { cursor: nwse-resize; }
  ${EDITOR} .notification-image-resize--sw { cursor: nesw-resize; }
  ${EDITOR} .notification-image-size {
    position: absolute; padding: 1px 6px; transform: translate(-50%, 6px); white-space: nowrap;
    background: rgba(0, 0, 0, 0.75); color: #fff; border-radius: 3px; font-size: 0.7rem; line-height: 1.4;
    pointer-events: none; z-index: 2;
  }
  ${EDITOR}.notification-image-resizing, ${EDITOR}.notification-image-resizing * { user-select: none; }`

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
    this.style.textContent = [STYLE, ...rules.filter(Boolean)].join("\n")
  }

  // trix-attachment-before-toolbar: Trix fires it on the selected attachment's figure, with the
  // toolbar it is about to show (holding its own remove button) and the attachment
  addButtons(event) {
    const { toolbar, attachment } = event
    if (!toolbar || !attachment?.isPreviewable()) return

    const figure = event.target
    // Images pasted together sit side by side in a gallery row, where aligning one means nothing
    const inGallery = !!figure.closest(".attachment-gallery")
    if (!inGallery) {
      const row = toolbar.querySelector(".trix-button-row") || toolbar
      row.append(this.buttonGroup(ALIGNMENTS.map(([align, label]) =>
        this.button(label, `Align ${label.toLowerCase()}`, () => attachment.getAttribute("align") === align,
          () => this.update(attachment, "Align image", { align }))
      )))
    }

    this.addResizeHandle(figure, toolbar, attachment, inGallery)
  }

  // A handle on the image's bottom corner - bottom left for a right-aligned image, whose left edge is
  // the one that moves - and a width label shown while dragging
  addResizeHandle(figure, toolbar, attachment, inGallery) {
    const handle = document.createElement("span")
    handle.title = "Drag to resize"
    const label = document.createElement("span")
    label.className = "notification-image-size"
    label.hidden = true
    toolbar.append(handle, label)

    // Where the handle goes, and how far the width changes per pixel dragged: a centred image grows
    // on both sides, so twice the drag; dragging a right-aligned image's left corner leftwards grows it
    const layout = () => {
      const align = inGallery ? null : attachment.getAttribute("align")
      return { corner: align === "right" ? "sw" : "se", factor: { center: 2, right: -1 }[align] || 1 }
    }
    let observer
    const place = () => {
      const img = figure.querySelector("img")
      // Trix took the toolbar away (image deselected): nothing left to place
      if (!toolbar.isConnected && observer) return observer.disconnect()
      if (!img) return
      const { corner } = layout()
      const box = toolbar.getBoundingClientRect()
      const image = img.getBoundingClientRect()
      handle.className = `notification-image-resize notification-image-resize--${corner}`
      handle.style.left = `${(corner === "sw" ? image.left : image.right) - box.left}px`
      handle.style.top = `${image.bottom - box.top}px`
      label.style.left = `${(image.left + image.right) / 2 - box.left}px`
      label.style.top = `${image.bottom - box.top}px`
    }
    // The toolbar is added to the figure after this event, and the image may still be loading or be
    // laid out again later (the editor resized): keep the handle on the image's corner throughout
    requestAnimationFrame(place)
    const img = figure.querySelector("img")
    if (img && window.ResizeObserver) {
      observer = new ResizeObserver(() => place())
      observer.observe(img)
    }
    toolbar.notificationImagePlace = place

    handle.addEventListener("pointerdown", (event) => {
      const img = figure.querySelector("img")
      if (!img || event.button !== 0) return
      event.preventDefault()
      event.stopPropagation()

      const startX = event.clientX
      const startWidth = img.getBoundingClientRect().width
      const { factor } = layout()
      const maxWidth = this.maxWidth(attachment)
      let width = Math.round(startWidth)

      handle.setPointerCapture(event.pointerId)
      this.element.classList.add("notification-image-resizing")
      label.hidden = false

      const move = (moveEvent) => {
        width = Math.round(Math.min(maxWidth, Math.max(MIN_WIDTH, startWidth + (moveEvent.clientX - startX) * factor)))
        // A preview only: the figure is Trix's to change while selected (data-trix-mutable), so this
        // isn't seen as an edit. The size is set on the attachment when the handle is let go.
        img.style.width = `${width}px`
        img.style.height = "auto"
        label.textContent = `${width} px`
        place()
      }
      const end = () => {
        handle.removeEventListener("pointermove", move)
        handle.removeEventListener("pointerup", end)
        handle.removeEventListener("pointercancel", end)
        this.element.classList.remove("notification-image-resizing")
        label.hidden = true
        img.style.width = ""
        img.style.height = ""
        if (width !== Math.round(startWidth)) this.resize(attachment, width)
        requestAnimationFrame(place)
      }
      handle.addEventListener("pointermove", move)
      handle.addEventListener("pointerup", end)
      handle.addEventListener("pointercancel", end)
    })
    // Don't let the click that ends a drag reach Trix, which would treat it as a click on the image
    handle.addEventListener("click", (event) => { event.preventDefault(); event.stopPropagation() })
  }

  resize(attachment, width) {
    // The size the image was pasted at, kept on the first resize so the height keeps its aspect ratio
    const originalWidth = attachment.getAttribute("originalWidth") ?? attachment.getWidth()
    const originalHeight = attachment.getAttribute("originalHeight") ?? attachment.getHeight()
    const attributes = { originalWidth, originalHeight, width }
    if (originalWidth && originalHeight) attributes.height = Math.round(width * originalHeight / originalWidth)

    this.update(attachment, "Resize image", attributes)
  }

  update(attachment, description, attributes) {
    this.element.editor?.recordUndoEntry(description)
    attachment.setAttributes(attributes)
  }

  // Never wider than the email, nor than the image was pasted at (it would only blur)
  maxWidth(attachment) {
    const originalWidth = attachment.getAttribute("originalWidth") ?? attachment.getWidth()
    return originalWidth ? Math.min(MAX_WIDTH, originalWidth) : MAX_WIDTH
  }

  buttonGroup(buttons) {
    const group = document.createElement("span")
    group.className = "trix-button-group notification-image-tools"
    group.append(...buttons)
    return group
  }

  // isActive is checked again after every click: Trix keeps the same toolbar open while the image
  // stays selected, so the highlight has to follow the change itself (and the resize handle, which
  // moves to the other corner for a right-aligned image)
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
      const toolbar = button.closest(".attachment__toolbar")
      toolbar?.querySelectorAll(".notification-image-tools__button")
        .forEach((other) => other.classList.toggle("trix-active", other.isActive()))
      requestAnimationFrame(() => toolbar?.notificationImagePlace?.())
    })
    return button
  }
}
