require "rails_helper"

RSpec.describe "Reordering Issues", type: :system do
  def seed(count = 3)
    user = create(:user)
    project = create(
      :issues_project, :with_issues, user:, key: "ORD", issues_count: count
    )
    login_as(user)
    project
  end

  def open_list(project, **params)
    visit(project_path(project, **params))
    wait_for_stimulus("issue-list")
  end

  def numbers
    all("[data-role=issue]").map { it.text[/ORD-(\d+)/, 1].to_i }
  end

  def focused_number
    text = page.evaluate_script("document.activeElement.textContent")
    text[/ORD-(\d+)/, 1].to_i
  end

  def position_order(project)
    project.issues.order(:position).map(&:number)
  end

  def intercept(&handler)
    page.driver.with_playwright_page do |pw|
      pw.route("**/issues/*/position", handler)
    end
  end

  def forward(requests)
    ->(route, request) {
      requests << request.post_data
      route.continue
    }
  end

  def settled(expected, within: 5)
    value = yield
    deadline = Time.current + within
    while value != expected && Time.current < deadline
      sleep(0.05)
      value = yield
    end
    value
  end

  def track_fetches
    page.execute_script(<<~JS)
      window.__inflight = 0
      window.__peak = 0
      const original = window.fetch
      window.fetch = (...args) => {
        window.__inflight += 1
        window.__peak = Math.max(window.__peak, window.__inflight)
        return original(...args).finally(() => { window.__inflight -= 1 })
      }
    JS
  end

  def count_turbo_loads
    page.execute_script(<<~JS)
      window.__loads = 0
      document.addEventListener("turbo:load", () => { window.__loads += 1 })
    JS
  end

  def turbo_loads
    page.evaluate_script("window.__loads")
  end

  def next_frames
    page.evaluate_script(
      "new Promise((resolve) => requestAnimationFrame(" \
      "() => requestAnimationFrame(resolve)))"
    )
  end

  def peak_fetches
    page.evaluate_script("window.__peak")
  end

  def alt(key)
    page.send_keys([:alt, key])
  end

  def list_markup
    page.evaluate_script(
      "document.querySelector('[data-controller=issue-list]').innerHTML"
    )
  end

  def dispatch_arrow(target_script, **modifiers)
    options = {key: "ArrowDown", altKey: true, bubbles: true, cancelable: true}
      .merge(modifiers)
    page.evaluate_script(
      "#{target_script}.dispatchEvent(" \
      "new KeyboardEvent('keydown', #{options.to_json}))"
    )
  end

  it "moves the focused Issue up and down and keeps both after a reload",
    :js do
    project = seed
    open_list(project)
    page.send_keys("j", "j", "j")
    expect(focused_number).to eq(1)

    alt(:up)
    alt(:up)

    expect(numbers).to eq([1, 3, 2])
    expect(focused_number).to eq(1)
    expect(settled([1, 3, 2]) { position_order(project) }).to eq([1, 3, 2])
    visit(project_path(project))
    expect(numbers).to eq([1, 3, 2])
    wait_for_stimulus("issue-list")
    page.send_keys("j")
    expect(focused_number).to eq(1)
    alt(:down)
    expect(numbers).to eq([3, 1, 2])
    expect(focused_number).to eq(1)
    expect(settled([3, 1, 2]) { position_order(project) }).to eq([3, 1, 2])
    visit(project_path(project))
    expect(numbers).to eq([3, 1, 2])
  end

  it "swaps the rows before the server answers", :js do
    project = seed
    open_list(project)
    release = Queue.new
    intercept { |route, _request|
      release.pop
      route.continue
    }
    page.send_keys("j", "j")

    alt(:down)

    expect(numbers).to eq([3, 1, 2])
    expect(position_order(project)).to eq([3, 2, 1])
    release << true
    expect(settled([3, 1, 2]) { position_order(project) }).to eq([3, 1, 2])
  end

  it "swaps back and shows a flash when the server refuses", :js do
    project = seed
    open_list(project)
    intercept { |route, _request| route.fulfill(status: 422, body: "") }
    page.send_keys("j", "j")

    alt(:down)

    expect(page).to have_css(
      "[data-role=flash]", text: "Could not move the Issue."
    )
    expect(numbers).to eq([3, 2, 1])
    expect(focused_number).to eq(2)
    expect(position_order(project)).to eq([3, 2, 1])
  end

  it "swaps back and shows a flash when the request fails", :js do
    project = seed
    open_list(project)
    intercept { |route, _request| route.abort }
    page.send_keys("j", "j")

    alt(:down)

    expect(page).to have_css(
      "[data-role=flash]", text: "Could not move the Issue."
    )
    expect(numbers).to eq([3, 2, 1])
    expect(focused_number).to eq(2)
  end

  it "sends fast presses one at a time in order", :js do
    project = seed(4)
    open_list(project)
    bodies = []
    track_fetches
    intercept { |route, request|
      bodies << request.post_data
      sleep(0.3)
      route.continue
    }
    page.send_keys("j", "j", "j", "j")

    alt(:up)
    alt(:up)
    alt(:up)

    expect(numbers).to eq([1, 4, 3, 2])
    expect(settled([1, 4, 3, 2]) { position_order(project) })
      .to eq([1, 4, 3, 2])
    expect(peak_fetches).to eq(1)
    expect(bodies.size).to eq(3)
  end

  it "returns to the confirmed order and drops later presses on failure",
    :js do
    project = seed(4)
    open_list(project)
    calls = []
    intercept { |route, request|
      calls << request.post_data
      if calls.size == 1
        route.continue
      else
        route.fulfill(status: 422, body: "")
      end
    }
    page.send_keys("j", "j", "j", "j")

    alt(:up)
    alt(:up)
    alt(:up)

    expect(page).to have_css(
      "[data-role=flash]", text: "Could not move the Issue."
    )
    expect(numbers).to eq([4, 3, 1, 2])
    expect(focused_number).to eq(1)
    expect(calls.size).to eq(2)
    expect(position_order(project)).to eq([4, 3, 1, 2])
  end

  it "moves the last row of a page onto the next page", :js do
    project = seed(21)
    open_list(project)
    page.send_keys(*(["j"] * 20))
    expect(focused_number).to eq(2)

    alt(:down)

    expect(settled(1) { numbers.last }).to eq(1)
    expect(focused_number).to eq(1)
    expect(position_order(project).last).to eq(2)
    visit(project_path(project, page: 2))
    expect(numbers).to eq([2])
  end

  it "moves the first row of a later page onto the previous page", :js do
    project = seed(21)
    open_list(project, page: 2)
    page.send_keys("j")
    expect(focused_number).to eq(1)

    alt(:up)

    expect(settled([2]) { numbers }).to eq([2])
    expect(focused_number).to eq(2)
    visit(project_path(project))
    expect(numbers.last).to eq(1)
  end

  it "keeps focus on the new last row after two edge moves in a row", :js do
    project = seed(22)
    open_list(project)
    page.send_keys(*(["j"] * 20))
    expect(focused_number).to eq(3)

    alt(:down)
    expect(page).to have_no_css("[data-role=issue]", text: /ORD-3\b/)
    expect(focused_number).to eq(2)
    alt(:down)
    expect(page).to have_no_css("[data-role=issue]", text: /ORD-2\b/)

    expect(numbers.last).to eq(3)
    expect(focused_number).to eq(3)
  end

  it "focuses the new first row after an up edge move on a full page",
    :js do
    project = seed(23)
    open_list(project, page: 2)
    page.send_keys("j")
    expect(focused_number).to eq(3)

    alt(:up)

    expect(settled([4, 2, 1]) { numbers }).to eq([4, 2, 1])
    expect(focused_number).to eq(4)
  end

  it "keeps focus on the moved row in a swap after an edge move", :js do
    project = seed(22)
    open_list(project)
    page.send_keys(*(["j"] * 20))
    alt(:down)
    expect(page).to have_no_css("[data-role=issue]", text: /ORD-3\b/)
    page.send_keys("k")
    expect(focused_number).to eq(4)
    count_turbo_loads

    alt(:up)

    expect(settled(17) { numbers.index(4) }).to eq(17)
    expect(settled(17) { position_order(project).index(4) })
      .to eq(17)
    next_frames
    expect(settled(1, within: 1) { turbo_loads }).to eq(0)
    expect(focused_number).to eq(4)
  end

  it "leaves focus alone on a later Turbo visit after an edge move", :js do
    project = seed(21)
    open_list(project)
    page.send_keys(*(["j"] * 20))
    alt(:down)
    expect(page).to have_no_css("[data-role=issue]", text: /ORD-2\b/)

    click_on("Next")

    expect(page).to have_css("[data-role=issue]", text: /ORD-2\b/)
    role = page.evaluate_script("document.activeElement.dataset.role || ''")
    expect(role).not_to eq("issue")
  end

  it "ignores a press while a page-edge move is pending", :js do
    project = seed(21)
    open_list(project)
    release = Queue.new
    requests = []
    intercept { |route, request|
      requests << request.post_data
      release.pop
      route.continue
    }
    page.send_keys(*(["j"] * 20))
    expect(focused_number).to eq(2)
    alt(:down)
    expect(settled(1) { requests.size }).to eq(1)

    alt(:up)

    expect(numbers.last(2)).to eq([3, 2])
    expect(requests.size).to eq(1)
    release << true
    expect(page).to have_no_css("[data-role=issue]", text: /ORD-2\b/)
    expect(position_order(project).last).to eq(2)
  end

  it "focuses the new last row after an edge move that a press outran",
    :js do
    project = seed(21)
    open_list(project)
    release = Queue.new
    intercept { |route, _request|
      release.pop
      route.continue
    }
    page.send_keys(*(["j"] * 20))
    alt(:down)
    page.send_keys("k")
    expect(focused_number).to eq(3)

    release << true

    expect(page).to have_no_css("[data-role=issue]", text: /ORD-2\b/)
    expect(settled(1) { focused_number }).to eq(1)
  end

  it "focuses the new first row after an edge move that a press outran",
    :js do
    project = seed(23)
    open_list(project, page: 2)
    release = Queue.new
    intercept { |route, _request|
      release.pop
      route.continue
    }
    page.send_keys("j")
    alt(:up)
    page.send_keys("j")
    expect(focused_number).to eq(2)

    release << true

    expect(settled([4, 2, 1]) { numbers }).to eq([4, 2, 1])
    expect(settled(4) { focused_number }).to eq(4)
  end

  it "unlocks after a refused page-edge move", :js do
    project = seed(21)
    open_list(project)
    calls = []
    intercept { |route, request|
      calls << request.post_data
      if calls.size == 1
        route.fulfill(status: 422, body: "")
      else
        route.continue
      end
    }
    page.send_keys(*(["j"] * 20))
    expect(focused_number).to eq(2)

    alt(:down)

    expect(page).to have_css(
      "[data-role=flash]", text: "Could not move the Issue."
    )
    expect(numbers.last(2)).to eq([3, 2])
    expect(focused_number).to eq(2)
    expect(position_order(project).last).to eq(1)
    alt(:up)
    expect(numbers.last(2)).to eq([2, 3])
    expect(settled(2) { calls.size }).to eq(2)
    expect(settled([2, 3, 1]) { position_order(project).last(3) })
      .to eq([2, 3, 1])
  end

  it "sends the CSRF token with a move", :js do
    project = seed
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    begin
      open_list(project)
      page.send_keys("j", "j")
      alt(:down)

      expect(settled([3, 1, 2]) { position_order(project) }).to eq([3, 1, 2])
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
  end

  it "ignores presses that cannot move an Issue", :js do
    project = seed
    open_list(project)
    requests = []
    intercept(&forward(requests))
    markup = list_markup

    alt(:down)
    alt(:up)
    expect(list_markup).to eq(markup)
    page.send_keys("j")
    alt(:up)
    page.send_keys("j")
    page.send_keys(:down)
    page.send_keys([:alt, :shift, :down])
    page.send_keys([:alt, :meta, :down])
    page.send_keys([:alt, :control, :down])
    page.execute_script(<<~JS)
      const field = document.createElement("input")
      field.id = "scratch-field"
      document.body.appendChild(field)
    JS
    typed = dispatch_arrow("document.getElementById('scratch-field')")
    page.send_keys("?")
    expect(page).to have_css("dialog[open]")
    alt(:down)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    alt(:down)

    expect(typed).to be(true)
    expect(requests).to eq([])
    expect(numbers).to eq([3, 2, 1])
    expect(list_markup).to eq(markup)
  end

  it "cancels the key event of a handled press", :js do
    project = seed
    open_list(project)
    requests = []
    intercept(&forward(requests))
    page.send_keys("j", "j")

    handled = dispatch_arrow("document.activeElement", key: "ArrowUp")

    expect(handled).to be(false)
    expect(numbers).to eq([2, 3, 1])
    expect(settled(1) { requests.size }).to eq(1)
  end
end
