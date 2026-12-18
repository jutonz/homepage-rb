import { BaseController } from "controllers/application"
import { refreshPage } from "util/page_refresh"

export default class extends BaseController {
  connect() {
    this.dropped = false
    this.observer = new MutationObserver(() => this.changed())
    this.observer.observe(this.element, {
      attributes: true,
      attributeFilter: ["connected"],
    })
  }

  disconnect() {
    this.observer.disconnect()
  }

  changed() {
    if (this.element.hasAttribute("connected")) {
      if (this.dropped) refreshPage()
      this.dropped = false
    } else {
      this.dropped = true
    }
  }
}
