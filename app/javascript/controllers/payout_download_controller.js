import { Controller } from "@hotwired/stimulus"

// distribution-payout-files ⑦ E82 — the Download File form posts without Turbo (the answer is the file, which Turbo
// can't save). On submit: stop a second click, close the popup, then wait for the download to finish — the server sends
// the file with a cookie holding this form's token — and reload the Payout Files tab, so the new batch and its notice
// show without a page reload. If no cookie comes within a minute (a refusal navigates the page away instead), reload
// anyway.
const COOKIE = "payout_download_token"

export default class extends Controller {
  static targets = ["token"]
  static values = { frame: String, tab: String, timeout: { type: Number, default: 60000 } }

  submitted() {
    const token = `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`
    if (this.hasTokenTarget) this.tokenTarget.value = token

    // E63 — a second click can't send the form again while the file is on its way (after this tick, so it is sent once)
    setTimeout(() => {
      this.element.querySelectorAll("button[type=submit]").forEach((button) => { button.disabled = true })
      const modal = this.element.closest(".modal")
      if (modal && window.bootstrap) window.bootstrap.Modal.getOrCreateInstance(modal).hide()
    }, 0)

    this.waitForDownload(token, Date.now())
  }

  waitForDownload(token, startedAt) {
    if (this.cookieValue() === token) {
      document.cookie = `${COOKIE}=; path=/; max-age=0`
      this.reloadTab()
    } else if (Date.now() - startedAt > this.timeoutValue) {
      this.reloadTab()
    } else {
      setTimeout(() => this.waitForDownload(token, startedAt), 250)
    }
  }

  cookieValue() {
    const pair = document.cookie.split("; ").find((part) => part.startsWith(`${COOKIE}=`))
    return pair ? decodeURIComponent(pair.split("=")[1]) : null
  }

  reloadTab() {
    const tabLink = document.querySelector(`a[href="#${this.tabValue}"]`)
    if (tabLink && window.bootstrap) window.bootstrap.Tab.getOrCreateInstance(tabLink).show()

    const frame = document.getElementById(this.frameValue)
    if (!frame) return

    // Always back to the list, even if a batch was open in the tab
    const src = frame.dataset.listSrc || frame.getAttribute("src")
    if (frame.getAttribute("src") !== src) {
      frame.src = src
    } else {
      frame.reload()
    }
  }
}
