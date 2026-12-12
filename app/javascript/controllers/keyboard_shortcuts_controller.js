import { BaseController } from "controllers/application"
import { Turbo } from "@hotwired/turbo-rails"
import { shortcutBlocked, plainKey } from "util/keyboard"

const SEQUENCE_TIMEOUT_MS = 1000

export default class extends BaseController {
  static targets = ["palette", "openIssue", "help"]
  static values = {
    newIssueUrl: String,
    issuesUrl: String,
    projectsUrl: String,
    statusMenuTriggerId: String
  }

  handle(event) {
    if (shortcutBlocked(event)) return

    if (this.isPaletteChord(event)) {
      event.preventDefault()
      this.paletteTarget.showModal()
      return
    }

    if (this.prefix && event.key === "Shift") return

    const key = plainKey(event)
    if (key === null) return

    if (this.prefix) {
      const prefix = this.prefix
      this.endSequence()
      event.preventDefault()
      if (prefix === "g" && key === "i") Turbo.visit(this.issuesUrlValue)
      if (prefix === "g" && key === "p") Turbo.visit(this.projectsUrlValue)
      if (prefix === "o" && key === "i") this.openIssue()
      return
    }

    if (key === "?") {
      event.preventDefault()
      this.helpTarget.showModal()
    } else if (key === "c" && !event.shiftKey && this.newIssueUrlValue) {
      event.preventDefault()
      Turbo.visit(this.newIssueUrlValue)
    } else if (
      key === "s" && !event.shiftKey && this.statusMenuTriggerIdValue
    ) {
      event.preventDefault()
      const trigger = document.getElementById(this.statusMenuTriggerIdValue)
      trigger?.focus()
      trigger?.click()
    } else if ((key === "g" || key === "o") && !event.shiftKey) {
      event.preventDefault()
      this.prefix = key
      this.timer = setTimeout(() => this.endSequence(), SEQUENCE_TIMEOUT_MS)
    }
  }

  openIssue() {
    this.openIssueTarget.showModal()
    this.dispatch("open-issue", { target: this.openIssueTarget })
  }

  isPaletteChord(event) {
    return (event.metaKey || event.ctrlKey) && !event.altKey &&
      !event.shiftKey && event.key.toLowerCase() === "k"
  }

  endSequence() {
    clearTimeout(this.timer)
    this.prefix = null
  }
}
