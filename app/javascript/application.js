// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import "util/place_card"

import * as ActiveStorage from "@rails/activestorage"
ActiveStorage.start()


import "trix"
import "@rails/actiontext"

// Turbo morphs a 422 re-render of the same page. The morph removes the
// toolbar that Trix builds in the browser and empties the editor. A morph
// also empties the comment textarea and resets its Write and Preview tabs,
// so that editor is skipped too. The rest of the form morphs, so a refresh
// clears a stale error.
document.addEventListener("turbo:before-morph-element", (event) => {
  if (
    event.target.matches?.(
      "trix-editor, trix-toolbar, " +
        "[data-comment-draft] [data-controller~='markdown-preview']"
    )
  ) {
    event.preventDefault()
  }
})
