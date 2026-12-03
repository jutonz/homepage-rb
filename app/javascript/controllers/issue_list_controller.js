import { BaseController } from "controllers/application"
import { shortcutBlocked, plainKey } from "util/keyboard"

export default class extends BaseController {
  static targets = ["row"]

  move(event) {
    if (shortcutBlocked(event) || event.shiftKey) return

    const key = plainKey(event)
    if (key !== "j" && key !== "k") return
    if (this.rowTargets.length === 0) return

    event.preventDefault()
    const last = this.rowTargets.length - 1
    const index = this.rowTargets.indexOf(document.activeElement)
    if (index === -1) {
      this.rowTargets[0].focus()
    } else if (key === "j") {
      this.rowTargets[Math.min(index + 1, last)].focus()
    } else {
      this.rowTargets[Math.max(index - 1, 0)].focus()
    }
  }
}
