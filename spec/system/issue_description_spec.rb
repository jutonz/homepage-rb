require "rails_helper"

RSpec.describe "Issue description editor", type: :system do
  def preview_tab
    find("button[role='tab']", text: "Preview")
  end

  def write_tab
    find("button[role='tab']", text: "Write")
  end

  def tab_border(tab)
    computed_style(tab, "borderBottomColor")
  end

  def panel(id)
    find("##{id}", visible: :all)
  end

  def sign_in_and_open_form
    user = create(:user)
    project = create(:issues_project, user:, name: "Homepage")
    login_as(user)
    visit(new_project_issue_path(project))
  end

  it "previews the Markdown and returns to the unchanged text", :js do
    sign_in_and_open_form

    expect(write_tab["aria-selected"]).to eq("true")
    expect(page).to have_css("#issue_description_preview", visible: :hidden)
    write_height = offset_height(panel("issue_description_write"))
    page.execute_script(
      "document.getElementById('issue_description').style.height = '200px'"
    )
    resized = offset_height(panel("issue_description_write"))
    fill_in("Description", with: "# Hi\n\n**bold**")
    preview_tab.click

    expect(page).to have_css("#issue_description_preview h1", text: "Hi")
    expect(resized).to be < write_height
    expect(offset_height(panel("issue_description_preview"))).to eq(resized)
    expect(page).to have_css("#issue_description_preview strong")
    expect(page).not_to have_css("#issue_description_write", visible: :visible)
    expect(preview_tab["aria-selected"]).to eq("true")
    expect(write_tab["aria-selected"]).to eq("false")
    expect(tab_border(preview_tab))
      .not_to eq(tab_border(write_tab))
    expect(tab_border(write_tab)).to eq("rgba(0, 0, 0, 0)")

    write_tab.click

    expect(page).to have_field("Description", with: "# Hi\n\n**bold**")
    expect(page.evaluate_script("document.activeElement.id"))
      .to eq("issue_description")
    expect(page).to have_css("#issue_description_preview", visible: :hidden)
    expect(write_tab["aria-selected"]).to eq("true")
    expect(preview_tab["aria-selected"]).to eq("false")
    expect(tab_border(preview_tab)).to eq("rgba(0, 0, 0, 0)")
    expect(tab_border(write_tab)).not_to eq("rgba(0, 0, 0, 0)")
  end

  it "says there is nothing to preview for a blank description", :js do
    sign_in_and_open_form

    fill_in("Description", with: "  \n ")
    preview_tab.click

    expect(page).to have_content("Nothing to preview.")
  end

  it "sends the CSRF token with the preview request", :js do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true

    begin
      sign_in_and_open_form
      fill_in("Description", with: "**signed**")

      preview_tab.click

      expect(page).to have_css("#issue_description_preview strong")
      expect(page).not_to have_content("Could not load the preview.")
    ensure
      ActionController::Base.allow_forgery_protection = previous
    end
  end

  it "shows the loading and error copy for each way a request ends", :js do
    sign_in_and_open_form
    fill_in("Description", with: "Keep this")
    page.execute_script("window.fetch = () => new Promise(() => {})")

    preview_tab.click

    expect(page).to have_content("Loading preview…")

    write_tab.click
    page.execute_script(
      "window.fetch = () => Promise.reject(new TypeError('x'))"
    )
    preview_tab.click

    expect(page).to have_content("Could not load the preview.")
    expect(page).not_to have_content("Loading preview…")

    write_tab.click
    page.execute_script(<<~JS)
      window.fetch = () =>
        Promise.resolve(new Response("boom", {status: 500}))
    JS
    preview_tab.click

    expect(page).to have_content("Could not load the preview.")
    expect(page).not_to have_content("boom")

    write_tab.click
    page.execute_script(<<~JS)
      window.fetch = (url, options) => {
        window.fetchRedirect = options.redirect
        return Promise.resolve(
          {ok: false, type: "opaqueredirect", text: () => Promise.resolve("")}
        )
      }
    JS
    preview_tab.click

    expect(page).to have_content("Could not load the preview.")
    expect(page.evaluate_script("window.fetchRedirect")).to eq("manual")
    write_tab.click
    expect(page).to have_field("Description", with: "Keep this")
  end

  it "clears the old reply while the next request runs", :js do
    sign_in_and_open_form
    page.execute_script(<<~JS)
      window.calls = 0
      window.fetch = () => {
        window.calls += 1
        if (window.calls > 1) return new Promise(() => {})
        return Promise.resolve(new Response("<p>first</p>"))
      }
    JS

    preview_tab.click

    expect(page).to have_css("#issue_description_preview", text: "first")
    expect(page).not_to have_content("Loading preview…")

    write_tab.click
    preview_tab.click

    expect(page).to have_content("Loading preview…")
    expect(page).not_to have_content("first")
  end

  it "shows only the reply to the newest request", :js do
    sign_in_and_open_form
    page.execute_script(<<~JS)
      window.pending = []
      window.fetch = () =>
        new Promise((resolve, reject) => window.pending.push([resolve, reject]))
    JS

    preview_tab.click
    write_tab.click
    preview_tab.click
    write_tab.click
    preview_tab.click
    expect(page.evaluate_script("window.pending.length")).to eq(3)
    page.execute_script(
      "window.pending[2][0](new Response('<p>newer</p>'))"
    )

    expect(page).to have_css("#issue_description_preview", text: "newer")

    page.execute_script(<<~JS)
      window.pending[0][0]({
        ok: true,
        text: () => Promise.resolve("<p>older</p>").then((html) => {
          window.olderRead = true
          return html
        })
      })
    JS
    page.document.synchronize do
      raise(Capybara::ExpectationNotMet) unless page.evaluate_script(
        "window.olderRead"
      )
    end

    expect(page).to have_css("#issue_description_preview", text: "newer")
    expect(page).not_to have_content("older")

    page.execute_script("window.pending[1][1](new TypeError('late'))")

    expect(page).to have_css("#issue_description_preview", text: "newer")
    expect(page).not_to have_content("Could not load the preview.")
  end

  it "keeps Enter and other shortcut keys from submitting", :js do
    sign_in_and_open_form
    textarea = find("#issue_description")

    textarea.send_keys("one", :enter, "two")

    expect(page).to have_field("Description", with: "one\ntwo")

    page.execute_script(<<~JS)
      window.submits = 0
      document.addEventListener("submit", () => window.submits += 1)
    JS
    textarea.send_keys([:meta, "a"], [:control, "a"])

    expect(page.evaluate_script("window.submits")).to eq(0)

    textarea.send_keys([:meta, :enter])

    expect(page).to have_content("can't be blank")
    expect(page.evaluate_script("window.submits")).to eq(1)
    expect(Issue.count).to eq(0)

    fill_in("Title", with: "Stay here")
    find("#issue_description").send_keys([:control, :enter])

    expect(page).to have_css("h1", text: "Stay here")
    expect(Issue.count).to eq(1)
  end

  it "re-renders a refused Ctrl+Enter through Turbo and keeps Write", :js do
    sign_in_and_open_form
    page.execute_script("window.sameDocument = true")
    fill_in("Description", with: "Keep **this**")

    find("#issue_description").send_keys([:control, :enter])

    expect(page).to have_content("can't be blank")
    expect(page.evaluate_script("window.sameDocument")).to be(true)
    expect(Issue.count).to eq(0)

    preview_tab.click
    expect(page).to have_css("#issue_description_preview strong")
    click_button("Create Issue")

    expect(page).to have_content("can't be blank")
    expect(page).to have_field("Description", with: "Keep **this**")
    expect(write_tab["aria-selected"]).to eq("true")
    expect(page).to have_css("#issue_description_preview", visible: :hidden)
    expect(page).not_to have_css("#issue_description_preview strong")
  end
end
