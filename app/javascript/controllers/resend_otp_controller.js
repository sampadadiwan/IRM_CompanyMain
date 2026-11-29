// app/javascript/controllers/resend_otp_controller.js
import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
    static targets = ["button", "timer", "form"]
    // waitTime: seconds until the server allows another OTP (0 = now); blocked: the attempt limit is reached
    static values = { waitTime: { type: Number, default: 90 }, blocked: Boolean }

    connect() {
        this.startCooldown()
    }

    handleSubmit(event) {
        event.preventDefault() // Prevent default submission

        this.startCooldown(90)  // The server's wait (KycData::OTP_RESEND_WAIT) restarts with this send
        this.formTarget.submit() // Submit the form manually
    }

    startCooldown(seconds = this.waitTimeValue) {
        if (this.blockedValue) {
            this.buttonTarget.disabled = true
            this.timerTarget.textContent = ""
            return
        }

        let remaining = seconds
        clearInterval(this.interval)
        if (remaining <= 0) {
            this.enableButton()
            return
        }

        this.disableButton(remaining)

        this.interval = setInterval(() => {
            remaining--
            if (remaining <= 0) {
                clearInterval(this.interval)
                this.enableButton()
            } else {
                this.updateTimer(remaining)
            }
        }, 1000)
    }

    disconnect() {
        clearInterval(this.interval)
    }

    disableButton(seconds) {
        this.buttonTarget.disabled = true
        this.updateTimer(seconds)
    }

    updateTimer(remaining) {
        this.timerTarget.textContent = `Resend available in ${remaining}s`
    }

    enableButton() {
        this.buttonTarget.disabled = false
        this.timerTarget.textContent = ""
    }
}
