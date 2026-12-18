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

  activityStart() {}
  sendAudio() {}

  activityEnd() {
    const script = window.__jarvisFakeScript || []
    window.__jarvisFakeScript = null
    this.run(script)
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
