import { BaseController } from "controllers/application"

const LOADING = "Loading preview…"
const FAILED = "Could not load the preview."
const EMPTY = "Nothing to preview."
const SELECTED = ["border-blue-600", "text-gray-900"]
const UNSELECTED = ["border-transparent", "text-gray-500"]

export default class extends BaseController {
  static targets = [
    "input",
    "writeTab",
    "previewTab",
    "writePanel",
    "previewPanel",
    "status",
    "output",
  ]
  static values = { url: String }

  write() {
    this.select(this.writeTabTarget, this.previewTabTarget)
    this.writePanelTarget.hidden = false
    this.previewPanelTarget.hidden = true
    this.inputTarget.focus()
  }

  async preview() {
    this.select(this.previewTabTarget, this.writeTabTarget)
    this.previewPanelTarget.hidden = false
    this.writePanelTarget.hidden = true
    this.outputTarget.replaceChildren()
    this.showStatus(LOADING)

    this.requestId = (this.requestId || 0) + 1
    const requestId = this.requestId
    const body = new FormData()
    body.append("markdown", this.inputTarget.value)
    const token = document.querySelector("meta[name=csrf-token]")?.content

    try {
      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: { "X-CSRF-Token": token },
        body,
        redirect: "manual",
      })
      if (!response.ok) throw new Error("preview failed")
      const html = await response.text()
      if (requestId !== this.requestId) return

      this.show(html)
    } catch {
      if (requestId !== this.requestId) return

      this.showStatus(FAILED)
    }
  }

  show(html) {
    if (html.trim() === "") return this.showStatus(EMPTY)

    this.statusTarget.hidden = true
    this.outputTarget.innerHTML = html
  }

  showStatus(text) {
    this.statusTarget.textContent = text
    this.statusTarget.hidden = false
  }

  select(selected, other) {
    selected.setAttribute("aria-selected", "true")
    selected.classList.remove(...UNSELECTED)
    selected.classList.add(...SELECTED)
    other.setAttribute("aria-selected", "false")
    other.classList.remove(...SELECTED)
    other.classList.add(...UNSELECTED)
  }
}
