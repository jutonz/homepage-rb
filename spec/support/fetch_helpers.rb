module FetchHelpers
  def delay_fetch(matching:)
    page.execute_script(<<~JS)
      const matching = #{matching.to_json}
      const original = window.fetch
      window.fetchGates = []
      const count = (name) => {
        const body = document.body.dataset
        body[name] = String(Number(body[name] || 0) + 1)
      }
      window.fetch = (input, init) => {
        if (!String(input.url || input).includes(matching)) {
          return original(input, init)
        }
        count("started")
        return new Promise((resolve) => window.fetchGates.push(resolve))
          .then(() => original(input, init))
          .finally(() => setTimeout(() => count("settled"), 100))
      }
    JS
  end

  def release_fetches
    page.execute_script(<<~JS)
      window.fetchGates.splice(0).forEach((resolve) => resolve())
    JS
  end
end
