// The only Gemini-aware JavaScript in the app (add-jarvis-voice-spike design card ③: "Can we swap Gemini later? Only
// JarvisTokenService, JarvisToolDeclarations and gemini_live_client.js know Gemini"). The panel's controller talks to this
// class and to fake_live_client.js (test environment only) through the same small interface:
//
//   client = new Client(handlers)            handlers: onHeard(text) onSpoken(text) onAudio(Int16Array 24 kHz) onToolCall([{id,name,args}])
//                                                      onInterrupted() onTurnComplete() onGoAway() onClose({clean})
//   await client.connect({token, model, systemInstruction, tools})
//   client.activityStart() / sendAudio(Int16Array 16 kHz) / activityEnd()
//   client.sendToolResponses([{id, name, output}])
//   client.resumeHandle                      last session-resumption handle, passed to the next connect() after a reconnect
//   client.close()
//
// Confirmed against the real Live API on 2026-12-18 (design.md > Changed during the build > First real run): the WebSocket
// path, the token parameter, the setup nesting and every message below. Note the token's own locked setup wins over
// buildSetup(): a setting the session depends on (e.g. realtimeInputConfig) must also be in JarvisTokenService.
export const LIVE_WS_URL = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained"
export const TOKEN_QUERY_PARAM = "access_token"
export const INPUT_MIME = "audio/pcm;rate=16000"

// The first message on the socket. Hold-to-talk means the browser says when the user starts and stops (activityStart /
// activityEnd), so Gemini's own voice-activity detection is switched off.
export function buildSetup({ model, systemInstruction, tools, resumeHandle }) {
  return {
    setup: {
      model: model.startsWith("models/") ? model : `models/${model}`,
      generationConfig: { responseModalities: ["AUDIO"] },
      systemInstruction: { parts: [{ text: systemInstruction }] },
      tools: [{ functionDeclarations: tools }],
      realtimeInputConfig: { automaticActivityDetection: { disabled: true } },
      inputAudioTranscription: {},
      outputAudioTranscription: {},
      sessionResumption: resumeHandle ? { handle: resumeHandle } : {}
    }
  }
}

function toBase64(int16) {
  const bytes = new Uint8Array(int16.buffer, int16.byteOffset, int16.byteLength)
  let binary = ""
  for (let i = 0; i < bytes.length; i += 0x8000) binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000))
  return btoa(binary)
}

function fromBase64(text) {
  const binary = atob(text)
  const bytes = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i)
  return new Int16Array(bytes.buffer, 0, Math.floor(bytes.length / 2))
}

export class GeminiLiveClient {
  constructor(handlers) {
    this.handlers = handlers
    this.resumeHandle = null
    this.closing = false
  }

  // Resolves when Gemini answers the setup (setupComplete); rejects if the socket fails first.
  connect({ token, model, systemInstruction, tools, resumeHandle }) {
    return new Promise((resolve, reject) => {
      let ready = false
      const socket = new WebSocket(`${LIVE_WS_URL}?${TOKEN_QUERY_PARAM}=${encodeURIComponent(token)}`)
      this.socket = socket
      socket.onopen = () => this.send(buildSetup({ model, systemInstruction, tools, resumeHandle: resumeHandle || this.resumeHandle }))
      socket.onmessage = async event => {
        const message = JSON.parse(typeof event.data === "string" ? event.data : await event.data.text())
        if (message.setupComplete && !ready) {
          ready = true
          resolve()
        }
        this.dispatch(message)
      }
      socket.onerror = () => { if (!ready) reject(new Error("socket error")) }
      socket.onclose = event => {
        if (!ready) reject(new Error(`socket closed ${event.code}`))
        else if (!this.closing && this.handlers.onClose) this.handlers.onClose({ clean: event.wasClean, code: event.code })
      }
    })
  }

  dispatch(message) {
    const h = this.handlers
    if (message.sessionResumptionUpdate && message.sessionResumptionUpdate.newHandle) this.resumeHandle = message.sessionResumptionUpdate.newHandle
    if (message.goAway && h.onGoAway) h.onGoAway()
    if (message.toolCall && message.toolCall.functionCalls && h.onToolCall) h.onToolCall(message.toolCall.functionCalls)
    const content = message.serverContent
    if (!content) return
    if (content.interrupted && h.onInterrupted) h.onInterrupted()
    if (content.inputTranscription && content.inputTranscription.text && h.onHeard) h.onHeard(content.inputTranscription.text)
    if (content.outputTranscription && content.outputTranscription.text && h.onSpoken) h.onSpoken(content.outputTranscription.text)
    const parts = (content.modelTurn && content.modelTurn.parts) || []
    parts.forEach(part => { if (part.inlineData && part.inlineData.data && h.onAudio) h.onAudio(fromBase64(part.inlineData.data)) })
    if (content.turnComplete && h.onTurnComplete) h.onTurnComplete()
  }

  send(payload) {
    if (this.socket && this.socket.readyState === WebSocket.OPEN) this.socket.send(JSON.stringify(payload))
  }

  activityStart() { this.send({ realtimeInput: { activityStart: {} } }) }
  activityEnd() { this.send({ realtimeInput: { activityEnd: {} } }) }
  // A typed question (D23). Confirmed against the real Live API on 2026-12-18 (design R10): with automatic activity detection off,
  // `realtimeInput.text` between activityStart and activityEnd is answered like speech.
  sendText(text) {
    this.activityStart()
    this.send({ realtimeInput: { text } })
    this.activityEnd()
  }
  // add-jarvis-slow-brain D45: the checked Spoken text of a deep answer, read word for word. A text turn with no tools asked for: the model
  // gets the script and nothing else from the deep run (X323). The panel compares the transcript it hears with the script afterwards.
  readVerbatim(text) {
    this.sendText(`Read the following aloud exactly, word for word, and say nothing else. Do not add, remove or reorder any word, and do not call any tool: «${text}»`)
  }
  // Context for the model that does not ask for a reply (add-jarvis-slow-brain: the deep dive offer's id). turnComplete false: nothing is answered.
  sendNote(text) {
    this.send({ clientContent: { turns: [{ role: "user", parts: [{ text }] }], turnComplete: false } })
  }
  sendAudio(int16) { this.send({ realtimeInput: { audio: { data: toBase64(int16), mimeType: INPUT_MIME } } }) }

  sendToolResponses(responses) {
    this.send({ toolResponse: { functionResponses: responses.map(r => ({ id: r.id, name: r.name, response: { output: r.output } })) } })
  }

  close() {
    this.closing = true
    if (this.socket) this.socket.close()
  }
}
