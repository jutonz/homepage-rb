import { BaseController } from "controllers/application"
import { Turbo } from "@hotwired/turbo-rails"
import {
  shortcutBlocked, plainKey, inCtrlNavigationMenu
} from "util/keyboard"

const SEQUENCE_TIMEOUT_MS = 1000

// Turbo replaces the body on a visit, so a held key outlives the controller
// instance that saw its first press.
let firedCode = null

export default class extends BaseController {
  static targets = [
    "palette", "openIssue", "openProject", "help"
  ]
  static values = {
    newIssueUrl: String,
    issuesUrl: String,
    projectsUrl: String,
    statusMenuTriggerId: String,
    labelMenuTriggerId: String,
    issueIdentifier: String,
    branchName: String
  }

  handle(event) {
    if (event.repeat) {
      if (event.code === firedCode) event.preventDefault()
      return
    }
    firedCode = null
    this.runShortcut(event)
    if (event.defaultPrevented) firedCode = event.code
  }

  runShortcut(event) {
    if (shortcutBlocked(event)) return

    if (this.isPaletteChord(event)) {
      event.preventDefault()
      this.paletteTarget.showModal()
      return
    }

    const copied = this.copyChordValue(event)
    if (copied) {
      event.preventDefault()
      this.copy(copied)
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
      if (prefix === "o" && key === "p") this.openProject()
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
      this.openMenu(this.statusMenuTriggerIdValue)
    } else if (
      key === "l" && !event.shiftKey && this.labelMenuTriggerIdValue
    ) {
      event.preventDefault()
      this.openMenu(this.labelMenuTriggerIdValue)
    } else if ((key === "g" || key === "o") && !event.shiftKey) {
      event.preventDefault()
      this.prefix = key
      this.timer = setTimeout(() => this.endSequence(), SEQUENCE_TIMEOUT_MS)
    }
  }

  openMenu(triggerId) {
    const trigger = document.getElementById(triggerId)
    trigger?.focus()
    trigger?.click()
  }

  openIssue() {
    this.openIssueTarget.showModal()
    this.dispatch("open-issue", { target: this.openIssueTarget })
  }

  openProject() {
    this.openProjectTarget.showModal()
    this.dispatch("open-project", { target: this.openProjectTarget })
  }

  command(event) {
    if (event.command === "--open-issue") {
      this.paletteTarget.close()
      this.openIssue()
    } else if (event.command === "--open-project") {
      this.paletteTarget.close()
      this.openProject()
    }
  }

  closeDialogs() {
    this.element.querySelectorAll("dialog[open]")
      .forEach((dialog) => dialog.close())
  }

  isPaletteChord(event) {
    if (event.altKey || event.shiftKey) return false
    if (event.key.toLowerCase() !== "k") return false
    if (event.metaKey) return true
    return event.ctrlKey && !inCtrlNavigationMenu(event)
  }

  copyChordValue(event) {
    if (event.code !== "Period" || event.altKey) return ""
    if (!event.metaKey && !event.ctrlKey) return ""
    if (this.issueIdentifierValue) {
      return event.shiftKey ? this.branchNameValue : this.issueIdentifierValue
    }
    const card = document.activeElement?.closest("[data-role=issue]")
    if (!card) return ""
    const { branchName, issueIdentifier } = card.dataset
    return event.shiftKey ? branchName : issueIdentifier
  }

  // Safari and Firefox allow writeText only inside a user-activated handler,
  // so it must run before any await.
  async copy(text) {
    try {
      await navigator.clipboard.writeText(text)
      this.flash("notice", `Copied ${text}`)
    } catch {
      this.flash("alert", "Copy failed")
    }
  }

  flash(type, text) {
    this.dispatch("show", {
      target: window, prefix: "flash", detail: { type, text }
    })
  }

  endSequence() {
    clearTimeout(this.timer)
    this.prefix = null
  }
}
