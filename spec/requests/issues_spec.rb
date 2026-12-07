require "rails_helper"

RSpec.describe IssuesController do
  def crumbs
    page.all("div.text-md a").map { [it.text, it[:href]] }
  end

  describe "index" do
    it "returns not found" do
      user = create(:user)
      login_as(user)

      get(issues_path)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "new" do
    it "redirects a signed-out visitor to sign in" do
      get(new_issue_path)

      expect(response).to redirect_to(new_session_path)
    end

    it "renders the form" do
      user = create(:user)
      create(:issues_project, user:)
      login_as(user)

      get(new_issue_path)

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "New Issue")
      expect(crumbs).to eq([["Home", home_path], ["Projects", projects_path]])
      expect(page).to have_field("Title")
    end

    it "preselects a project I own" do
      user = create(:user)
      create(:issues_project, user:, name: "Alpha")
      beta = create(:issues_project, user:, name: "Beta")
      login_as(user)

      get(new_issue_path(project_id: beta.id))

      options = page.all("select[name='issue[project_id]'] option")
      expect(options.map(&:text)).to eq(["Alpha", "Beta"])
      expect(page).to have_css(
        "select[name='issue[project_id]'] " \
        "option[selected][value='#{beta.id}']"
      )
      expect(crumbs).to eq(
        [
          ["Home", home_path],
          ["Projects", projects_path],
          ["Beta", project_path(beta)]
        ]
      )
    end

    it "ignores a project I do not own" do
      me, them = create_pair(:user)
      create(:issues_project, user: me, name: "Mine")
      theirs = create(:issues_project, user: them, name: "Theirs")
      login_as(me)

      get(new_issue_path(project_id: theirs.id))

      expect(response).to be_successful
      expect(page).to have_field("Title")
      options = page.all("select[name='issue[project_id]'] option")
      expect(options.map(&:text)).to eq(["Select a project", "Mine"])
      expect(page).not_to have_css(
        "select[name='issue[project_id]'] option[selected]"
      )
      expect(page).not_to have_content("Theirs")
      expect(crumbs).to eq([["Home", home_path], ["Projects", projects_path]])
    end

    it "lists only my projects by name, with a blank prompt first" do
      me, them = create_pair(:user)
      create(:issues_project, user: me, name: "Beta")
      create(:issues_project, user: me, name: "Alpha")
      create(:issues_project, user: them, name: "Theirs")
      login_as(me)

      get(new_issue_path)

      options = page.all("select[name='issue[project_id]'] option")
      expect(options.map(&:text)).to eq(["Select a project", "Alpha", "Beta"])
      expect(page).not_to have_content("Theirs")
    end

    it "asks me to create a project first when I have none" do
      user = create(:user)
      create(:issues_project, name: "Theirs")
      login_as(user)

      get(new_issue_path)

      expect(response).to be_successful
      expect(page).to have_content("Create a project first")
      expect(page).to have_link("New Project", href: new_project_path)
      expect(page).not_to have_field("Title")
      expect(page).not_to have_css("select")
    end
  end

  describe "create" do
    it "redirects a signed-out visitor and creates nothing" do
      params = {issue: {title: "Nope"}}

      post(issues_path, params:)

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
          description: "**Bold**\r\ntext\rend",
          project_id: project.id
        }
      }

      post(issues_path, params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully created.")
      expect(issue.user).to eq(user)
      expect(issue.project).to eq(project)
      expect(issue.title).to eq("Fix it")
      expect(issue.description).to eq("**Bold**\ntext\nend")
    end

    it "numbers each new issue from its project counter" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      bystander = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", project_id: project.id}}

      post(issues_path, params:)
      post(issues_path, params:)

      numbers = project.issues.order(:number).map(&:identifier)
      expect(numbers).to eq(["INFRA-1", "INFRA-2"])
      expect(project.reload.last_issue_number).to eq(2)
      expect(bystander.reload.last_issue_number).to eq(0)
    end

    it "takes no number when the create is refused" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "", project_id: project.id}}

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issue.count).to eq(0)
      expect(project.reload.last_issue_number).to eq(0)
    end

    it "stores a pull request URL" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      url = "https://github.com/o/r/pull/1"
      params = {issue: {title: "Fix it", pr_url: url, project_id: project.id}}

      post(issues_path, params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.pr_url).to eq(url)
    end

    it "stores a blank pull request URL as nil" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", pr_url: "  ", project_id: project.id}}

      post(issues_path, params:)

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
          pr_url: "ftp://example.com/x",
          project_id: project.id
        }
      }

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is not a valid http(s) URL")
      expect(page).to have_field("Title", with: "Fix it")
      expect(Issue.count).to eq(0)
    end

    it "defaults the status to backlog" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", project_id: project.id}}

      post(issues_path, params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.status).to eq("backlog")
    end

    it "creates an issue with the chosen status" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {
        issue: {title: "Fix it", status: "in_progress", project_id: project.id}
      }

      post(issues_path, params:)

      issue = Issue.last
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.status).to eq("in_progress")
    end

    it "rejects a blank status and creates nothing" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", status: "", project_id: project.id}}

      post(issues_path, params:)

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
          description: "Keep this text",
          project_id: project.id
        }
      }

      post(issues_path, params:)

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
      params = {issue: {title:, project_id: project.id}}

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(page).to have_field("Title", with: title)
      expect(Issue.count).to eq(0)
    end

    it "rejects a project of another user and shows the form" do
      user = create(:user)
      create(:issues_project, user:, name: "Mine")
      theirs = create(:issues_project, name: "Theirs")
      login_as(user)
      params = {issue: {title: "Fix it", project_id: theirs.id}}

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".issue_project span.error", text: "must exist")
      expect(page).to have_field("Title", with: "Fix it")
      expect(page).not_to have_content("Theirs")
      expect(crumbs).to eq([["Home", home_path], ["Projects", projects_path]])
      expect(Issue.count).to eq(0)
    end

    it "rejects a project that does not exist" do
      user = create(:user)
      create(:issues_project, user:)
      login_as(user)
      params = {issue: {title: "Fix it", project_id: 0}}

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".issue_project span.error", text: "must exist")
      expect(Issue.count).to eq(0)
    end

    it "asks me to create a project first when I have none" do
      user = create(:user)
      login_as(user)
      params = {issue: {title: "Fix it"}}

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("Create a project first")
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

      expect(page).to have_css(".prose + section#issue_links h2", text: "Links")
      expect(page).to have_link(
        "#{other.identifier} Other one", href: issue_path(other)
      )
    end

    it "shows the links section for an issue with no links" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css("#issue_links h2", text: "Links")
      expect(page).to have_css("#issue_links form")
      expect(page).not_to have_css("#issue_links h3")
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

    it "ignores an identifier in the path" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project:)
      login_as(user)

      get("/issues/INFRA-1")

      expect(response).to have_http_status(:not_found)
    end

    it "shows the status pill between the header and the description" do
      user = create(:user)
      issue = create(
        :issue,
        user:,
        status: :in_progress,
        description: "Some text"
      )
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css("div.mb-4 span", text: "In Progress")
      expect(page.native.to_html).to match(
        /<h1.*In Progress.*class="prose/m
      )
    end

    it "shows the branch name with a copy button below the pill" do
      user = create(:user)
      issue = create(
        :issue,
        :with_pr_url,
        user:,
        project_key: "INFRA",
        description: "Some text"
      )
      issue.update!(number: 3)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css(
        "[data-role=branch-name] code.font-mono",
        text: "jutonz/INFRA-3",
        exact_text: true
      )
      expect(page).to have_css(
        "[data-role=branch-name] button[data-controller=copy]" \
        "[data-copy-value-value='jutonz/INFRA-3']",
        text: "Copy"
      )
      expect(page).not_to have_css("[data-role=branch-name] code button")
      expect(page.native.to_html).to match(
        /Backlog.*data-role="branch-name".*class="prose/m
      )
      expect(page).to have_css("div.mb-4 span", text: "Backlog")
      expect(page).to have_css("div.mb-4 a", text: "Pull request")
      expect(page).not_to have_css("div.mb-4 [data-role=branch-name]")
    end

    it "links to the pull request beside the status pill" do
      user = create(:user)
      issue = create(:issue, :with_pr_url, user:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css(
        "div.mb-4 a[href='#{issue.pr_url}'][target='_blank']" \
        "[rel='noopener noreferrer']",
        text: "Pull request"
      )
    end

    it "shows no pull request link when there is none" do
      user = create(:user)
      issue = create(:issue, user:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css("div.mb-4 span", text: "Backlog")
      expect(page).not_to have_link("Pull request")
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

    it "selects the current project among only my projects" do
      me = create(:user)
      current = create(:issues_project, user: me, name: "Beta")
      create(:issues_project, user: me, name: "Alpha")
      create(:issues_project, name: "Theirs")
      issue = create(:issue, user: me, project: current)
      login_as(me)

      get(edit_issue_path(issue))

      options = page.all("select[name='issue[project_id]'] option")
      expect(options.map(&:text)).to eq(["Alpha", "Beta"])
      expect(page).to have_select("Project", selected: "Beta")
      expect(page).not_to have_content("Theirs")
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

    it "moves my issue to another of my projects" do
      user = create(:user)
      issue = create(:issue, user:)
      source = issue.project
      target = create(:issues_project, user:, key: "OPS")
      create(:issue, user:, project: target)
      login_as(user)
      params = {issue: {project_id: target.id}}

      patch(issue_path(issue), params:)

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:notice]).to eq("Issue was successfully updated.")
      expect(issue.reload.project).to eq(target)
      expect(issue.identifier).to eq("OPS-2")
      expect(target.reload.last_issue_number).to eq(2)
      expect(source.reload.last_issue_number).to eq(1)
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

    it "rejects a project of another user and keeps the project" do
      user = create(:user)
      issue = create(:issue, user:)
      original = issue.project
      theirs = create(:issues_project, name: "Theirs")
      login_as(user)
      params = {issue: {project_id: theirs.id}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("must exist")
      expect(page).to have_link(original.name, href: project_path(original))
      expect(page).not_to have_content("Theirs")
      expect(issue.reload.project).to eq(original)
      expect(issue.number).to eq(1)
      expect(original.reload.last_issue_number).to eq(1)
      expect(theirs.reload.last_issue_number).to eq(0)
    end

    it "rejects a project that does not exist and keeps the project" do
      user = create(:user)
      issue = create(:issue, user:)
      original = issue.project
      login_as(user)
      params = {issue: {project_id: 0}}

      patch(issue_path(issue), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("must exist")
      expect(page).to have_link(original.name, href: project_path(original))
      expect(issue.reload.project).to eq(original)
      expect(issue.number).to eq(1)
      expect(original.reload.last_issue_number).to eq(1)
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
    def label_names
      page.all("input[name='issue[label_ids][]'][type=checkbox]").map do
        page.find("label[for='#{it[:id]}']").text
      end
    end

    def shown_labels
      page.all("ul[aria-label='Labels'] li").map { it.text.squish }
    end

    it "offers my labels in name order on new and edit, not theirs" do
      user = create(:user)
      create(:issues_label, user:, name: "Zed")
      create(:issues_label, user:, name: "apple")
      create(:issues_label, name: "Theirs")
      issue = create(:issue, user:)
      login_as(user)

      get(new_issue_path)
      on_new = label_names
      get(edit_issue_path(issue))

      expect(on_new).to eq(%w[apple Zed])
      expect(label_names).to eq(%w[apple Zed])
    end

    it "shows no label field to a user without labels" do
      user = create(:user)
      create(:issues_label, name: "Theirs")
      create(:issues_project, user:)
      login_as(user)

      get(new_issue_path)

      expect(page).to have_field("Title")
      expect(page).not_to have_css("[name='issue[label_ids][]']", visible: :all)
    end

    it "creates an issue with the checked labels" do
      user = create(:user)
      project = create(:issues_project, user:)
      bug = create(:issues_label, user:, name: "Bug")
      ui = create(:issues_label, user:, name: "ui")
      create(:issues_label, user:, name: "Unchecked")
      login_as(user)
      params = {
        issue: {title: "Fix", project_id: project.id,
                label_ids: ["", bug.id, ui.id]}
      }

      post(issues_path, params:)
      follow_redirect!

      expect(shown_labels).to eq(%w[Bug ui])
    end

    it "creates an issue without labels when none are checked" do
      user = create(:user)
      project = create(:issues_project, user:)
      create(:issues_label, user:)
      login_as(user)
      params = {issue: {title: "Fix", project_id: project.id, label_ids: [""]}}

      post(issues_path, params:)

      expect(Issue.last.labels).to be_empty
    end

    it "drops another user's label id and an unknown id" do
      user = create(:user)
      project = create(:issues_project, user:)
      mine = create(:issues_label, user:)
      theirs = create(:issues_label)
      login_as(user)
      params = {
        issue: {title: "Fix", project_id: project.id,
                label_ids: ["", mine.id, theirs.id, 0]}
      }

      post(issues_path, params:)

      expect(response).to have_http_status(:found)
      expect(Issue.last.labels).to eq([mine])
      expect(Issues::IssueLabel.count).to eq(1)
    end

    it "drops another user's label id on update" do
      user = create(:user)
      issue = create(:issue, user:)
      mine = create(:issues_label, user:)
      theirs = create(:issues_label)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "T", label_ids: ["", mine.id, theirs.id]}}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.labels).to eq([mine])
    end

    it "swaps labels on update and leaves other issues alone" do
      user = create(:user)
      issue = create(:issue, user:)
      bystander = create(:issue, user:)
      keep = create(:issues_label, user:, name: "Keep")
      drop = create(:issues_label, user:, name: "Drop")
      add = create(:issues_label, user:, name: "Add")
      create(:issues_issue_label, issue:, label: keep)
      create(:issues_issue_label, issue:, label: drop)
      create(:issues_issue_label, issue: bystander, label: drop)
      login_as(user)

      patch(
        issue_path(issue),
        params: {issue: {title: "T", label_ids: ["", keep.id, add.id]}}
      )
      follow_redirect!

      expect(shown_labels).to eq(%w[Add Keep])
      expect(bystander.reload.labels).to eq([drop])
    end

    it "clears every label when none is checked" do
      user = create(:user)
      issue = create(:issue, user:)
      label = create(:issues_label, user:)
      create(:issues_issue_label, issue:, label:)
      login_as(user)

      patch(issue_path(issue), params: {issue: {title: "T", label_ids: [""]}})
      follow_redirect!

      expect(page).not_to have_css("ul[aria-label='Labels']")
      expect(issue.reload.labels).to be_empty
    end

    it "keeps stored labels and the checked boxes when update fails" do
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
      expect(issue.reload.labels).to eq([stored])
      expect(page).to have_checked_field("Chosen")
      expect(page).to have_unchecked_field("Stored")
    end

    it "creates no label link and keeps the boxes when create fails" do
      user = create(:user)
      project = create(:issues_project, user:)
      chosen = create(:issues_label, user:, name: "Chosen")
      login_as(user)
      params = {
        issue: {title: "", project_id: project.id, label_ids: ["", chosen.id]}
      }

      post(issues_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(Issues::IssueLabel.count).to eq(0)
      expect(Issue.count).to eq(0)
      expect(page).to have_checked_field("Chosen")
    end

    it "shows pills in name order between status and branch name" do
      user = create(:user)
      issue = create(:issue, user:)
      %w[zed Apple mid].each do |name|
        label = create(:issues_label, user:, name:)
        create(:issues_issue_label, issue:, label:)
      end
      login_as(user)

      get(issue_path(issue))

      expect(shown_labels).to eq(%w[Apple mid zed])
      expect(page.native.to_html).to match(
        /Backlog.*aria-label="Labels".*data-role="branch-name"/m
      )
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

    it "shows no label row for an issue without labels" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_label, user:)
      login_as(user)

      get(issue_path(issue))

      expect(page).to have_css("[data-role='branch-name']")
      expect(page).not_to have_css("ul[aria-label='Labels']")
    end
  end
end
