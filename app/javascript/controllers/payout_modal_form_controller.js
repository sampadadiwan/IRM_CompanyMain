import { Controller } from "@hotwired/stimulus"

// distribution-payout-files [P3] — a form inside a payout batch popup (Cancel Batch, Mark Completed).
// done: once the server has taken the form (a turbo_stream redraws the batch card), the popup closes itself, so its
//       backdrop goes with it; a refused form (422) keeps the popup open with the redrawn form and its error.
// count: Mark Completed — the ticked count on the button and in the first card, the unticked names in the
//        "stays in this batch" card, and the hidden excluded_ids[] the form sends all follow the ticks.
export default class extends Controller {
  static targets = ["tick", "count", "submitCount", "staying", "stayingNames", "excluded"]

  connect() {
    this.count()
  }

  done(event) {
    if (!event.detail.success) return

    const modal = this.element.closest(".modal")
    if (modal && window.bootstrap) window.bootstrap.Modal.getOrCreateInstance(modal).hide()
  }

  count() {
    if (!this.hasTickTarget) return

    const ticked = this.tickTargets.filter((box) => box.checked)
    const left = this.tickTargets.filter((box) => !box.checked).map((box) => box.dataset.name)
    const label = `${ticked.length} payment${ticked.length === 1 ? "" : "s"}`
    this.countTargets.forEach((el) => (el.textContent = label))
    this.submitCountTargets.forEach((el) => (el.textContent = ticked.length))
    // E98 — only the unticked payments are sent: one hidden excluded_ids[] each (none when all are ticked)
    this.excludedTargets.forEach((holder) => {
      holder.replaceChildren(...this.tickTargets.filter((box) => !box.checked).map((box) => {
        const input = document.createElement("input")
        input.type = "hidden"
        input.name = "excluded_ids[]"
        input.value = box.value
        return input
      }))
    })
    // E93 — nothing ticked, nothing to submit (the server refuses an empty list too)
    const submit = this.element.querySelector("button[type=submit]")
    if (submit) submit.disabled = ticked.length === 0
    // E98 — a batch can hold thousands: the first few names, then how many more
    const names = left.length > 5 ? `${left.slice(0, 5).join(", ")} and ${left.length - 5} more` : left.join(", ")
    const staying = `${names} ${left.length === 1 ? "stays" : "stay"} in this batch`
    this.stayingNamesTargets.forEach((el) => (el.textContent = staying))
    this.stayingTargets.forEach((el) => el.classList.toggle("d-none", left.length === 0))
  }
}
