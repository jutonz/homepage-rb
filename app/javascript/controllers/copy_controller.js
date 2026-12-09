import { BaseController } from "controllers/application"

export default class extends BaseController {
  static values = { value: String, delay: Number, label: String }
  static targets = ["button", "idleIcon", "successIcon", "failureIcon",
    "status"]

  connect() {
    this.show(this.idleIconTarget, this.labelValue, "")
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  async copy() {
    clearTimeout(this.timer)
    try {
      await navigator.clipboard.writeText(this.valueValue)
      this.show(this.successIconTarget, "Copied")
    } catch {
      this.show(this.failureIconTarget, "Copy failed")
    }
    this.timer = setTimeout(() => {
      this.show(this.idleIconTarget, this.labelValue, "")
    }, this.delayValue)
  }

  show(icon, label, status = label) {
    // hidden is an HTMLElement property, so assigning it on an SVGElement
    // sets no attribute.
    for (const target of [this.idleIconTarget, this.successIconTarget,
      this.failureIconTarget]) {
      target.toggleAttribute("hidden", target !== icon)
    }
    this.buttonTarget.setAttribute("aria-label", label)
    this.buttonTarget.setAttribute("title", label)
    this.statusTarget.textContent = status
  }
}
