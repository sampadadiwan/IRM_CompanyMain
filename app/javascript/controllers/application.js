import { Application } from "@hotwired/stimulus"

const application = Application.start()

// Stimulus' debug log (every controller connecting, every action) is off: on large pages it cost about a second of
// main-thread time, in every environment. To see it, run `Stimulus.debug = true` in the browser console.
application.debug = false
window.Stimulus   = application

export { application }
