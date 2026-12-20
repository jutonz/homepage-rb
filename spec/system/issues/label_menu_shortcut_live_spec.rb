require "rails_helper"

RSpec.describe "Issue Label menu shortcut after the panel is replaced",
  type: :system do
  def expect_replaced(variable)
    page.document.synchronize do
      connected = page.evaluate_script("window.#{variable}.isConnected")
      raise(Capybara::ExpectationNotMet, "#{variable} kept") if connected
    end
  end

  it "opens with l after a Link change replaces the Properties panel", :js do
    user = create(:user)
    issue = create(:issue, user:)
    other = create(:issue, user:, project: issue.project)
    create(:issues_link, source_issue: issue, target_issue: other)
    login_as(user)
    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    trigger_id = Issues::LabelMenuComponent.trigger_id(issue)
    page.send_keys("l")
    expect(page).to have_field("Filter labels", focused: true)
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter labels")
    page.execute_script(
      "window.oldTrigger = document.getElementById('#{trigger_id}')"
    )
    accept_confirm("Remove the link to #{other.identifier}?") do
      click_button("Remove link to #{other.identifier}")
    end
    expect_replaced("oldTrigger")
    find("h1").click

    page.send_keys("l")

    expect(page).to have_field("Filter labels", focused: true)
  end
end
