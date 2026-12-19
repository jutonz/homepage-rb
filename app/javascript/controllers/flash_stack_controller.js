import { BaseController } from "controllers/application"

const ALERT_TYPES = ["alert", "error"]
let shown = 0

export default class extends BaseController {
  static targets = ["template", "status", "alert"]

  show({ detail }) {
    const text = detail?.text
    if (typeof text !== "string" || text.trim() === "") return

    const flash = this.templateFor(detail.type)
      .content.firstElementChild.cloneNode(true)
    flash.textContent = text
    // Idiomorph soft-matches an old div with no id to a new div with no id.
    // Without an id, a morph pairs this Flash with a new server Flash,
    // keep() cancels that morph, and the server Flash never shows.
    flash.id = `flash-client-${++shown}`
    flash.dataset.flashOrigin = "client"
    const region = ALERT_TYPES.includes(flash.dataset.flashType)
      ? this.alertTarget
      : this.statusTarget
    region.append(flash)
  }

  keep(event) {
    if (event.target.dataset?.flashOrigin === "client") event.preventDefault()
  }

  templateFor(type) {
    return this.templateTargets.find((template) =>
      template.content.firstElementChild.dataset.flashType === type
    ) ?? this.templateTargets[0]
  }
}
