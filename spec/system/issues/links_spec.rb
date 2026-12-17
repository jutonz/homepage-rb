require "rails_helper"

RSpec.describe "Issue links", type: :system do
  def mark_body
    page.execute_script("document.body.dataset.marker = 'same body'")
  end

  def body_marker
    page.evaluate_script("document.body.dataset.marker")
  end

  def search_for(text)
    wait_for_stimulus("auto-submit-form")
    fill_in("Find an Issue to link", with: text)
  end

  def wait_past_debounce
    page.evaluate_script(<<~JS)
      new Promise((done) => {
        const form = document.querySelector("#issue_links form")
        const controller = window.Stimulus.getControllerForElementAndIdentifier(
          form, "auto-submit-form"
        )
        setTimeout(done, controller.timeoutDuration() + 100)
      })
    JS
    wait_for_turbo
  end

  it "adds, refuses and removes a link in place", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Searchable")
    login_as(user)

    visit(issue_path(current))
    mark_body
    search_for("se")
    select("Related", from: "Link type")
    wait_past_debounce
    expect(page).not_to have_css("#issue_link_search_results button")
    search_for("sea")
    within("#issue_link_search_results") do
      expect(page).to have_button("#{other.identifier} Searchable")
    end
    select("Blocked by", from: "Link type")
    expect(page).to have_css(
      "#issue_link_search_results input[name='link[type]']" \
        "[value='blocked_by']",
      visible: :all
    )
    click_button("#{other.identifier} Searchable")

    within("#issue_links") do
      expect(page).to have_css("h3", text: "Blocked by")
      expect(page).to have_css("li", text: "#{other.identifier} Searchable")
      expect(page).to have_field("Find an Issue to link", with: "")
      expect(page).not_to have_css("#issue_link_search_results button")
    end
    expect(page).to have_css("#issue_properties", count: 1)
    expect(page).to have_css("#properties_issue_#{current.id}", count: 1)
    expect(page).to have_css(
      "#properties_issue_#{current.id} > #issue_properties", count: 1
    )
    expect(body_marker).to eq("same body")

    search_for("sea")
    click_button("#{other.identifier} Searchable")
    expect(page).to have_css(
      "[data-flash-type='alert']",
      text: "Issue already has a link of this type"
    )

    mark_body
    click_button("Remove link to #{other.identifier}")
    within("#issue_links") do
      expect(page).not_to have_css("h3", text: "Blocked by")
      expect(page).not_to have_content(other.identifier)
    end
    expect(body_marker).to eq("same body")
  end
end
