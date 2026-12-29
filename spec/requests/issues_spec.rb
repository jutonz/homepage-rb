require "rails_helper"

RSpec.describe IssuesController do
  def crumbs
    page.all("div.text-md a").map { [it.text, it[:href]] }
  end

  def progress
    page.find("[data-sub-issue-progress]").text.squish
  end

  def panel
    page.find("aside[aria-label='Properties panel']")
  end

  def main_column
    page.find("div[class~='lg:col-span-3']")
  end

  describe "index" do
    it "returns not found" do
      user = create(:user)
      login_as(user)

      get("/issues")

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "new" do
    it "redirects a signed-out visitor to sign in" do
      project = create(:issues_project)

      get(new_project_issue_path(project))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders the form for a project I own" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Beta")
      login_as(user)

      get(new_project_issue_path(project))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "New Issue")
      expect(crumbs).to eq(
        [
          ["Home", home_path],
          ["Projects", projects_path],
          ["Beta", project_path(project)]
        ]
      )
      expect(page).to have_field("Title")
      expect(page.find("form.simple_form")[:action])
        .to eq(project_issues_path(project))
    end

    it "selects Backlog and fills nothing when no issue param is given" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(new_project_issue_path(project))

      expect(response).to be_successful
      expect(page).to have_select("Status", selected: "Backlog")
      expect(page.find("#issue_title").value).to be_blank
      expect(page.find("#issue_pr_url").value).to be_blank
      expect(page.find("#issue_description").value).to be_blank
    end

    it "selects the status of the issue param, for each status" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      selected = Issue.statuses.map { |key, label|
        get(new_project_issue_path(project, issue: {status: key}))
        [response.status, page.find("#issue_status").value, label]
      }

      expect(selected).to eq(
        Issue.statuses.map { |key, label| [200, key, label] }
      )
      expect(page).to have_select("Status", selected: "Cancelled")
    end

    it "selects Backlog for an unknown or blank status" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(new_project_issue_path(project, issue: {status: "bogus"}))
      unknown = [response.status, page.find("#issue_status").value]
      get(new_project_issue_path(project, issue: {status: ""}))
      blank = [response.status, page.find("#issue_status").value]

      expect(unknown).to eq([200, "backlog"])
      expect(blank).to eq([200, "backlog"])
    end

    it "fills the title, description and pull request URL" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      issue = {title: "Fix it", description: "Why", pr_url: "https://x.test/1"}

      get(new_project_issue_path(project, issue:))

      expect(page).to have_field("Title", with: "Fix it")
      expect(page).to have_field("Pull request URL", with: "https://x.test/1")
      expect(page.find("#issue_description").value.strip).to eq("Why")
    end

    it "shows a title that holds HTML as literal text" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(new_project_issue_path(project, issue: {title: "<b>x</b>"}))

      expect(page).to have_field("Title", with: "<b>x</b>")
      expect(page).not_to have_css("form b")
      expect(response.body).to include("&lt;b&gt;x&lt;/b&gt;")
    end

    it "creates no issue when it opens a pre-filled form" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      issue = {status: "ready", title: "Fix it"}

      get(new_project_issue_path(project, issue:))

      expect(page).to have_field("Title", with: "Fix it")
      expect(page).to have_select("Status", selected: "Ready")
      expect(Issue.count).to eq(0)
    end

    it "ignores a project_id in the issue param" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      login_as(user)
      issue = {title: "Fix it", project_id: other.id}

      get(new_project_issue_path(project, issue:))

      expect(page).to have_field("Title", with: "Fix it")
      expect(page.find("form.simple_form")[:action])
        .to eq(project_issues_path(project))
      expect(page).to have_no_css("[name='issue[project_id]']")
    end

    it "gives not found for a project of another user" do
      me, them = create_pair(:user)
      theirs = create(:issues_project, user: them)
      login_as(me)

      get(new_project_issue_path(theirs))

      expect(response).to have_http_status(:not_found)
    end

    it "gives not found for a project that does not exist" do
      login_as(create(:user))

      get(new_project_issue_path(project_id: 0))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "create" do
    it "sends a Live update that puts the new Card first in its column" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      older = create(:issue, user:, project:, status: :ready)
      login_as(user)
      params = {
        issue: {title: "<b>&", status: "ready", project_id: project.id}
      }

      post(project_issues_path(project), params:)

      issue = Issue.find_by!(title: "<b>&")
      update = card_update(user)
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
      expect(response).to redirect_to(issue_path(issue))
      expect(update["action"]).to eq("place_card")
      expect(update["target"])
        .to eq(Issues::BoardComponent.column_id(project, "ready"))
      expect(update["board"]).to eq(Issues::BoardComponent.target_id(project))
      expect(update["previous-card"]).to be_nil
      expect(issue.position).to be < older.position
      expect(update.card).to have_text("<b>&")
      expect(update.card).to have_no_css("b")
      expect(live_updates(other)).to be_empty
    end

    it "puts a Card of the default status in the Backlog column" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      post(project_issues_path(project), params: {issue: {title: "Fix"}})

      update = card_update(user)
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
      expect(response).to have_http_status(:found)
      expect(update["target"])
        .to eq(Issues::BoardComponent.column_id(project, "backlog"))
    end

    it "shows no blocked indicator on the new Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      post(project_issues_path(project), params: {issue: {title: "Fix"}})

      card = card_update(user).card
      expect(response).to have_http_status(:found)
      expect(card).to have_text("Fix")
      expect(card).to have_no_css("[data-role=blocked-indicator]")
    end

    it "sends no Live update when the Issue is refused" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      allow(Rails.logger).to receive(:warn)

      post(project_issues_path(project), params: {issue: {title: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issue.count).to eq(0)
      expect(live_updates(user)).to be_empty
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "creates the Issue and redirects when the broadcast raises" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(project_issues_path(project), params: {issue: {title: "Fix"}})

      issue = Issue.find_by!(title: "Fix")
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully created.")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "redirects a signed-out visitor and creates nothing" do
      project = create(:issues_project)
      params = {issue: {title: "Nope"}}

      post(project_issues_path(project), params:)

      expect(response).to redirect_to(new_session_path)
      expect(Issue.count).to eq(0)
    end

    it "creates an issue for the current user" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {
        issue: {
          title: "Fix it",
          description: "**Bold**\r\ntext\rend"
        }
      }

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully created.")
      expect(issue.user).to eq(user)
      expect(issue.project).to eq(project)
      expect(issue.title).to eq("Fix it")
      expect(issue.description).to eq("**Bold**\ntext\nend")
    end

    it "shows the created entry first on the new Issue's page" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(project_issues_path(project), params:)
      follow_redirect!

      issue = Issue.last
      entry = issue.activity_entries.sole
      items = page.all("#issue_timeline ol > li").map { it.text.squish }
      expect(entry).to have_attributes(
        kind: "created", api_token_name: nil, created_at: issue.created_at
      )
      expect(items.size).to eq(1)
      expect(items.first).to start_with("Created the Issue")
      expect(items.first).not_to include("via")
      expect(page).to have_no_text("No activity yet.")
    end

    it "creates an issue in a column plus with only a created entry" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      login_as(user)
      params = {
        issue: {title: "Fix it", status: "ready", project_id: other.id}
      }

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect([issue.project, issue.status]).to eq([project, "ready"])
      expect(entries(issue)).to eq([["created", nil, nil]])
    end

    it "numbers each new issue from its project counter" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      bystander = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(project_issues_path(project), params:)
      post(project_issues_path(project), params:)

      numbers = project.issues.order(:number).map(&:identifier)
      expect(numbers).to eq(["INFRA-1", "INFRA-2"])
      expect(project.reload.last_issue_number).to eq(2)
      expect(bystander.reload.last_issue_number).to eq(0)
    end

    it "takes no number when the create is refused" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: ""}}

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issue.count).to eq(0)
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(project.reload.last_issue_number).to eq(0)
    end

    it "stores a pull request URL" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      url = "https://github.com/o/r/pull/1"
      params = {issue: {title: "Fix it", pr_url: url}}

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.pr_url).to eq(url)
    end

    it "stores a blank pull request URL as nil" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", pr_url: "  "}}

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.pr_url).to be_nil
    end

    it "rejects an invalid pull request URL and creates nothing" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {
        issue: {
          title: "Fix it",
          pr_url: "ftp://example.com/x"
        }
      }

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is not a valid http(s) URL")
      expect(page).to have_field("Title", with: "Fix it")
      expect(Issue.count).to eq(0)
    end

    it "defaults the status to backlog" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.status).to eq("backlog")
    end

    it "creates an issue with the chosen status" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", status: "in_progress"}}

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.status).to eq("in_progress")
    end

    it "creates an issue in a closed column and shows its Card there" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Logged late", status: "done"}}

      post(project_issues_path(project), params:)
      get(project_path(project))

      issue = Issue.find_by!(title: "Logged late")
      expect([issue.project, issue.status]).to eq([project, "done"])
      done = page.find("[data-role=board-column][aria-label='Done']")
      expect(done).to have_css("[data-role=issue]", text: "Logged late")
    end

    it "rejects a blank status and creates nothing" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", status: ""}}

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is not included in the list")
      expect(page).to have_field("Title", with: "Fix it")
      expect(Issue.count).to eq(0)
    end

    it "rejects a blank title and keeps the description" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {
        issue: {
          title: "",
          description: "Keep this text"
        }
      }

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_field("Description", with: "Keep this text")
      expect(page).to have_css(
        "button[role='tab'][aria-selected='true']",
        text: "Write"
      )
      expect(page).to have_css(
        "#issue_description_preview[hidden]",
        visible: :all
      )
      expect(Issue.count).to eq(0)
    end

    it "rejects a title over 255 characters and keeps it" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      title = "a" * 256
      params = {issue: {title:}}

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(page).to have_field("Title", with: title)
      expect(Issue.count).to eq(0)
    end

    it "puts the issue in the project of the address" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", project_id: other.id}}

      post(project_issues_path(project), params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.project).to eq(project)
      expect(project.reload.last_issue_number).to eq(1)
      expect(other.reload.last_issue_number).to eq(0)
    end

    it "gives not found for a project of another user" do
      user = create(:user)
      theirs = create(:issues_project)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(project_issues_path(theirs), params:)

      expect(response).to have_http_status(:not_found)
      expect(Issue.count).to eq(0)
      expect(theirs.reload.last_issue_number).to eq(0)
    end

    it "gives not found for a project that does not exist" do
      user = create(:user)
      mine = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(project_issues_path(project_id: 0), params:)

      expect(response).to have_http_status(:not_found)
      expect(Issue.count).to eq(0)
      expect(mine.reload.last_issue_number).to eq(0)
    end

    it "shows the failed form again for the same project" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Beta")
      login_as(user)
      params = {issue: {title: "", description: "Keep this text"}}

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css("h1", text: "New Issue")
      expect(crumbs.last).to eq(["Beta", project_path(project)])
      expect(page.find("form.simple_form")[:action])
        .to eq(project_issues_path(project))
      expect(page).to have_field("Description", with: "Keep this text")
      expect(Issue.count).to eq(0)
    end
  end

  describe "show" do
    it "redirects a signed-out visitor to sign in" do
      issue = create(:issue)

      get(issue_path(issue))

      expect(response).to redirect_to(new_session_path)
    end

    it "shows my issue with its description" do
      user = create(:user)
      issue = create(
        :issue,
        user:,
        title: "Fix it",
        description: "# Heading\n\n**Bold** <script>x()</script>"
      )
      login_as(user)

      get(issue_path(issue))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Fix it")
      expect(page).to have_css(".prose h1", text: "Heading")
      expect(page).to have_css(".prose strong", text: "Bold")
      expect(page).not_to have_css(".prose script")
      expect(crumbs).to eq(
        [
          ["Home", home_path],
          ["Projects", projects_path],
          [issue.project.name, project_path(issue.project)]
        ]
      )
    end

    it "shows the links below the description, each to its issue" do
      user = create(:user)
      issue = create(:issue, user:, description: "Body text")
      other = create(:issue, user:, title: "Other one")
      create(:issues_link, source_issue: issue, target_issue: other)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css(
        "#description_issue_#{issue.id} ~ section#issue_links h2",
        text: "Links"
      )
      expect(page).to have_link(
        "#{other.identifier} Other one", href: issue_path(other)
      )
    end

    it "shows a middle Issue its parent and its Sub-issue" do
      user = create(:user)
      top = create(:issue, user:, title: "Top")
      middle = create(:issue, :sibling_of, sibling: top, parent: top)
      bottom = create(:issue, :sibling_of, sibling: top, parent: middle)
      login_as(user)

      get(issue_path(middle))

      parent_section = page.find("h2", text: "Parent", exact_text: true)
        .ancestor("section")
      expect(parent_section).to have_link(
        "#{top.identifier} Top", href: issue_path(top)
      )
      expect(page.all("section li a").map(&:text)).to eq([bottom.identifier])
      expect(page).to have_css("h2", text: "Sub-issues", count: 1)
    end

    it "counts a Sub-issue that became Done" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:)
      login_as(parent.user)
      child.update!(status: :done)

      get(issue_path(parent))

      expect(progress).to eq("1 of 2 closed")
    end

    it "stops counting a Sub-issue that became open again" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:)
      child.update!(status: :done)
      login_as(parent.user)
      child.update!(status: :ready)

      get(issue_path(parent))

      expect(progress).to eq("0 of 2 closed")
    end

    it "drops a Sub-issue whose parent was removed" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:)
      login_as(parent.user)
      child.update!(parent: nil)

      get(issue_path(parent))

      expect(progress).to eq("0 of 1 closed")
    end

    it "drops a moved Sub-issue from the old parent's count" do
      parent = create(:issue)
      other = create(:issue, :sibling_of, sibling: parent)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:)
      child.update!(status: :done)
      login_as(parent.user)
      child.update!(parent: other)

      get(issue_path(parent))

      expect(progress).to eq("0 of 1 closed")
    end

    it "counts a moved Sub-issue on the new parent" do
      parent = create(:issue)
      other = create(:issue, :sibling_of, sibling: parent)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      child.update!(status: :done)
      login_as(parent.user)
      child.update!(parent: other)

      get(issue_path(other))

      expect(progress).to eq("1 of 1 closed")
    end

    it "shows no progress once the last Sub-issue is removed" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      login_as(parent.user)
      child.update!(parent: nil)

      get(issue_path(parent))

      expect(page).to have_css("h1")
      expect(page).not_to have_css("h2", text: "Sub-issues")
      expect(page).not_to have_css("[data-sub-issue-progress]")
      expect(page).not_to have_css("[data-sub-issue-progress-bar]")
    end

    it "drops a deleted closed Sub-issue from both counts" do
      parent = create(:issue)
      child = create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:)
      create(:issue, :sibling_of, sibling: parent, parent:, status: :done)
      child.update!(status: :cancelled)
      login_as(parent.user)
      child.destroy!

      get(issue_path(parent))

      expect(progress).to eq("1 of 2 closed")
    end

    it "shows a bottom Issue its parent and no Sub-issues" do
      user = create(:user)
      top = create(:issue, user:)
      middle = create(:issue, :sibling_of, sibling: top, parent: top)
      bottom = create(:issue, :sibling_of, sibling: top, parent: middle)
      login_as(user)

      get(issue_path(bottom))

      expect(page).not_to have_css("h2", text: "Sub-issues")
      expect(page).to have_link(
        "#{middle.identifier} #{middle.title}", href: issue_path(middle)
      )
    end

    it "shows the Sub-issues between the description and the links" do
      user = create(:user)
      parent = create(:issue, user:, description: "Body text")
      create(:issue, user:, project: parent.project, parent:)
      login_as(user)

      get(issue_path(parent))

      expect(response.body).to match(
        /prose.*Sub-issues.*id="issue_links"/m
      )
    end

    it "shows the Timeline below the links" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      get(issue_path(issue))

      expect(response.body).to match(/id="issue_links".*id="issue_timeline"/m)
    end

    it "renders two Comments without an N+1", :bullet do
      user = create(:user)
      issue = create(:issue, user:)
      create_pair(:issues_comment, issue:)
      login_as(user)

      get(issue_path(issue))

      expect(page.all("#issue_timeline ol > li").size).to eq(2)
    end

    it "shows Comments and entries in order" do
      user = create(:user)
      issue = create(:issue, user:)
      t = Time.zone.parse("2026-12-08 12:00")
      create(:issues_activity_entry, issue:, created_at: t)
      create(:issues_comment, issue:, body: "A **note**", created_at: t + 1)
      login_as(user)

      get(issue_path(issue))

      items = page.all("#issue_timeline ol > li").map { it.text.squish }
      expect(items.size).to eq(2)
      expect(items.first).to start_with("Changed the status from Backlog")
      expect(items.last).to include("A note")
      expect(page).to have_css("#issue_timeline strong", text: "note")
    end

    it "gives Comments an actions menu and Activity entries none" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_activity_entry, issue:)
      create(:issues_comment, issue:)
      login_as(user)

      get(issue_path(issue))

      entry, comment = page.all("#issue_timeline ol > li")
      expect(entry).to have_no_button("Comment actions")
      expect(entry).to have_no_css("a, button, form")
      expect(comment).to have_button("Comment actions")
    end

    it "keeps copied identifiers and token names after renames" do
      user = create(:user)
      project = create(:issues_project, user:, key: "OLD")
      issue, other = create_pair(:issue, user:, project:)
      token = create(:api_token, user:, name: "Before")
      Issues::ActivityRecorder.new(token:).add_link(
        build(:issues_link, source_issue: issue, target_issue: other)
      )
      create(:issues_comment, issue:, api_token_name: token.name)
      project.update!(key: "FRESH")
      token.update!(name: "After")
      login_as(user)

      get(issue_path(issue))

      text = page.find("#issue_timeline").text.squish
      expect(text).to include("Added a Blocks link to OLD-2")
      expect(text).to include("via Before")
      expect(text).not_to include("FRESH-2")
      expect(page).to have_link("OLD-2", href: issue_path(other.id))
    end

    it "keeps the token name after the token is deleted" do
      user = create(:user)
      issue, other = create_pair(:issue, user:)
      token = create(:api_token, user:, name: "Gone")
      Issues::ActivityRecorder.new(token:).add_link(
        build(:issues_link, source_issue: issue, target_issue: other)
      )
      create(:issues_comment, issue:, api_token_name: token.name)
      token.destroy!
      login_as(user)

      get(issue_path(issue))

      items = page.all("#issue_timeline ol > li").map { it.text.squish }
      expect(items.size).to eq(2)
      expect(items).to all(include("via Gone"))
    end

    it "shows the identifier before the title in the heading" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      issue = create(:issue, user:, project:, title: "Fix the login bug")
      login_as(user)

      get(issue_path(issue))

      expect(page.find("h1").text.squish).to start_with(
        "INFRA-1 Fix the login bug"
      )
    end

    it "shows the Issue at an identifier in the path" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project:, title: "Fix the login bug")
      login_as(user)

      get("/issues/INFRA-1")

      expect(response).to have_http_status(:ok)
      expect(page.find("h1").text.squish)
        .to start_with("INFRA-1 Fix the login bug")
    end

    it "shows the properties in a panel before the main column" do
      user = create(:user)
      issue = create(
        :issue,
        user:,
        pr_url: "https://github.com/o/r/pull/7",
        project_key: "INFRA",
        status: :in_progress,
        description: "Some text"
      )
      issue.update!(number: 3)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css("aside[aria-label='Properties panel']")
      expect(panel).to have_css("span", text: "In Progress")
      expect(panel).to have_link("#7", href: issue.pr_url)
      expect(panel).to have_css(
        "[data-role=branch-name] code.font-mono",
        text: "jutonz/INFRA-3",
        exact_text: true
      )
      expect(main_column).to have_css(".prose", text: "Some text")
      expect(main_column).not_to have_text("In Progress")
      expect(main_column).not_to have_link(href: issue.pr_url)
      expect(main_column).not_to have_css("[data-role=branch-name]")
      expect(page.native.to_html).to match(
        /<h1.*<aside.*<div class="lg:col-span-3.*class="prose/m
      )
    end

    it "keeps the description, links and timeline in order" do
      user = create(:user)
      issue = create(:issue, user:, description: "Some text")
      login_as(user)

      get(issue_path(issue))

      expect(main_column.all(".prose, #issue_links, #issue_timeline")
        .map { it[:id].presence || "prose" }).to eq(
        %w[prose issue_links issue_timeline]
      )
    end

    it "gives every live update target its id, once" do
      user = create(:user)
      issue = create(:issue, user:, title: "<b>&", description: "Body text")
      child = create(:issue, :sibling_of, sibling: issue, parent: issue)
      other = create(:issue, :sibling_of, sibling: issue)
      link = create(:issues_link, source_issue: issue, target_issue: other)
      comment = create(:issues_comment, issue:)
      entry = create(:issues_activity_entry, issue:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css(
        "h1 span#header_title_issue_#{issue.id}", text: "<b>&"
      )
      expect(page).not_to have_css("h1 b")
      expect(page).to have_css(
        "#properties_issue_#{issue.id} > aside#issue_properties"
      )
      expect(page).to have_css(
        "#description_issue_#{issue.id} > .prose", text: "Body text"
      )
      expect(page).to have_css(
        "#description_issue_#{issue.id} + " \
          "#sub_issues_container_issue_#{issue.id} > " \
          "section#sub_issues_issue_#{issue.id}"
      )
      expect(page).to have_css(
        "#sub_issues_container_issue_#{issue.id} + section#issue_links " \
          "> #link_rows_issue_#{issue.id}"
      )
      expect(page).to have_css(
        "section#issue_timeline > ol#timeline_issue_#{issue.id}"
      )
      expect(page).to have_css("li#sub_issue_row_issue_#{child.id}")
      expect(page).to have_css("li#issue_#{issue.id}_link_#{link.id}")
      expect(page).to have_css("li#comment_#{comment.id}_item")
      expect(page).to have_css("li#activity_entry_#{entry.id}")
      ids = page.all("[id]", visible: :all).map { it[:id] }
      expect(ids).to eq(ids.uniq)
    end

    it "shows my issue without a description" do
      user = create(:user)
      issue = create(:issue, user:, title: "Fix it")
      login_as(user)

      get(issue_path(issue))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Fix it")
      expect(page).not_to have_css(".prose")
    end

    it "shows no description area for a whitespace-only description" do
      user = create(:user)
      issue = create(:issue, user:, title: "Fix it", description: "  \n ")
      login_as(user)

      get(issue_path(issue))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Fix it")
      expect(page).not_to have_css(".prose")
    end

    it "returns not found for another user's issue" do
      user = create(:user)
      issue = create(:issue)
      login_as(user)

      get(issue_path(issue))

      expect(response).to have_http_status(:not_found)
    end

    it "links to edit and offers delete" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_link("Edit", href: edit_issue_path(issue))
      expect(page).to have_css(
        "form[action='#{issue_path(issue)}'] " \
        "input[name=_method][value=delete]",
        visible: :all
      )
      expect(page).to have_css(
        "form[action='#{issue_path(issue)}'] " \
        "button[data-turbo-confirm='Are you sure?']",
        text: "Delete"
      )
    end
  end

  describe "edit" do
    it "redirects a signed-out visitor to sign in" do
      issue = create(:issue)

      get(edit_issue_path(issue))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders the form for my issue" do
      user = create(:user)
      issue = create(:issue, user:, title: "Fix it")
      login_as(user)

      get(edit_issue_path(issue))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Edit Issue")
      expect(crumbs).to eq(
        [
          ["Home", home_path],
          ["Projects", projects_path],
          [issue.project.name, project_path(issue.project)],
          ["Fix it", issue_path(issue)]
        ]
      )
      expect(page).to have_css("form[action='#{issue_path(issue)}']")
      expect(page).to have_field("Title", with: "Fix it")
      expect(page).to have_button("Update Issue")
    end

    it "returns not found for another user's issue" do
      user = create(:user)
      issue = create(:issue)
      login_as(user)

      get(edit_issue_path(issue))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "update" do
    it "redirects a signed-out visitor and changes nothing" do
      issue = create(:issue, title: "Before")
      params = {issue: {title: "After"}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(new_session_path)
      expect(issue.reload.title).to eq("Before")
    end

    it "updates my issue and leaves others alone" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before", description: "Old")
      bystander = create(:issue, user:, title: "Bystander")
      login_as(user)
      params = {
        issue: {title: "After", description: "**New** text"}
      }

      patch(issue_path(issue), params:)

      issue.reload
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully updated.")
      expect(issue.title).to eq("After")
      expect(issue.description).to eq("**New** text")
      expect(bystander.reload.title).to eq("Bystander")
      expect(issue.number).to eq(1)
      expect(issue.project.last_issue_number).to eq(1)
      expect(bystander.number).to eq(1)
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
      update = card_update(user)
      expect(update.card).to have_css(
        "##{Issues::IssueCardComponent.target_id(issue)}", text: "After"
      )
      expect(header_update(user, issue).card).to have_text("After")
      expect(description_update(user, issue).card)
        .to have_css("strong", text: "New")
    end

    it "puts a closed Issue first, with one status entry" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue, middle, top = create_list(:issue, 3, user:, project:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {status: "done", title: "Fin"}})

      expect(project.issues.order(:position)).to eq([issue, top, middle])
      expect(issue.reload).to have_attributes(status: "done", title: "Fin")
      expect(Issues::ActivityEntry.where(issue:, kind: "status_changed").size)
        .to eq(1)
    end

    it "keeps the place of an Issue that reopens from Done to Backlog" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, status: :done)
      other = create(:issue, user:, project:)
      position = issue.position
      login_as(user)

      patch(issue_path(issue), params: {issue: {status: "backlog"}})

      expect(issue.reload).to have_attributes(status: "backlog", position:)
      expect(project.issues.order(:position)).to eq([other, issue])
    end

    it "puts an Issue that goes from Done to Cancelled first" do
      user = create(:user)
      project = create(:issues_project, user:)
      moving = create(:issue, user:, project:, status: :done)
      top = create(:issue, user:, project:)
      login_as(user)

      patch(issue_path(moving), params: {issue: {status: "cancelled"}})

      expect(project.issues.order(:position)).to eq([moving, top])
      expect(moving.reload.status).to eq("cancelled")
    end

    it "keeps the place of an Issue that stays Done" do
      user = create(:user)
      project = create(:issues_project, user:)
      done = create(:issue, user:, project:, status: :done)
      create(:issue, user:, project:)
      position = done.position
      login_as(user)

      patch(issue_path(done), params: {issue: {title: "Renamed"}})

      expect(done.reload.position).to eq(position)
      expect(done.title).to eq("Renamed")
    end

    it "updates the Parent's Sub-issues and each linked Issue's links" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, title: "Before")
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child,
        target_issue: linked)
      login_as(user)

      patch(issue_path(child), params: {issue: {title: "After"}})

      expect(response).to redirect_to(issue_path(child))
      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("li", text: "After")
      expect(link_rows_updates(user, linked).sole.card)
        .to have_css("li", text: "After")
    end

    it "sends the Issue page messages for a save of every field" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      bug = create(:issues_label, user:, name: "Bugz")
      create(:issues_issue_label, issue:, label: bug)
      login_as(user)
      params = {
        issue: {status: "in_review", pr_url: "https://github.com/a/b/pull/77"}
      }

      patch(issue_path(issue), params:)

      panel = panel_update(user)
      expect(panel["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(issue))
      expect(panel.card).to have_panel_status("In Review")
      expect(panel.card).to have_text("#77")
      expect(panel.card).to have_css("#issue_labels li", text: "Bugz")
    end

    it "sends a Live update for a title change that keeps the status" do
      user = create(:user)
      issue = create(:issue, user:, status: :ready, title: "Before")
      login_as(user)

      patch(issue_path(issue), params: {issue: {title: "Renamed"}})

      update = card_update(user)
      expect(response).to redirect_to(issue_path(issue))
      expect(update["target"])
        .to eq(Issues::BoardComponent.column_id(issue.project, "ready"))
      expect(update.card).to have_text("Renamed")
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end

    it "unblocks the Cards that an edit to Done released" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :ready)
      waits = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: waits)
      login_as(user)

      patch(issue_path(blocker), params: {issue: {status: "done"}})

      expect(response).to redirect_to(issue_path(blocker))
      expect(updated_card(user, waits).card)
        .to have_css("##{Issues::IssueCardComponent.target_id(waits)}")
      expect(updated_card(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "updates the Parent's ring and panel when a Sub-issue is edited" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, title: "Old")
      login_as(user)

      patch(
        issue_path(child), params: {issue: {status: "done", title: "New"}}
      )

      update = updated_card(user, parent)
      expect(update.card).to have_css(
        "[data-role=sub-issue-progress-arc]", visible: :all
      )
      expect(update.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(parent)}",
        text: "New", visible: :all
      )
    end

    it "saves the change and redirects when the broadcast raises" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(issue_path(issue), params: {issue: {title: "After"}})

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully updated.")
      expect(issue.reload.title).to eq("After")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "stores a pull request URL" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)
      url = "https://github.com/o/r/pull/2"
      params = {issue: {pr_url: url}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.pr_url).to eq(url)
    end

    it "clears the pull request URL when the field is empty" do
      user = create(:user)
      issue = create(:issue, :with_pr_url, user:)
      login_as(user)
      params = {issue: {pr_url: ""}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.pr_url).to be_nil
    end

    it "changes the status" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)
      params = {issue: {status: "done"}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully updated.")
      expect(issue.reload.status).to eq("done")
    end

    it "keeps the status when the request omits it" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before", status: :ready)
      login_as(user)
      params = {issue: {title: "After"}}

      patch(issue_path(issue), params:)

      issue.reload
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.title).to eq("After")
      expect(issue.status).to eq("ready")
    end

    it "rejects a blank status and keeps the old one" do
      user = create(:user)
      issue = create(:issue, user:, status: :ready)
      login_as(user)
      params = {issue: {title: "Typed", status: ""}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is not included in the list")
      expect(page).to have_field("Title", with: "Typed")
      expect(issue.reload.status).to eq("ready")
    end

    it "ignores a submitted project of mine and keeps the project" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      source = issue.project
      target = create(:issues_project, user:, key: "OPS")
      bystander = create(:issue, user:, project: target)
      login_as(user)
      params = {issue: {title: "After", project_id: target.id}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      issue.reload
      expect(issue.title).to eq("After")
      expect(issue.project).to eq(source)
      expect(issue.identifier).to eq("#{source.key}-1")
      expect(source.reload.last_issue_number).to eq(1)
      expect(target.reload.last_issue_number).to eq(1)
      expect(bystander.reload.number).to eq(1)
    end

    it "ignores a submitted project of another user" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      source = issue.project
      theirs = create(:issues_project)
      login_as(user)
      params = {issue: {title: "After", project_id: theirs.id}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      issue.reload
      expect(issue.title).to eq("After")
      expect(issue.project).to eq(source)
      expect(issue.identifier).to eq("#{source.key}-1")
    end

    it "ignores a submitted project that does not exist" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      source = issue.project
      login_as(user)
      params = {issue: {title: "After", project_id: 0}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      issue.reload
      expect(issue.title).to eq("After")
      expect(issue.project).to eq(source)
      expect(issue.identifier).to eq("#{source.key}-1")
    end

    it "ignores a submitted number" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      login_as(user)
      params = {issue: {title: "After", number: 99}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("After")
      expect(issue.number).to eq(1)
    end

    it "rejects a blank title and keeps the description" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      login_as(user)
      params = {issue: {title: "", description: "Keep this text"}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_css("h1", text: "Edit Issue")
      expect(page).to have_link("Before", href: issue_path(issue))
      expect(page).to have_field("Description", with: "Keep this text")
      expect(issue.reload.title).to eq("Before")
    end

    it "rejects a title over 255 characters and keeps it" do
      user = create(:user)
      issue = create(:issue, user:, title: "Before")
      login_as(user)
      title = "a" * 256
      params = {issue: {title:}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(page).to have_field("Title", with: title)
      expect(page).to have_link("Before", href: issue_path(issue))
      expect(issue.reload.title).to eq("Before")
    end

    it "returns not found for another user's issue" do
      user = create(:user)
      issue = create(:issue, title: "Before")
      login_as(user)
      params = {issue: {title: "After"}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:not_found)
      expect(issue.reload.title).to eq("Before")
    end
  end

  describe "destroy" do
    it "updates the Parent's Sub-issues and each linked Issue's links" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child,
        target_issue: linked)
      login_as(user)

      delete(issue_path(child))

      expect(Issue.exists?(child.id)).to be(false)
      expect(sub_issues_updates(user, parent).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, linked).sole.card).to have_no_css("li")
    end

    it "sends a Live update that removes the Card" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, :with_labels, user:, project:, status: :done)
      create(:issues_comment, issue:)
      create(:issues_activity_entry, issue:)
      create(:issue, user:, project:)
      login_as(user)

      delete(issue_path(issue))

      update = live_updates(user).sole
      expect(response).to redirect_to(project_path(project))
      expect(Issue.exists?(issue.id)).to be(false)
      expect(update["action"]).to eq("remove")
      expect(update["targets"]).to eq(
        "##{Issues::IssueCardComponent.target_id(issue)}, " \
          "##{Issues::BlockersPanelComponent.panel_id(issue)}, " \
          "##{Issues::SubIssuesPanelComponent.panel_id(issue)}"
      )
      expect(live_updates(other)).to be_empty
    end

    it "re-places the Cards that the deleted Issue blocked" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      blocked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)
      login_as(user)

      delete(issue_path(issue))

      updates = live_updates(user)
      expect(response).to have_http_status(:see_other)
      expect(updates.map { it["action"] })
        .to eq(%w[remove place_card replace])
      expect(updates.second.card)
        .to have_css("##{Issues::IssueCardComponent.target_id(blocked)}")
      expect(link_rows_updates(user, blocked).sole.card).to have_no_css("li")
    end

    it "deletes the Issue and redirects when the broadcast raises" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete(issue_path(issue))

      expect(response).to redirect_to(project_path(issue.project))
      expect(response).to have_http_status(:see_other)
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "sends no Live update for another user's Issue" do
      user = create(:user)
      issue = create(:issue)
      login_as(user)

      delete(issue_path(issue))

      expect(response).to have_http_status(:not_found)
      expect(Issue.exists?(issue.id)).to be(true)
      expect(live_updates(user)).to be_empty
      expect(live_updates(issue.user)).to be_empty
    end

    it "sends no Live update to a signed-out visitor" do
      issue = create(:issue)

      delete(issue_path(issue))

      expect(response).to redirect_to(new_session_path)
      expect(Issue.exists?(issue.id)).to be(true)
      expect(live_updates(issue.user)).to be_empty
    end

    it "deletes an issue that carries labels and keeps the label" do
      user = create(:user)
      issue = create(:issue, user:)
      label = create(:issues_label, user:)
      create(:issues_issue_label, issue:, label:)
      login_as(user)

      delete(issue_path(issue))

      expect(response).to have_http_status(:see_other)
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issues::IssueLabel.count).to eq(0)
      expect(Issues::Label.exists?(label.id)).to be(true)
    end

    it "deletes its Comments and entries and writes no entry elsewhere" do
      user = create(:user)
      issue, other, bystander = create_list(:issue, 3, user:)
      create(:issues_link, source_issue: issue, target_issue: other)
      create(:issues_comment, issue:)
      create(:issues_activity_entry, issue:)
      kept = create(:issues_activity_entry, :link_added, issue: other,
        other_issue: issue, other_issue_identifier: issue.identifier)
      kept_comment = create(:issues_comment, issue: bystander)
      login_as(user)

      delete(issue_path(issue))

      expect(Issues::Comment.all).to eq([kept_comment])
      expect(Issues::ActivityEntry.all).to eq([kept])
      expect(kept.reload.other_issue_id).to be_nil
      expect(other.activity_entries.count).to eq(1)
    end

    it "redirects a signed-out visitor and deletes nothing" do
      issue = create(:issue)

      delete(issue_path(issue))

      expect(response).to redirect_to(new_session_path)
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "deletes my issue and leaves others alone" do
      user = create(:user)
      issue = create(:issue, user:)
      project = issue.project
      bystander = create(:issue, user:)
      login_as(user)

      delete(issue_path(issue))

      expect(response).to redirect_to(project_path(project))
      expect(response).to have_http_status(:see_other)
      expect(flash[:notice]).to eq("Issue was successfully deleted.")
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issue.exists?(bystander.id)).to be(true)
    end

    it "returns not found for another user's issue" do
      user = create(:user)
      issue = create(:issue)
      login_as(user)

      delete(issue_path(issue))

      expect(response).to have_http_status(:not_found)
      expect(Issue.exists?(issue.id)).to be(true)
    end
  end

  describe "labels" do
    def shown_labels
      page.all("ul[aria-label='Labels'] li").map { it.text.squish }
    end

    def label_checkboxes
      page.all("input[name='issue[label_ids][]']", visible: :all)
    end

    it "shows no Labels field on the new form to a user with Labels" do
      user = create(:user)
      create(:issues_label, user:, name: "Zed")
      project = create(:issues_project, user:)
      login_as(user)

      get(new_project_issue_path(project))

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("Title")
      expect(page).to have_no_text("Zed")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
    end

    it "shows no Labels field on the new form to a user without Labels" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(new_project_issue_path(project))

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("Title")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
    end

    it "shows no Labels field on the edit form of an Issue with Labels" do
      user = create(:user)
      issue = create(:issue, :with_label, user:)
      create(:issues_label, user:, name: "Zed")
      login_as(user)

      get(edit_issue_path(issue))

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("Title", with: issue.title)
      expect(page).to have_no_text("Zed")
      expect(page).to have_no_text("Bug")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
    end

    it "shows no Labels field on the edit form of an Issue without them" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_label, user:, name: "Zed")
      login_as(user)

      get(edit_issue_path(issue))

      expect(response).to have_http_status(:ok)
      expect(page).to have_field("Title", with: issue.title)
      expect(page).to have_no_text("Zed")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
    end

    it "keeps the Labels of an Issue when a save changes the title" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      labels = issue.labels.to_a
      login_as(user)

      patch(issue_path(issue), params: {issue: {title: "Renamed"}})
      follow_redirect!

      expect(issue.reload.title).to eq("Renamed")
      expect(issue.labels).to match_array(labels)
      expect(shown_labels).to eq(%w[Bug Chore])
    end

    it "keeps the Labels and writes entries when a save changes fields" do
      user = create(:user)
      issue = create(:issue, :with_label, user:)
      labels = issue.labels.to_a
      login_as(user)
      params = {
        issue: {status: "ready", pr_url: "https://github.com/a/b/pull/9"}
      }

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.status).to eq("ready")
      expect(issue.labels).to match_array(labels)
      expect(issue.activity_entries.map(&:kind))
        .to match_array(%w[status_changed pr_url_changed])
      expect(placed_update(user, issue).card).to have_text("Bug")
    end

    it "keeps an Issue without Labels free of them after a save" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_label, user:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {title: "Renamed"}})

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("Renamed")
      expect(issue.labels).to be_empty
    end

    it "ignores ids that add a Label on update" do
      user = create(:user)
      issue = create(:issue, user:)
      add = create(:issues_label, user:)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "T", label_ids: ["", add.id]}}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("T")
      expect(issue.labels).to be_empty
      expect(issue.activity_entries).to be_empty
    end

    it "ignores ids that omit an attached Label on update" do
      user = create(:user)
      issue = create(:issue, user:)
      keep = create(:issues_label, user:, name: "Keep")
      drop = create(:issues_label, user:, name: "Drop")
      create(:issues_issue_label, issue:, label: keep)
      create(:issues_issue_label, issue:, label: drop)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "T", label_ids: ["", keep.id]}}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("T")
      expect(issue.labels).to match_array([keep, drop])
      expect(issue.activity_entries).to be_empty
    end

    it "ignores an empty id set on update" do
      user = create(:user)
      issue = create(:issue, user:)
      label = create(:issues_label, user:)
      create(:issues_issue_label, issue:, label:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {title: "T", label_ids: [""]}})

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("T")
      expect(issue.labels).to eq([label])
      expect(issue.activity_entries).to be_empty
    end

    it "ignores another user's and an unknown id on update" do
      user = create(:user)
      issue = create(:issue, user:)
      bystander = create(:issue, user:)
      mine = create(:issues_label, user:)
      theirs = create(:issues_label)
      create(:issues_issue_label, issue: bystander, label: mine)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "T", label_ids: ["", theirs.id, 0]}}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.title).to eq("T")
      expect(issue.labels).to be_empty
      expect(bystander.reload.labels).to eq([mine])
      expect(Issues::IssueLabel.count).to eq(1)
      expect(issue.activity_entries).to be_empty
    end

    it "creates an Issue with no Labels when the ids name my Labels" do
      user = create(:user)
      project = create(:issues_project, user:)
      bug = create(:issues_label, user:, name: "Bug")
      ui = create(:issues_label, user:, name: "ui")
      login_as(user)
      params = {issue: {title: "Fix", label_ids: ["", bug.id, ui.id]}}

      post(project_issues_path(project), params:)

      issue = Issue.sole
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.labels).to be_empty
      expect(Issues::IssueLabel.count).to eq(0)
      expect(issue.activity_entries.map(&:kind)).to eq(%w[created])
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end

    it "creates an Issue with no Labels when an id names another's" do
      user = create(:user)
      project = create(:issues_project, user:)
      theirs = create(:issues_label)
      login_as(user)
      params = {issue: {title: "Fix", label_ids: ["", theirs.id, 0]}}

      post(project_issues_path(project), params:)

      issue = Issue.sole
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.labels).to be_empty
      expect(Issues::IssueLabel.count).to eq(0)
    end

    it "shows the form again without a Labels field when update fails" do
      user = create(:user)
      issue = create(:issue, user:)
      stored = create(:issues_label, user:, name: "Stored")
      chosen = create(:issues_label, user:, name: "Chosen")
      create(:issues_issue_label, issue:, label: stored)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "", label_ids: ["", chosen.id]}}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_field("Title")
      expect(page).to have_no_text("Chosen")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
      expect(issue.reload.labels).to eq([stored])
      expect(live_updates(user)).to be_empty
    end

    it "shows the form again without a Labels field when create fails" do
      user = create(:user)
      project = create(:issues_project, user:)
      chosen = create(:issues_label, user:, name: "Chosen")
      login_as(user)
      params = {issue: {title: "", label_ids: ["", chosen.id]}}

      post(project_issues_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_field("Title")
      expect(page).to have_no_text("Chosen")
      expect(label_checkboxes).to be_empty
      expect(page).to have_no_css("form", text: "Labels")
      expect(Issues::IssueLabel.count).to eq(0)
      expect(Issue.count).to eq(0)
    end

    it "shows a label name with markup as literal text" do
      user = create(:user)
      issue = create(:issue, user:)
      label = create(:issues_label, user:, name: "<b>\"x\"&")
      create(:issues_issue_label, issue:, label:)
      login_as(user)

      get(issue_path(issue))

      expect(shown_labels).to eq(["<b>\"x\"&"])
      expect(page).not_to have_css("ul[aria-label='Labels'] b")
    end
  end

  describe "activity entries" do
    def entries(issue)
      issue.activity_entries.order(:id).map do
        [it.kind, it.from_value, it.to_value, it.api_token_name]
      end
    end

    it "writes one status entry when the status changes" do
      user = create(:user)
      issue = create(:issue, user:, status: :ready)
      bystander = create(:issue, user:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {status: "in_progress"}})

      expect(entries(issue)).to eq(
        [["status_changed", "Ready", "In Progress", nil]]
      )
      expect(bystander.activity_entries).to be_empty
      append = timeline_appends(user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(issue))
      expect(append.card).to have_css(
        "li#activity_entry_#{issue.activity_entries.sole.id}"
      )
    end

    it "writes status then PR URL entries when a save changes both" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {status: "done", pr_url: "https://x.test/1"}}
      )

      expect(entries(issue)).to eq([
        ["status_changed", "Backlog", "Done", nil],
        ["pr_url_changed", nil, "https://x.test/1", nil]
      ])
      expect(timeline_appends(user).map { it.card.find("li")[:id] })
        .to eq(
          issue.activity_entries.order(:id).map { "activity_entry_#{it.id}" }
        )
    end

    it "writes the old and new PR URL, then the cleared one" do
      user = create(:user)
      issue = create(:issue, user:, pr_url: "https://x.test/1")
      login_as(user)

      patch(issue_path(issue), params: {issue: {pr_url: "https://x.test/2"}})
      patch(issue_path(issue), params: {issue: {pr_url: ""}})

      expect(entries(issue)).to eq([
        ["pr_url_changed", "https://x.test/1", "https://x.test/2", nil],
        ["pr_url_changed", "https://x.test/2", nil, nil]
      ])
      expect(timeline_appends(user).size).to eq(2)
    end

    it "writes one status entry when title and status change" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "New", status: "ready"}}
      )

      expect(issue.reload.title).to eq("New")
      expect(entries(issue)).to eq(
        [["status_changed", "Backlog", "Ready", nil]]
      )
    end

    it "writes nothing for title or description changes" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "New", description: "Text"}}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.description).to eq("Text")
      expect(issue.title).to eq("New")
      expect(issue.activity_entries).to be_empty
    end

    it "writes nothing for a save that changes nothing" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {status: "backlog"}})

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.activity_entries).to be_empty
    end

    it "keeps the status and writes no entry when the edit fails" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "", status: "done"}}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(issue.status).to eq("backlog")
      expect(issue.activity_entries).to be_empty
    end

    it "writes only a created entry when an Issue is created" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      post(
        project_issues_path(project),
        params: {issue: {title: "New", status: "ready"}}
      )

      issue = Issue.find_by!(title: "New")
      expect(response).to redirect_to(issue_path(issue))
      expect(entries(issue)).to eq([["created", nil, nil, nil]])
      expect(issue.comments).to be_empty
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end
  end

  describe "page title" do
    it "is the identifier and title on the Issue page, same as the h1" do
      project = create(:issues_project, key: "HPRB")
      issue = create(:issue, user: project.user, project:, title: "Some issue")
      login_as(project.user)

      get(issue_path(issue))

      expect(page.title).to eq("HPRB-#{issue.number} Some issue")
      expect(page.title).not_to include(":")
      expect(page.title).to eq(page.find("h1").text.squish)
    end

    it "shows markup characters on the Issue page as plain text" do
      project = create(:issues_project, key: "<b>&")
      issue = create(:issue, user: project.user, project:, title: "<b>&")
      login_as(project.user)

      get(issue_path(issue))

      expect(page.title).to eq("<b>&-#{issue.number} <b>&")
      expect(page.title).to eq(page.find("h1").text.squish)
    end

    it "shows markup characters on Edit Issue as plain text" do
      project = create(:issues_project, key: "<b>&")
      issue = create(:issue, user: project.user, project:, title: "<b>&")
      login_as(project.user)

      get(edit_issue_path(issue))

      expect(page.title).to eq("Edit <b>&-#{issue.number} <b>&")
    end

    it "shows markup characters on New Issue as plain text" do
      project = create(:issues_project, key: "<b>&")
      login_as(project.user)

      get(new_project_issue_path(project))

      expect(page.title).to eq("New <b>& Issue")
    end

    it "escapes an entity in the Issue title once" do
      issue = create(:issue, title: "a &amp; b")
      login_as(issue.user)

      get(issue_path(issue))

      source = response.body[%r{<title>.*?</title>}m]
      expect(source).to include("a &amp;amp; b")
      expect(source).not_to include("&amp;amp;amp;")
      expect(page.title).to eq("#{issue.identifier} a &amp; b")
    end

    it "is New, the key and Issue on the New Issue form" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      get(new_project_issue_path(project))

      expect(page.title).to eq("New HPRB Issue")
    end

    it "keeps the New Issue title after a failed create" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      post(project_issues_path(project), params: {issue: {title: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.title).to eq("New HPRB Issue")
    end

    it "is Edit, the identifier and title on the Edit Issue form" do
      project = create(:issues_project, key: "HPRB")
      issue = create(:issue, user: project.user, project:, title: "Some issue")
      login_as(project.user)

      get(edit_issue_path(issue))

      expect(page.title).to eq("Edit HPRB-#{issue.number} Some issue")
    end

    it "keeps the saved title on Edit Issue after a failed update" do
      issue = create(:issue, title: "Saved")
      login_as(issue.user)

      patch(issue_path(issue), params: {issue: {title: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.title).to eq("Edit #{issue.identifier} Saved")
    end

    it "keeps the heading text and span id on the Issue page" do
      issue = create(:issue, title: "Some issue")
      login_as(issue.user)

      get(issue_path(issue))

      span = page.find("h1 span")
      expect(page.title).to eq("#{issue.identifier} Some issue")
      expect(span[:id]).to eq("header_title_issue_#{issue.id}")
      expect(span.text).to eq("#{issue.identifier} Some issue")
    end
  end
end
