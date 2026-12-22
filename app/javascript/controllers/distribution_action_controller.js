import { Controller } from "@hotwired/stimulus"
import { requestOptions, credentialToJson, csrfToken } from "custom/webauthn_json"

// The popup that confirms a change to a capital distribution Jarvis proposed. The server holds the proposal and its challenge; this only
// shows the popup, asks the authenticator to sign THAT challenge, and posts the answer. It decides nothing. Sibling of
// outbox_approval_controller, whose popup has per-draft decisions this one does not.
export default class extends Controller {
  static targets = ["button", "message"]
  static values = { optionsUrl: String, confirmUrl: String }

  connect() {
    // A popup left from an earlier proposal goes first
    document.querySelectorAll("#distribution_action_modal").forEach((other) => { if (other !== this.element) other.remove() })
    document.querySelectorAll(".modal-backdrop").forEach((backdrop) => backdrop.remove())
    this.modal = window.bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
    this.element.addEventListener("hidden.bs.modal", () => this.element.remove(), { once: true })
  }

  async confirm(event) {
    event.preventDefault()
    this.messageTarget.replaceChildren()
    if (!window.PublicKeyCredential) return this.showMessage("This browser can't use passkeys. Confirm from one that can (Chrome, Safari, Edge or Firefox).")
    this.buttonTarget.disabled = true
    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return this.showMessage((await response.json()).error)
      const assertion = await navigator.credentials.get({ publicKey: requestOptions(await response.json()) })
      await this.post({ assertion: credentialToJson(assertion) })
    } catch (error) {
      // NotAllowedError: the person pressed Cancel. After a lost connection the server may have acted, so "nothing was done" would be a guess
      this.showMessage(error.name === "NotAllowedError" ? "Cancelled. Nothing was done." : "Couldn't confirm. Check the distribution's page before trying again.")
    } finally {
      if (this.hasButtonTarget) this.buttonTarget.disabled = false
    }
  }

  async post(params) {
    const response = await fetch(this.confirmUrlValue, {
      method: "POST", credentials: "same-origin", body: new URLSearchParams(params),
      headers: { Accept: "text/vnd.turbo-stream.html", "X-CSRF-Token": csrfToken(), "Content-Type": "application/x-www-form-urlencoded" }
    })
    // A server error may have come after the change was saved
    if (response.status >= 500) throw new Error("server error")
    // Rate limited or signed out: the answer is not a turbo stream, and the confirmation did not run
    if (!(response.headers.get("Content-Type") || "").includes("turbo-stream")) return this.showMessage("Couldn't confirm. Nothing was done. Wait a minute and try again.")
    // The server's own sentence rides in a header; an open Jarvis panel listens for this event and tells the model
    const outcome = response.ok ? response.headers.get("X-Distribution-Outcome") : null
    window.Turbo.renderStreamMessage(await response.text())
    if (outcome) window.dispatchEvent(new CustomEvent("outbox:outcome", { detail: { source: "Distribution", text: decodeURIComponent(outcome) } }))
  }

  showMessage(text) {
    const alert = document.createElement("div")
    alert.className = "alert alert-danger mt-3 mb-0"
    alert.id = "distribution_action_refusal"
    alert.textContent = text
    this.messageTarget.replaceChildren(alert)
  }
}
