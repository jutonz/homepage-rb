import { BaseController } from "controllers/application"

export default class extends BaseController {
  submit(event) {
    if (event.key !== "Enter") return
    if (!event.metaKey && !event.ctrlKey) return

    event.preventDefault()
    this.element.requestSubmit()
  }
}
