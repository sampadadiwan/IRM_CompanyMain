// ── Revisiting a page: the cached preview hands its loaded frames to the fresh page ──
// Clicking a link to a page Turbo still has cached first paints that cached copy (a "preview"), then
// fetches the page and renders it. The fresh page's turbo-frames (a show page's tab grids) arrive empty,
// so the grids the preview was already showing dropped to loaders and faded back in - the flicker on
// revisiting e.g. a commitment or fund page. And Turbo's progress tile popped up over the preview, on a
// page that already looked loaded.
//
//   preview painted ──► fresh page rendered ──► its frames fetch ──► content fades in   (before)
//   preview painted ──► fresh page rendered, holding the preview's frames ──► they refresh in place (now)
//
// Only the render that replaces a preview is touched. Normal visits, Back / Forward (Turbo restores those
// from the cache without a preview) and tab switches are unchanged.

// Set while a preview is on screen, until the visit's own render replaces it
let previewShowing = false

// A preview hides Turbo's progress tile (custom/content_loading.scss) until the visit has finished. Not
// tied to Turbo's own data-turbo-preview attribute: Turbo drops that the moment the fresh page renders,
// while the tile is still fading out, so it flashed up for a frame
const PREVIEWING_CLASS = 'turbo-previewing'

// A new visit starts with no preview on screen - also when it cancels one whose preview was still showing
// (a click while the cached copy was up): without dropping the class here, that visit's tile stayed hidden
document.addEventListener('turbo:visit', () => {
  previewShowing = false
  document.documentElement.classList.remove(PREVIEWING_CLASS)
})

document.addEventListener('turbo:before-render', (event) => {
  // Turbo marks <html> with data-turbo-preview before announcing a preview render (and has already
  // removed it again when the fresh page's render is announced)
  if (document.documentElement.hasAttribute('data-turbo-preview')) {
    previewShowing = true
    document.documentElement.classList.add(PREVIEWING_CLASS)
    return
  }
  // A normal render, not replacing a preview: nothing to hand over
  if (!previewShowing) return
  previewShowing = false

  // The fresh page's frames, outermost first: a frame inside one already handed over has gone with it
  const newBody = event.detail.newBody
  newBody.querySelectorAll('turbo-frame[id][src]').forEach((newFrame) => {
    if (!newBody.contains(newFrame)) return
    const shown = document.getElementById(newFrame.id)
    if (!canHandOver(shown, newFrame)) return

    // The preview's frame, content and all, takes the fresh frame's place
    newFrame.replaceWith(shown)
    // ...but is still the cached content, so it loads again: Turbo keeps a frame's content on screen
    // until the response replaces it, and only a frame's first load fades in (controllers/index.js), so
    // an unchanged grid shows no change at all. Without "complete" a lazy frame fetches once it is in
    // view (now, for the open tab; when its tab is opened, for the others) and an eager one straight away
    shown.removeAttribute('complete')
  })
})

// The preview's frame can stand in for the fresh one: the same frame, fully loaded, showing the same URL
// (a frame the user paged or searched has another src, and loads fresh as before)
function canHandOver(shown, newFrame) {
  if (!shown || shown.localName !== 'turbo-frame') return false
  if (!shown.hasAttribute('complete') || shown.hasAttribute('busy')) return false
  return sameUrl(shown.getAttribute('src'), newFrame.getAttribute('src'))
}

function sameUrl(a, b) {
  if (!a || !b) return false
  return new URL(a, window.location.href).href === new URL(b, window.location.href).href
}

// The visit has finished (the tile is gone or fading out): tiles may show again
document.addEventListener('turbo:load', () => {
  document.documentElement.classList.remove(PREVIEWING_CLASS)
})
