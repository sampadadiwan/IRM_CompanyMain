import { Controller } from "@hotwired/stimulus"
import { requestOptions, credentialToJson, csrfToken } from "custom/webauthn_json"
import { watchPlan } from "custom/jarvis_plan_watch"

// The plan's popups: change a step, stop, and approve with a passkey. The first two are Turbo forms that close the popup when they succeed.
// For the passkey the server makes the question; this asks the authenticator to sign it and posts the answer. It decides nothing.
export default class extends Controller {
  static targets = ["button", "message"]
  static values = { id: Number, version: Number, challengeUrl: String, approveUrl: String }

  connect() {
    // A popup left from before goes first
    document.querySelectorAll("#jarvis_plan_modal").forEach((other) => { if (other !== this.element) other.remove() })
    document.querySelectorAll(".modal-backdrop").forEach((backdrop) => backdrop.remove())
    this.modal = window.bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
    this.element.addEventListener("hidden.bs.modal", () => this.element.remove(), { once: true })
  }

  submitted(event) { if (event.detail.success) this.modal.hide() }

  async confirm() {
    this.messageTarget.replaceChildren()
    if (!window.PublicKeyCredential) return this.showMessage("This browser can't use passkeys. Approve from one that can (Chrome, Safari, Edge or Firefox).")
    this.buttonTarget.disabled = true
    try {
      const response = await this.send(this.challengeUrlValue, "application/json", {})
      if (!response.ok) return this.showMessage((await response.json()).error)
      const assertion = await navigator.credentials.get({ publicKey: requestOptions(await response.json()) })
      await this.post({ assertion: credentialToJson(assertion) })
    } catch (error) {
      // NotAllowedError: the person pressed Cancel. After a lost connection the plan may have started, so "nothing was done" would be a guess
      this.showMessage(error.name === "NotAllowedError" ? "Cancelled. Nothing was done." : "Couldn't approve. Check My Jarvis plans before trying again.")
    } finally {
      if (this.hasButtonTarget) this.buttonTarget.disabled = false
    }
  }

  async post(params) {
    const response = await this.send(this.approveUrlValue, "text/vnd.turbo-stream.html", params)
    // A server error may have come after the plan started
    if (response.status >= 500) throw new Error("server error")
    // Rate limited or signed out: the approval did not run
    if (!(response.headers.get("Content-Type") || "").includes("turbo-stream")) return this.showMessage("Couldn't approve. Nothing was done. Wait a minute and try again.")
    if (response.ok) watchPlan(this.idValue)
    window.Turbo.renderStreamMessage(await response.text())
    if (response.ok) this.modal.hide()
  }

  send(url, accept, params) {
    return fetch(url, {
      method: "POST", credentials: "same-origin", body: new URLSearchParams({ version: this.versionValue, ...params }),
      headers: { Accept: accept, "X-CSRF-Token": csrfToken(), "Content-Type": "application/x-www-form-urlencoded" }
    })
  }

  showMessage(text) {
    const alert = document.createElement("div")
    alert.className = "alert alert-danger mt-3 mb-0"
    alert.textContent = text
    this.messageTarget.replaceChildren(alert)
  }
}
