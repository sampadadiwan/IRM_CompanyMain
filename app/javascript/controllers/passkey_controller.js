import { Controller } from "@hotwired/stimulus"
import { creationOptions, credentialToJson } from "custom/webauthn_json"

// "Add a passkey" on My profile › Passkeys (add-jarvis-outbox, H214). Asks the server for creation options, lets the browser's
// authenticator (Touch ID, Windows Hello, a security key) make the key pair, then submits only the PUBLIC half with the name.
export default class extends Controller {
  static targets = ["nickname", "credential", "form", "button", "error"]
  static values = { optionsUrl: String }

  async add(event) {
    event.preventDefault()
    this.errorTarget.textContent = ""
    if (!window.PublicKeyCredential) {
      this.errorTarget.textContent = "This browser can't make passkeys. Try another browser or device."
      return
    }
    if (!this.nicknameTarget.value.trim()) {
      this.errorTarget.textContent = "Name this passkey first, for example \"MacBook Touch ID\"."
      return
    }
    this.buttonTarget.disabled = true
    try {
      const response = await fetch(this.optionsUrlValue, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) throw new Error((await response.json()).error || "Couldn't start")
      const credential = await navigator.credentials.create({ publicKey: creationOptions(await response.json()) })
      this.credentialTarget.value = credentialToJson(credential)
      this.formTarget.requestSubmit()
    } catch (error) {
      this.errorTarget.textContent = error.name === "NotAllowedError" ? "Passkey setup was cancelled. Nothing was added." : (error.message || "Couldn't add the passkey.")
      this.buttonTarget.disabled = false
    }
  }
}
