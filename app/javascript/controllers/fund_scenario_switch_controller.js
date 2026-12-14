import { Controller } from "@hotwired/stimulus"

// Scenario Studio: submits the include/exclude switch of an assumption as soon as it is flipped.
export default class extends Controller {
  submit() {
    this.element.requestSubmit()
  }
}
