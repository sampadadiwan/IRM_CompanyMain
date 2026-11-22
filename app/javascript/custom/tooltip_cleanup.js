// App-wide safety net for Bootstrap tooltips that refuse to go away.
//
// Two ways a tooltip got stuck on screen:
//
// 1. Focus. Bootstrap's default trigger is "hover focus". Clicking a trigger (e.g. the
//    Approve/UnApprove button_to on Stakeholder Users) focuses it, so the tooltip stays
//    shown after the mouse leaves — and clicking blank page doesn't move focus, so it
//    never hides.
// 2. Orphans. The tip element is appended to <body>, outside the trigger. When Turbo
//    replaces the trigger (turbo-stream row replace, frame reload, page render) nobody
//    calls dispose(), so the tip is left floating with nothing to hide it.
//
// Fix: any click hides every shown tooltip (hide() clears the focus/hover/click
// triggers, so it won't pop back until the next mouseenter/focusin), and around every
// Turbo swap we hide shown tooltips and delete tips whose trigger is gone. This runs on
// document so it covers tooltips created anywhere (tooltip_controller,
// scoring_tooltips_controller, ag-grid cells, ...), on every importmap layout.

const TIP_SELECTOR = ".tooltip[role='tooltip']"

function hideShownTooltips() {
  const Tooltip = window.bootstrap?.Tooltip
  document.querySelectorAll(`${TIP_SELECTOR}.show`).forEach((tip) => {
    const trigger = tip.id && document.querySelector(`[aria-describedby~="${tip.id}"]`)
    const instance = trigger && Tooltip?.getInstance(trigger)
    if (instance) {
      instance.hide()
    } else {
      tip.remove()
    }
  })
}

function removeOrphanTooltips() {
  document.querySelectorAll(TIP_SELECTOR).forEach((tip) => {
    if (!tip.id || !document.querySelector(`[aria-describedby~="${tip.id}"]`)) tip.remove()
  })
}

function cleanup() {
  hideShownTooltips()
  removeOrphanTooltips()
}

if (!window.__tooltipCleanupInstalled) {
  window.__tooltipCleanupInstalled = true

  // Capture phase so a handler that stops propagation can't keep a tooltip pinned.
  document.addEventListener("click", hideShownTooltips, true)
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") hideShownTooltips()
  })

  // Before Turbo swaps content (and before it snapshots the page for the back button).
  for (const name of ["turbo:before-cache", "turbo:before-render", "turbo:before-frame-render", "turbo:before-stream-render", "turbo:visit"]) {
    document.addEventListener(name, cleanup)
  }
  // After a swap, sweep tips whose trigger was removed by the swap.
  for (const name of ["turbo:render", "turbo:frame-render", "turbo:load"]) {
    document.addEventListener(name, removeOrphanTooltips)
  }
  // turbo-stream renders have no "after" event; sweep on the next frame.
  document.addEventListener("turbo:before-stream-render", () => requestAnimationFrame(removeOrphanTooltips))
}
