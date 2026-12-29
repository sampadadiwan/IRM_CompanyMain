// Microphone and speaker for the Jarvis panel (add-jarvis-voice-spike task 4.3). Knows nothing about Gemini: it hands out
// 16 kHz mono 16-bit PCM chunks while the talk button is held and plays 24 kHz mono 16-bit PCM it is given. The signal
// processing lives in public/jarvis/pcm_worklet.js (an AudioWorklet module is loaded by URL).
export const WORKLET_URL = "/jarvis/pcm_worklet.js"

export class JarvisAudio {
  // Must be called from the Start click: browsers start an AudioContext, and ask for the microphone, only after a gesture.
  static async open() {
    const audio = new JarvisAudio()
    await audio.init()
    return audio
  }

  async init() {
    this.context = new AudioContext()
    await this.context.resume()
    await this.context.audioWorklet.addModule(WORKLET_URL)

    this.playback = new AudioWorkletNode(this.context, "jarvis-playback", { numberOfInputs: 0, outputChannelCount: [1] })
    this.playback.connect(this.context.destination)

    this.stream = await navigator.mediaDevices.getUserMedia({ audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true } })
    // The microphone track is silent (enabled = false) except while the talk button is held
    this.stream.getAudioTracks().forEach(track => { track.enabled = false })
    this.source = this.context.createMediaStreamSource(this.stream)
    this.capture = new AudioWorkletNode(this.context, "jarvis-capture", { numberOfOutputs: 0 })
    this.source.connect(this.capture)
    this.capture.port.onmessage = ({ data }) => { if (this.onChunk) this.onChunk(new Int16Array(data)) }
  }

  // @param onChunk [Function] called with an Int16Array of 16 kHz samples
  startCapture(onChunk) {
    this.onChunk = onChunk
    this.stream.getAudioTracks().forEach(track => { track.enabled = true })
  }

  stopCapture() {
    this.onChunk = null
    this.stream.getAudioTracks().forEach(track => { track.enabled = false })
  }

  // @param pcm [Int16Array] 24 kHz mono
  play(pcm) {
    this.playback.port.postMessage({ pcm: pcm.buffer.slice(pcm.byteOffset, pcm.byteOffset + pcm.byteLength) })
  }

  // Interruption: drop everything queued so Jarvis stops at once
  flush() {
    this.playback.port.postMessage({ flush: true })
  }

  close() {
    this.onChunk = null
    if (this.stream) this.stream.getTracks().forEach(track => track.stop())
    if (this.context && this.context.state !== "closed") this.context.close()
  }
}
