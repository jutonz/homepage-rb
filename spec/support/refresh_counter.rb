module RefreshCounter
  def count_refreshes
    pw.add_init_script(script: <<~JS)
      window.refreshes = 0
      document.addEventListener("turbo:visit", (event) => {
        if (event.detail.action === "replace") window.refreshes += 1
      })
    JS
  end

  def refreshes = page.evaluate_script("window.refreshes")
end
