// Scripted stand-in for the Gemini Live client (add-jarvis-voice-spike task 4.4). TEST ENVIRONMENT ONLY: it is pinned in
// config/importmap.rb under `if Rails.env.test?` and the panel asks for it only when the server rendered
// data-jarvis-client-value="fake" (also test only), so it is never served or loaded in dev or production.
//
// Same interface as custom/gemini_live_client.js. Nothing is sent anywhere. What "Gemini" says is a script the test
// puts on the page before the user lets go of the talk button:
//
//   window.__jarvisFakeScript = [ {heard: "who is late"}, {toolCall: {id: "c1", name: "list_capital_remittances", args: {...}}},
//                                 {spoken: "Seven investors."}, {audio: true}, {turnComplete: true} ]
//
// Steps run in order when activityEnd arrives; a toolCall step waits for the page's tool response first. The running
// client is window.__jarvisFake, so a test can also emit one step by hand (interrupted, drop = connection lost).
export class FakeLiveClient {
  constructor(handlers) {
    this.handlers = handlers
    this.resumeHandle = "fake-handle"
    this.pending = null
    window.__jarvisFake = this
  }

  async connect() {
    if (window.__jarvisFakeConnectFails) throw new Error("fake connect failure")
  }

  // B1 — the order of what reached "Gemini" (start, audio, end), so a test can prove a word spoken after release was sent before the end
  log(kind) { window.__jarvisFakeEvents = (window.__jarvisFakeEvents || []).concat([kind]) }

  activityStart() { this.log("start") }
  sendAudio() { this.log("audio") }

  activityEnd() {
    this.log("end")
    const script = window.__jarvisFakeScript || []
    window.__jarvisFakeScript = null
    this.run(script)
  }

  // A typed question: remembered for the test, then answered by the script like a spoken one (nothing is sent anywhere)
  sendText(text) {
    window.__jarvisFakeTexts = (window.__jarvisFakeTexts || []).concat([text])
    this.activityEnd()
  }

  // A note for the model that asks for no reply: remembered for the test
  sendNote(text) {
    window.__jarvisFakeNotes = (window.__jarvisFakeNotes || []).concat([text])
  }

  // The read-only turn of a deep answer (add-jarvis-slow-brain D45): remembered for the test, then "Gemini" reads it back in small pieces,
  // each transcribed and with audio, and completes the turn. A test may set window.__jarvisFakeReadSilent to have it say nothing.
  readVerbatim(text) {
    window.__jarvisFakeReads = (window.__jarvisFakeReads || []).concat([text])
    if (window.__jarvisFakeReadSilent) return
    const words = text.split(/(?<=\s)/)
    const pieces = []
    for (let i = 0; i < words.length; i += 4) pieces.push(words.slice(i, i + 4).join(""))
    const pause = () => new Promise(resolve => setTimeout(resolve, 25))
    ;(async () => {
      for (const piece of pieces) {
        this.handlers.onSpoken(piece)
        this.handlers.onAudio(new Int16Array(240))
        await pause()
      }
      this.handlers.onTurnComplete()
    })()
  }

  async run(steps) {
    for (const step of steps) await this.emit(step)
  }

  async emit(step) {
    const h = this.handlers
    if (step.heard !== undefined) h.onHeard(step.heard)
    if (step.spoken !== undefined) h.onSpoken(step.spoken)
    if (step.audio) h.onAudio(new Int16Array(240))
    if (step.interrupted) h.onInterrupted()
    if (step.turnComplete) h.onTurnComplete()
    if (step.drop) h.onClose({ clean: false })
    if (step.toolCall) {
      const answered = new Promise(resolve => { this.pending = resolve })
      h.onToolCall([step.toolCall])
      await answered
    }
  }

  sendToolResponses(responses) {
    window.__jarvisFakeToolResponses = (window.__jarvisFakeToolResponses || []).concat(responses)
    if (this.pending) this.pending(responses)
    this.pending = null
  }

  close() {}
}

// Stand-in for the speaker and microphone (custom/jarvis_audio.js): counts the chunks the panel asked to play, so a test can see that
// "Speak answers" off drops them (window.__jarvisPlayedChunks).
export class FakeAudio {
  play() { window.__jarvisPlayedChunks = (window.__jarvisPlayedChunks || 0) + 1 }
  flush() {}
  // The page's capture callback is kept like the real microphone's: a test pushes a chunk in with window.__jarvisFakeCapture(chunk), and
  // once capture has stopped there is no callback (a chunk after that is lost, as with the real worklet)
  startCapture(onChunk) { window.__jarvisFakeCapture = onChunk }
  stopCapture() { window.__jarvisFakeCapture = null }
  close() {}
}
