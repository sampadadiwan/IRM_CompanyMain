// A popup that was open when you left the page comes back stuck after the browser's Back / Forward.
//
// Turbo snapshots the page as it is when you leave it, so an open Bootstrap modal is cached in its
// open state: .modal.show with inline display:block, a .modal-backdrop on <body>, and body.modal-open
// with Bootstrap's scrollbar lock (inline overflow / padding-right). Restoring that snapshot brings
// the markup back but not Bootstrap's Modal instance, so ✕ / Cancel / Esc call getOrCreateInstance(),
// get a fresh instance that believes the modal is closed, and its hide() does nothing: the popup and
// its grey backdrop stay on screen.
//
// Fix: on turbo:before-render, put the incoming page's modals back to their closed markup before it
// is shown. Not on turbo:before-cache: Turbo also fires that for frame visits with
// data-turbo-action="advance" while the page stays on screen (see custom/select2_handler.js), so it
// would close a popup the user is still working in. before-render fires for page renders only
// (Back / Forward restores, cached previews, normal visits); frames use turbo:before-frame-render.
// A modal a Stimulus controller opens on connect (modal_controller, event_modal_controller) still
// opens afterwards, as a fresh instance that closes normally.

// Bootstrap 5.3 ScrollBarHelper: what it overrides while a modal is open
const FIXED_CONTENT = ".fixed-top, .fixed-bottom, .is-fixed, .sticky-top" // padding-right
const STICKY_CONTENT = ".sticky-top" // margin-right

// Undo one scrollbar-lock override the way Bootstrap's own reset does: it saved the element's
// inline value in data-bs-<prop> before overriding it, so put that back, or drop the override
function undoScrollbarLock(element, prop) {
  const saved = element.getAttribute(`data-bs-${prop}`)
  if (saved === null) {
    element.style.removeProperty(prop)
  } else {
    element.removeAttribute(`data-bs-${prop}`)
    element.style.setProperty(prop, saved)
  }
}

function closeSnapshotModals(body) {
  const openModals = body.querySelectorAll(".modal.show")
  // Only a page cached with a popup open is touched; every other render passes through unchanged
  if (openModals.length === 0 && !body.classList.contains("modal-open")) return

  // Each open modal back to the markup Bootstrap's hide() leaves behind
  openModals.forEach((modal) => {
    modal.classList.remove("show")
    modal.style.removeProperty("display")
    modal.setAttribute("aria-hidden", "true")
    modal.removeAttribute("aria-modal")
    modal.removeAttribute("role")
  })
  // The grey backdrop(s) Bootstrap appended to <body>
  body.querySelectorAll(".modal-backdrop").forEach((backdrop) => backdrop.remove())

  // Release the page scroll lock: body overflow + padding, fixed bars' padding, sticky bars' margin
  body.classList.remove("modal-open")
  undoScrollbarLock(body, "overflow")
  undoScrollbarLock(body, "padding-right")
  body.querySelectorAll(FIXED_CONTENT).forEach((el) => undoScrollbarLock(el, "padding-right"))
  body.querySelectorAll(STICKY_CONTENT).forEach((el) => undoScrollbarLock(el, "margin-right"))
}

if (!window.__modalRestoreCleanupInstalled) {
  window.__modalRestoreCleanupInstalled = true
  // event.detail.newBody is the <body> about to be shown (for a restore, the cached snapshot)
  document.addEventListener("turbo:before-render", (event) => {
    const newBody = event.detail?.newBody
    if (newBody) closeSnapshotModals(newBody)
  })
}
