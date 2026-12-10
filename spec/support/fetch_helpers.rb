module FetchHelpers
  def delay_fetch(matching:)
    page.execute_script(<<~JS)
      const matching = #{matching.to_json}
      const original = window.fetch
      const count = (name) => {
        const body = document.body.dataset
        body[name] = String(Number(body[name] || 0) + 1)
      }
      window.fetch = (input, init) => {
        if (!String(input.url || input).includes(matching)) {
          return original(input, init)
        }
        count("started")
        return new Promise((resolve) => setTimeout(resolve, 600))
          .then(() => original(input, init))
          .finally(() => setTimeout(() => count("settled"), 100))
      }
    JS
  end
end
