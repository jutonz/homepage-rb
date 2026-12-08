import { BaseController } from "controllers/application"
import { Turbo } from "@hotwired/turbo-rails"
import { shortcutBlocked, plainKey } from "util/keyboard"

const SEQUENCE_TIMEOUT_MS = 1000

export default class extends BaseController {
  static targets = ["palette", "help"]
  static values = {
    newIssueUrl: String,
    issuesUrl: String,
    projectsUrl: String
  }

  handle(event) {
    if (shortcutBlocked(event)) return

    if (this.isPaletteChord(event)) {
      event.preventDefault()
      this.paletteTarget.showModal()
      return
    }

    const key = plainKey(event)
    if (key === null) return

    if (this.pendingG) {
      this.endSequence()
      event.preventDefault()
      if (key === "i") Turbo.visit(this.issuesUrlValue)
      if (key === "p") Turbo.visit(this.projectsUrlValue)
      return
    }

    if (key === "?") {
      event.preventDefault()
      this.helpTarget.showModal()
    } else if (key === "c" && !event.shiftKey && this.newIssueUrlValue) {
      event.preventDefault()
      Turbo.visit(this.newIssueUrlValue)
    } else if (key === "g" && !event.shiftKey) {
      event.preventDefault()
      this.pendingG = setTimeout(() => this.endSequence(), SEQUENCE_TIMEOUT_MS)
    }
  }

  isPaletteChord(event) {
    return (event.metaKey || event.ctrlKey) && !event.altKey &&
      !event.shiftKey && event.key.toLowerCase() === "k"
  }

  endSequence() {
    clearTimeout(this.pendingG)
    this.pendingG = null
  }
}
