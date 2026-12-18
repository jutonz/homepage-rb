import { Turbo } from "@hotwired/turbo-rails"

export function refreshPage() {
  Turbo.visit(window.location.href, { action: "replace" })
}
