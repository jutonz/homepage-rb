import { BaseController } from "controllers/application"

export default class extends BaseController {
  connect() {
    const time = new Date(this.element.getAttribute("datetime"))

    this.element.title = new Intl.DateTimeFormat(undefined, {
      year: "numeric",
      month: "short",
      day: "numeric",
      hour: "numeric",
      minute: "2-digit",
      timeZoneName: "short"
    }).format(time)
  }
}
