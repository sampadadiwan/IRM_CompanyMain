import { Controller } from "@hotwired/stimulus"

// Keeps the KYC show page's document-check bar (investor_kycs/_verification_bar) up to date, and opens the
// right popup on the page that saved the KYC once its check finishes.
// docs/kyc_doc_extractor/extract_before_form_verify_on_save.md sections 5.1 and 5.4
//
// How the bar learns about a finished check:
//   - KycDocExtractorJob replaces the hidden "ping" element over the KYC's :verification stream when a run
//     ends. The ping carries no KYC data: this page reloads the bar from its own URL, which carries its own
//     login or magic-link token (R2). A new ping target connecting is the signal.
//   - While the bar says "running", it is also polled every few seconds: a magic-link page past its socket
//     window, a dropped connection, or a run that finished before this page subscribed still gets the result.
// The bar is swapped only when its version (data-verification-version) changed, and never while a popup in it
// is open — replacing an open modal would strand its backdrop and lose what the user typed.
//
// Which page opens a popup: only the one whose URL has ?verify_run=<the run that just finished> (the Save
// redirect adds it), once per run (sessionStorage), and the parameter is then dropped from the URL — so a
// refresh, a return visit or another tab shows the bar only.
//
// Usage (investor_kycs/show):
//   <div data-controller="verification-watch" data-verification-watch-src-value="/investor_kycs/1/verification_status">
//     <turbo-cable-stream-source …>  <span hidden data-verification-watch-target="ping">  <turbo-frame …>
export default class extends Controller {
  static targets = ["ping"]
  static values = { src: String, interval: { type: Number, default: 4000 } }

  connect() {
    // The run this page saved, if any (dropped from the URL once its popup was shown)
    this.watchedRun = new URL(window.location.href).searchParams.get("verify_run")
    this.onFrameLoad = () => this.rendered()
    this.frame?.addEventListener("turbo:frame-load", this.onFrameLoad)
    this.rendered()
  }

  disconnect() {
    clearTimeout(this.timer)
    this.frame?.removeEventListener("turbo:frame-load", this.onFrameLoad)
  }

  // A broadcast replaced the ping: a run ended. The first ping (rendered with the page) has no version: skip it
  pingTargetConnected(element) {
    if (element.dataset.version) this.refresh()
  }

  get frame() {
    return this.element.querySelector("turbo-frame")
  }

  get bar() {
    return this.frame?.querySelector("[data-verification-version]")
  }

  // After the first render and every reload: keep polling while running, open the popup when due
  rendered() {
    clearTimeout(this.timer)
    const state = this.bar?.dataset.verificationState
    if (state === "running") this.timer = setTimeout(() => this.refresh(), this.intervalValue)
    this.maybeOpenPopup()
  }

  // Fetch the bar in the background; swap it in only if it changed and no popup in it is open
  async refresh() {
    if (!this.frame || !this.srcValue) return
    if (this.frame.querySelector(".modal.show")) {
      // Try again later rather than replace a popup the user is reading
      clearTimeout(this.timer)
      this.timer = setTimeout(() => this.refresh(), this.intervalValue)
      return
    }

    try {
      const response = await fetch(this.srcValue, {
        headers: { Accept: "text/html", "Turbo-Frame": this.frame.id },
        credentials: "same-origin"
      })
      if (!response.ok) return this.rendered()

      const fresh = new DOMParser().parseFromString(await response.text(), "text/html")
      const freshVersion = fresh.querySelector("[data-verification-version]")?.dataset.verificationVersion
      if (freshVersion === this.bar?.dataset.verificationVersion) return this.rendered()

      // Changed: load it through Turbo so the frame fires turbo:frame-load (tooltips, rendered())
      if (this.frame.getAttribute("src") === this.srcValue) {
        this.frame.reload()
      } else {
        this.frame.src = this.srcValue
      }
    } catch (error) {
      // A failed check leaves the bar as rendered; the next poll, ping or reload corrects it
      console.warn("verification-watch: could not refresh the document check bar", error)
      this.rendered()
    }
  }

  // Opens the popup the bar asks for (data-verification-popup), on the page that saved this run, once
  maybeOpenPopup() {
    const bar = this.bar
    if (!bar || !this.watchedRun) return

    const run = bar.dataset.verificationRun
    const popup = bar.dataset.verificationPopup
    if (run !== this.watchedRun || !popup) return

    const key = `kyc-verification-popup-${run}`
    if (window.sessionStorage.getItem(key)) return
    window.sessionStorage.setItem(key, "shown")
    this.forgetRun()

    const modal = document.getElementById(popup === "send_to_fund" ? "sendToFundModal" : "verificationIssuesModal")
    if (modal && window.bootstrap) window.bootstrap.Modal.getOrCreateInstance(modal).show()
  }

  // Drop ?verify_run= so a refresh shows the bar without opening the popup again
  forgetRun() {
    const url = new URL(window.location.href)
    url.searchParams.delete("verify_run")
    window.history.replaceState(window.history.state, "", url.toString())
    this.watchedRun = null
  }
}
