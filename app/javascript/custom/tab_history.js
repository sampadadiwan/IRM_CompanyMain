// ── Tab switches are Back / Forward steps (used by controllers/tabs_controller.js) ──
// Each tab a user opens pushes a history entry (?tab=pane-id), so on the fund page Calls → Distributions
// → Back returns to Calls, and Back again to the tab the page opened on. The pushed entry carries the
// page's own Turbo state (same restorationIdentifier), so every tab entry of one page visit shares it.
//
// Turbo answers every popstate whose entry has Turbo state with a restoration visit: it re-renders the
// page from its cache, or refetches it - the "page flashes and is replaced by the same page" on Back.
// So this module's popstate listener recognises a Back / Forward that stays inside the current page
// visit, stops Turbo from seeing it, and lets each tab bar on the page switch to the entry's tab.
// A Back that leaves the page (a different restorationIdentifier) is left to Turbo, as before.
//
// LOAD ORDER MATTERS: application.js imports this module BEFORE @hotwired/turbo-rails. popstate fires on
// window itself, and listeners on the event's target run in the order they were added - capture or not -
// so stopImmediatePropagation only keeps Turbo out if this listener was added first. Turbo adds its own
// as soon as turbo.js runs. (Checked in Chromium: added after Turbo, a Back between two tabs started a
// restoration visit and refetched the page even though this listener ran and stopped propagation.)

// The entry being popped to belongs to the page on screen: Turbo's current page visit id and the same path
function popStaysOnPage(state) {
  const turboHistory = window.Turbo?.session?.history
  // Without Turbo every page is a full load, so a popstate can only be a same-document entry
  if (!turboHistory) return true
  const id = state?.turbo?.restorationIdentifier
  // turboHistory.location is still the entry being left (Turbo's own listener has not run)
  return !!id && id === turboHistory.restorationIdentifier &&
    turboHistory.location?.pathname === window.location.pathname
}

// Keep Turbo's record of the current URL in step after a URL change it did not make. Turbo caches the page
// for Back under view.lastRenderedLocation and tracks the entry's URL in session.history; left on the old
// URL, leaving the page would cache it under the wrong ?tab= and a later Back would miss the cache
export function syncTurboLocation(url) {
  const session = window.Turbo?.session
  if (session?.history) session.history.location = url
  if (session?.view) session.view.lastRenderedLocation = url
}

// Added once, at import time (so before Turbo's listener - see LOAD ORDER above)
window.addEventListener('popstate', (event) => {
  // A page without a tab bar is Turbo's to handle
  if (!document.querySelector('[data-controller~="tabs"]')) return
  if (!popStaysOnPage(event.state)) return
  // Same page visit: no Turbo restoration visit, the tab bars switch tabs themselves
  event.stopImmediatePropagation()
  const url = new URL(window.location.href)
  syncTurboLocation(url)
  document.dispatchEvent(new CustomEvent('tabs:history-pop', { detail: { url } }))
})
