// Jarvis audio worklet (add-jarvis-voice-spike task 4.3). Two processors, no Gemini knowledge:
//   jarvis-capture   microphone -> 16 kHz mono 16-bit PCM chunks (20 ms) posted to the page, as Gemini Live wants it in
//   jarvis-playback  24 kHz mono 16-bit PCM from the page -> the speakers; { flush: true } empties the queue at once
//                    (interruption: Jarvis stops mid-word instead of finishing what was buffered)
// Served as a plain file from public/ because an AudioWorklet module is loaded by URL, not through the importmap.

class JarvisCapture extends AudioWorkletProcessor {
  constructor() {
    super()
    this.ratio = sampleRate / 16000 // input samples per output sample (3 at 48 kHz)
    this.pos = 0
    this.sum = 0
    this.count = 0
    this.out = new Int16Array(320) // 20 ms at 16 kHz
    this.filled = 0
  }

  process(inputs) {
    const channel = inputs[0] && inputs[0][0]
    if (!channel) return true
    for (let i = 0; i < channel.length; i++) {
      // Averaging the input samples that fall into one output sample is a cheap low-pass: fine for speech recognition
      this.sum += channel[i]
      this.count += 1
      this.pos += 1
      if (this.pos >= this.ratio) {
        this.pos -= this.ratio
        const sample = Math.max(-1, Math.min(1, this.sum / this.count))
        this.out[this.filled++] = sample < 0 ? sample * 0x8000 : sample * 0x7fff
        this.sum = 0
        this.count = 0
        if (this.filled === this.out.length) {
          const chunk = this.out.slice()
          this.port.postMessage(chunk.buffer, [chunk.buffer])
          this.filled = 0
        }
      }
    }
    return true
  }
}

class JarvisPlayback extends AudioWorkletProcessor {
  constructor() {
    super()
    this.step = 24000 / sampleRate // input samples consumed per output sample
    this.queue = [] // Float32Array chunks at 24 kHz
    this.index = 0 // fractional position inside queue[0]
    this.port.onmessage = ({ data }) => {
      if (data && data.flush) {
        this.queue = []
        this.index = 0
      } else if (data && data.pcm) {
        const pcm = new Int16Array(data.pcm)
        const floats = new Float32Array(pcm.length)
        for (let i = 0; i < pcm.length; i++) floats[i] = pcm[i] / 0x8000
        this.queue.push(floats)
      }
    }
  }

  process(_inputs, outputs) {
    const out = outputs[0][0]
    for (let n = 0; n < out.length; n++) {
      const chunk = this.queue[0]
      if (!chunk) {
        out[n] = 0
        continue
      }
      const i0 = Math.floor(this.index)
      const s0 = chunk[i0]
      const next = i0 + 1 < chunk.length ? chunk[i0 + 1] : this.queue[1] ? this.queue[1][0] : s0
      out[n] = s0 + (next - s0) * (this.index - i0)
      this.index += this.step
      while (this.queue[0] && this.index >= this.queue[0].length) {
        this.index -= this.queue[0].length
        this.queue.shift()
      }
    }
    return true
  }
}

registerProcessor("jarvis-capture", JarvisCapture)
registerProcessor("jarvis-playback", JarvisPlayback)
