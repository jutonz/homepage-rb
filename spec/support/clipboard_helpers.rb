module ClipboardHelpers
  def grant_clipboard
    playwright.context.grant_permissions(
      ["clipboard-read", "clipboard-write"]
    )
  end

  def clipboard
    playwright.evaluate("() => navigator.clipboard.readText()")
  end

  def record_clipboard_writes
    page.execute_script(<<~JS)
      window.__writes = []
      const writeText = navigator.clipboard.writeText.bind(navigator.clipboard)
      navigator.clipboard.writeText = (text) => {
        window.__writes.push(text)
        return writeText(text)
      }
    JS
  end

  def clipboard_writes = page.evaluate_script("window.__writes")
end
