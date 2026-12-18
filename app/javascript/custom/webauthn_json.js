// WebAuthn needs ArrayBuffers where JSON has base64url strings (add-jarvis-outbox, passkeys). Shared by passkey_controller.js
// (create) and outbox_approval_controller.js (get), so the two ceremonies encode the same way.

export function b64urlToBuffer(value) {
  const pad = "=".repeat((4 - (value.length % 4)) % 4)
  const base64 = (value + pad).replace(/-/g, "+").replace(/_/g, "/")
  const raw = atob(base64)
  return Uint8Array.from(raw, (c) => c.charCodeAt(0)).buffer
}

export function bufferToB64url(buffer) {
  const bytes = new Uint8Array(buffer)
  let raw = ""
  bytes.forEach((b) => { raw += String.fromCharCode(b) })
  return btoa(raw).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

export function csrfToken() {
  return document.querySelector('meta[name="csrf-token"]')?.content
}

// What the server sent -> what navigator.credentials.create expects
export function creationOptions(json) {
  const options = { ...json }
  options.challenge = b64urlToBuffer(json.challenge)
  options.user = { ...json.user, id: b64urlToBuffer(json.user.id) }
  options.excludeCredentials = (json.excludeCredentials || []).map((c) => ({ ...c, id: b64urlToBuffer(c.id) }))
  return options
}

// ... and navigator.credentials.get
export function requestOptions(json) {
  const options = { ...json }
  options.challenge = b64urlToBuffer(json.challenge)
  options.allowCredentials = (json.allowCredentials || []).map((c) => ({ ...c, id: b64urlToBuffer(c.id) }))
  return options
}

// The browser's credential -> the JSON text the server's webauthn gem reads
export function credentialToJson(credential) {
  const response = credential.response
  const out = { type: credential.type, id: credential.id, rawId: bufferToB64url(credential.rawId),
                clientExtensionResults: credential.getClientExtensionResults ? credential.getClientExtensionResults() : {} }
  if (response.attestationObject) {
    out.response = { attestationObject: bufferToB64url(response.attestationObject), clientDataJSON: bufferToB64url(response.clientDataJSON),
                     transports: response.getTransports ? response.getTransports() : [] }
  } else {
    out.response = { authenticatorData: bufferToB64url(response.authenticatorData), clientDataJSON: bufferToB64url(response.clientDataJSON),
                     signature: bufferToB64url(response.signature),
                     userHandle: response.userHandle ? bufferToB64url(response.userHandle) : null }
  }
  return JSON.stringify(out)
}
