// CKYC 2.0 face check (phase 4, design ⑥): opens the camera, takes one frame as a JPEG under the
// registry's size limit and posts it as base64 to KycDatasController#ckyc_face_auth.
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["video", "canvas", "preview", "photo", "form", "error", "startButton", "captureButton"]
  static values = { maxBytes: { type: Number, default: 512000 } }

  async start() {
    this.errorTarget.textContent = ""
    if (!navigator.mediaDevices?.getUserMedia) {
      this.errorTarget.textContent = "This browser can't open the camera. Please use a recent browser on a phone or laptop with a camera."
      return
    }
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "user", width: { ideal: 640 } }, audio: false })
      this.videoTarget.srcObject = this.stream
      this.videoTarget.classList.remove("d-none")
      this.startButtonTarget.classList.add("d-none")
      this.captureButtonTarget.classList.remove("d-none")
    } catch (_error) {
      this.errorTarget.textContent = "The camera could not be opened. Allow camera access for this site and try again."
    }
  }

  capture() {
    const video = this.videoTarget
    const canvas = this.canvasTarget
    canvas.width = video.videoWidth || 640
    canvas.height = video.videoHeight || 480
    canvas.getContext("2d").drawImage(video, 0, 0, canvas.width, canvas.height)

    // Lower the quality until the JPEG fits the registry's limit
    let quality = 0.85
    let dataUrl = canvas.toDataURL("image/jpeg", quality)
    while (this.bytesOf(dataUrl) > this.maxBytesValue && quality > 0.3) {
      quality -= 0.15
      dataUrl = canvas.toDataURL("image/jpeg", quality)
    }
    this.stop()
    if (this.bytesOf(dataUrl) > this.maxBytesValue) {
      this.errorTarget.textContent = "Photo is too large. Please take it again in better light."
      this.startButtonTarget.classList.remove("d-none")
      this.captureButtonTarget.classList.add("d-none")
      return
    }
    this.previewTarget.src = dataUrl
    this.previewTarget.classList.remove("d-none")
    this.photoTarget.value = dataUrl.replace(/^data:[^,]*,/, "")
    this.captureButtonTarget.disabled = true
    this.formTarget.requestSubmit()
  }

  bytesOf(dataUrl) {
    return Math.ceil((dataUrl.length - dataUrl.indexOf(",") - 1) * 3 / 4)
  }

  stop() {
    this.stream?.getTracks().forEach((track) => track.stop())
    this.videoTarget.classList.add("d-none")
  }

  disconnect() {
    this.stop()
  }
}
