import { Controller } from "@hotwired/stimulus"
import { requestOptions, credentialToJson, csrfToken } from "custom/webauthn_json"

// The "Confirm it's you" prompt of the passkey sudo window (docs/security/passkey_sudo_window.md). The server already refused the
// approve/delete and put a hidden replay form in this prompt. This controller (1) shows the prompt, (2) asks the authenticator to
// sign a fresh server challenge, (3) posts the answer to open the 10-minute window, (4) re-submits the replay form (the original
// request). It never decides anything itself; the server re-checks the window on the replay.
export default class extends Controller {
  static targets = ["button", "message", "replay"]
  static values = { optionsUrl: String, createUrl: String, mode: String }

  connect() {
    if (this.modeValue !== "modal") return
    // A modal inside a card is clipped by the card's stacking context: it lives in <body>. Moving it reconnects the controller,
    // so the guard makes the second connect a no-op. A prompt left from an earlier click is removed first.
    document.querySelectorAll("#passkey_sudo_modal").forEach((other) => { if (other !== this.element) other.remove() })
    document.querySelectorAll(".modal-backdrop").forEach((b) => b.remove())
    if (this.element.parentElement !== document.body) {
      document.body.appendChild(this.element)
      return
    }
    this.modal = window.bootstrap.Modal.getOrCreateInstance(this.element)
    this.modal.show()
    this.element.addEventListener("hidden.bs.modal", () => this.element.remove(), { once: true })
  }

  async confirm(event) {
    event.preventDefault()
    this.clearMessage()
    if (!window.PublicKeyCredential) return this.showMessage("This browser can't use passkeys.")
    this.buttonTarget.disabled = true
    let opened = false
    try {
      const optionsResponse = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!optionsResponse.ok) throw new Error((await optionsResponse.json()).error || "Couldn't start the confirmation.")
      const assertion = await navigator.credentials.get({ publicKey: requestOptions(await optionsResponse.json()) })
      const createResponse = await fetch(this.createUrlValue, {
        method: "POST", credentials: "same-origin",
        headers: { Accept: "application/json", "Content-Type": "application/x-www-form-urlencoded", "X-CSRF-Token": csrfToken() },
        body: new URLSearchParams({ assertion: credentialToJson(assertion) })
      })
      const body = await createResponse.json()
      if (!createResponse.ok) throw new Error(body.error || "Couldn't confirm. Nothing was changed.")
      opened = true
      this.replay()
    } catch (error) {
      this.showMessage(error.name === "NotAllowedError" ? "Cancelled. Nothing was changed." : (error.message || "Couldn't confirm. Nothing was changed."))
    } finally {
      if (!opened && this.hasButtonTarget) this.buttonTarget.disabled = false
    }
  }

  // The window is open: re-send the request that was held. The form's CSRF token was rendered by Rails, fresh for this session.
  replay() {
    // Submit BEFORE hiding: hiding removes the modal (and this form) from the page once its fade ends
    this.replayTarget.requestSubmit()
    if (this.modal) this.modal.hide()
  }

  // Server text goes in with textContent, never innerHTML
  showMessage(text) {
    this.messageTarget.textContent = ""
    const alert = document.createElement("div")
    alert.className = "alert alert-danger mt-3 mb-0"
    alert.textContent = text
    this.messageTarget.appendChild(alert)
  }

  clearMessage() {
    this.messageTarget.textContent = ""
  }
}
