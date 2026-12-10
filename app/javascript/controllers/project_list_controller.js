import { BaseController } from "controllers/application"
import { shortcutBlocked, plainKey } from "util/keyboard"

export default class extends BaseController {
  static targets = ["project"]

  navigate(event) {
    if (shortcutBlocked(event) || event.shiftKey) return

    const key = plainKey(event)
    if (key !== "j" && key !== "k") return

    event.preventDefault()
    const projects = this.projectTargets
    const index = projects.indexOf(document.activeElement)
    if (index === -1) {
      projects[0]?.focus()
      return
    }
    projects[key === "j" ? index + 1 : index - 1]?.focus()
  }
}
