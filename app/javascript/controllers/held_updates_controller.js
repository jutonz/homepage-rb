import { BaseController } from "controllers/application"

export default class extends BaseController {
  connect() {
    this.held = []
  }

  hold(event) {
    const stream = event.target
    if (stream.target !== this.element.id) return
    if (!this.element.querySelector(":popover-open")) return

    event.preventDefault()
    this.held.push([stream, event.detail.render])
  }

  async release(event) {
    if (event.newState !== "closed") return
    if (this.element.querySelector(":popover-open")) return

    const held = this.held
    this.held = []
    // Turbo has already removed the stream element. It still renders,
    // because it finds its target through ownerDocument.
    for (const [stream, render] of held) await render(stream)
  }
}
