import { Controller } from "@hotwired/stimulus"
import { requestOptions, credentialToJson, csrfToken } from "custom/webauthn_json"

// The "Approve these reminders" popup (add-jarvis-outbox card ⑤ ⑥). The server already holds the proposal and its challenge; this
// controller only (1) shows the modal, (2) asks the authenticator to sign THAT challenge and posts the answer, (3) asks for a fresh
// proposal when a decision changes. It never decides anything itself. Passkey only: the two-factor code fallback was removed
// (owner, 2026-12-18), so there is no "Use a code instead".
export default class extends Controller {
  static targets = ["passkeyButton"]
  static values = { optionsUrl: String, confirmUrl: String }

  connect() {
    // A modal inside a card is clipped by the card's stacking context: it lives in <body>. Moving it reconnects the controller,
    // so the guard makes the second connect a no-op. A popup left from an earlier proposal is removed first.
    document.querySelectorAll("#outbox_approval_modal").forEach((other) => { if (other !== this.element) other.remove() })
    document.querySelectorAll(".modal-backdrop").forEach((b) => b.remove())
    if (this.element.parentElement !== document.body) {
      document.body.appendChild(this.element)
      return
    }
    this.modal = window.bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
    this.element.addEventListener("hidden.bs.modal", () => {
      // Closed after a decision on a draft's own page (no list cards there to update by stream): reload it, so its status and
      // buttons show what just happened instead of the stale "Pending" (owner, 2026-12-18)
      const decided = this.element.querySelector("#outbox_approval_close")
      this.element.remove()
      if (decided && !document.getElementById("outbox_cards")) window.Turbo.visit(window.location.href, { action: "replace" })
    }, { once: true })
  }

  async approveWithPasskey(event) {
    event.preventDefault()
    this.clearMessage()
    if (!window.PublicKeyCredential) return this.showMessage("This browser can't use passkeys. Approve from a browser that can (Chrome, Safari, Edge or Firefox).")
    this.passkeyButtonTarget.disabled = true
    try {
      const optionsResponse = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!optionsResponse.ok) throw new Error((await optionsResponse.json()).error || "Couldn't start the approval.")
      const assertion = await navigator.credentials.get({ publicKey: requestOptions(await optionsResponse.json()) })
      await this.post({ assertion: credentialToJson(assertion) })
    } catch (error) {
      this.showMessage(error.name === "NotAllowedError" ? "Approval cancelled. Nothing was sent." : (error.message || "Couldn't approve. Nothing was sent."))
    } finally {
      if (this.hasPasskeyButtonTarget) this.passkeyButtonTarget.disabled = false
    }
  }

  // A changed decision means a different approval: ask the server for a fresh proposal (the old one is superseded)
  reconsider() {
    document.getElementById("outbox_approval_form").requestSubmit()
  }

  async post(params) {
    const response = await fetch(this.confirmUrlValue, { method: "POST", headers: { ...this.headers(), "Content-Type": "application/x-www-form-urlencoded" },
                                                         body: new URLSearchParams(params), credentials: "same-origin" })
    // Phase 6 (D39): the server's plain-words outcome rides in a header. An open Jarvis panel listens for this and tells the model; the
    // Outbox screens ignore it. Only sent for a confirmation that went through.
    const outcome = response.ok ? response.headers.get("X-Outbox-Outcome") : null
    window.Turbo.renderStreamMessage(await response.text())
    if (outcome) window.dispatchEvent(new CustomEvent("outbox:outcome", { detail: { text: decodeURIComponent(outcome) } }))
  }

  headers() {
    return { Accept: "text/vnd.turbo-stream.html", "X-CSRF-Token": csrfToken() }
  }

  showMessage(text) {
    const box = document.getElementById("outbox_approval_message")
    box.innerHTML = ""
    const alert = document.createElement("div")
    alert.className = "alert alert-danger mt-3 mb-0"
    alert.id = "outbox_approval_refusal"
    alert.textContent = text
    box.appendChild(alert)
  }

  clearMessage() {
    document.getElementById("outbox_approval_message").innerHTML = ""
  }
}
