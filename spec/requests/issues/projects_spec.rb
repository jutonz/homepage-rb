require "rails_helper"

RSpec.describe Issues::ProjectsController do
  def row_texts
    page.all("[data-role=project]").map { it.text.squish }
  end

  def crumbs
    page.all("div.text-md a").map { [it.text, it[:href]] }
  end

  def issue_rows
    page.all("[data-role=issue]").map { it.text.squish }
  end

  def column_rows(label)
    page.all("section[aria-label='#{label}'] [data-role=issue]")
      .map { it.text.squish }
  end

  def column_labels
    page.all("[data-role=board-column]").map { it["aria-label"] }
  end

  describe "index" do
    it "redirects a signed-out visitor to sign in" do
      get(projects_path)

      expect(response).to redirect_to(new_session_path)
      expect(session[:return_to]).to eql(projects_path)
    end

    it "lists only my projects with their keys" do
      me, them = create_pair(:user)
      mine = create(:issues_project, user: me, name: "Mine", key: "MY")
      theirs = create(:issues_project, user: them, name: "Theirs")
      login_as(me)

      get(projects_path)

      expect(page).to have_link(href: project_path(mine))
      expect(row_texts).to eq(["MY Mine"])
      expect(page).not_to have_content(theirs.name)
      expect(page).not_to have_content("No projects yet")
    end

    it "lists projects by name" do
      user = create(:user)
      create(:issues_project, user:, name: "Beta", key: "B")
      create(:issues_project, user:, name: "Alpha", key: "A")
      login_as(user)

      get(projects_path)

      expect(row_texts).to eq(["A Alpha", "B Beta"])
    end

    it "shows an empty state with a link to add a project" do
      user = create(:user)
      login_as(user)

      get(projects_path)

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Projects")
      expect(page).to have_content("No projects yet")
      expect(page).to have_link("New Project", href: new_project_path)
      expect(page).to have_link("Labels", href: labels_path)
      expect(crumbs).to eq([["Home", home_path]])
    end
  end

  describe "new" do
    it "redirects a signed-out visitor to sign in" do
      get(new_project_path)

      expect(response).to redirect_to(new_session_path)
    end

    it "renders the form" do
      user = create(:user)
      login_as(user)

      get(new_project_path)

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "New Project")
      expect(crumbs).to eq([["Home", home_path], ["Projects", projects_path]])
      expect(page).to have_css("form[action='#{projects_path}']")
      expect(page).to have_field("Name")
      expect(page).to have_field("Key")
    end
  end

  describe "create" do
    it "redirects a signed-out visitor and creates nothing" do
      params = {project: {name: "Infra", key: "INF"}}

      post(projects_path, params:)

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Project.count).to eq(0)
    end

    it "creates a trimmed project for the current user" do
      user = create(:user)
      login_as(user)
      params = {project: {name: "  Infra  ", key: "  In-Fra  "}}

      post(projects_path, params:)

      project = Issues::Project.last
      expect(response).to redirect_to(project_path(project))
      expect(flash[:notice]).to eq("Project was successfully created.")
      expect(project.user).to eq(user)
      expect(project.name).to eq("Infra")
      expect(project.key).to eq("In-Fra")
    end

    it "rejects a blank name and keeps the key" do
      user = create(:user)
      login_as(user)
      params = {project: {name: "", key: "INF"}}

      post(projects_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_field("Key", with: "INF")
      expect(Issues::Project.count).to eq(0)
    end

    it "rejects a key that differs from mine only in case" do
      user = create(:user)
      create(:issues_project, user:, key: "INF")
      login_as(user)
      params = {project: {name: "Infra", key: "inf"}}

      post(projects_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("has already been taken")
      expect(page).to have_field("Name", with: "Infra")
      expect(Issues::Project.count).to eq(1)
    end

    it "rejects a name over 255 characters and keeps it" do
      user = create(:user)
      login_as(user)
      name = "a" * 256
      params = {project: {name:, key: "INF"}}

      post(projects_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(page).to have_field("Name", with: name)
      expect(Issues::Project.count).to eq(0)
    end
  end

  describe "show" do
    it "redirects a signed-out visitor to sign in" do
      project = create(:issues_project)

      get(project_path(project))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders an empty Flash stack outside main in the issues layout" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(project_path(project))

      expect(page).to have_css(
        "body > [data-role=flash-stack] [role=status]:empty"
      )
      expect(page).to have_css(
        "body > [data-role=flash-stack] [role=alert]:empty"
      )
      expect(page).to have_no_css("main [data-role=flash-stack]")
    end

    it "shows my project with its key, edit, and delete" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Infra", key: "INF")
      login_as(user)

      get(project_path(project))

      expect(response).to be_successful
      expect(page.find("h1").text.squish).to eq("Infra (INF)")
      expect(page).to have_no_css("div.flex", text: /Key:/)
      expect(crumbs).to eq([["Home", home_path], ["Projects", projects_path]])
      expect(page).to have_link(
        "New Issue",
        href: new_project_issue_path(project)
      )
      expect(page).to have_link("Edit", href: edit_project_path(project))
      expect(page).to have_css(
        "form[action='#{project_path(project)}'] " \
        "input[name=_method][value=delete]",
        visible: :all
      )
      expect(page).to have_css(
        "form[action='#{project_path(project)}'] " \
        "button[data-turbo-confirm='Are you sure?']",
        text: "Delete"
      )
    end

    it "gives the Board page a viewport-high body and an uncapped main" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(project_path(project))

      expect(page).to have_css("body.flex.flex-col.h-dvh")
      expect(page).to have_css(
        "main.flex-1.min-h-0.container.max-w-none.my-10"
      )
    end

    it "leaves the body and main of other pages unchanged" do
      user = create(:user)
      login_as(user)

      get(projects_path)

      expect(page).to have_css("body:not([class])")
      expect(page.find("main")[:class].split).to eq(
        %w[container mx-auto my-10 lg:mt-28 px-5 flex flex-col]
      )
    end

    it "shows no Issue count above the Board" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      create_list(:issue, 2, user:, project:)
      create_list(:issue, 3, user:, project: other)
      login_as(user)

      get(project_path(project))

      expect(page).to have_css("[data-role=board-column]", count: 6)
      expect(page).to have_no_css("div.flex", text: /Issues:/)
    end

    it "shows no Issue count for a project with no issues" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(project_path(project))

      expect(page).to have_css("[data-role=board-column]", count: 6)
      expect(page).to have_no_css("div.flex", text: /Issues:/)
    end

    it "shows the name and the key as typed in the heading" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Infra", key: "Hp")
      login_as(user)

      get(project_path(project))

      expect(page.find("h1").text.squish).to eq("Infra (Hp)")
    end

    it "shows markup in the name and key as literal text" do
      user = create(:user)
      project = create(
        :issues_project,
        user:,
        name: "<b>A&B</b>",
        key: "<i>"
      )
      login_as(user)

      get(project_path(project))

      expect(page.find("h1").text.squish).to eq("<b>A&B</b> (<i>)")
      expect(page).to have_no_css("h1 b, h1 i")
    end

    it "shows a Board with a column for each status in order" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(project_path(project))

      expect(column_labels).to eq(
        ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
      )
    end

    it "groups every issue by status, closed ones included, in order" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      old = create(
        :issue, user:, project:, title: "Old", status: :done,
        created_at: 2.days.ago
      )
      newer = create(
        :issue, user:, project:, title: "Newer", status: :done,
        created_at: 1.day.ago
      )
      gone = create(:issue, user:, project:, title: "Gone", status: :cancelled)
      open = create(:issue, user:, project:, title: "Open")
      late = create(:issue, user:, project:, title: "Late")
      old.reposition(target: newer, side: "before")
      late.reposition(target: open, side: "before")
      login_as(user)

      get(project_path(project))

      expect(column_rows("Done")).to eq(["P1-1 Old", "P1-2 Newer"])
      expect(column_rows("Cancelled")).to eq(["P1-3 Gone"])
      expect(column_rows("Backlog")).to eq(["P1-5 Late", "P1-4 Open"])
      expect(column_rows("Ready")).to eq([])
      expect(page).to have_link(href: issue_path(old))
      expect(page).to have_link(href: issue_path(gone))
      expect(page).to have_link(href: issue_path(open))
    end

    it "lists only this project's issues and only mine" do
      me, them = create_pair(:user)
      project = create(:issues_project, user: me, key: "HERE")
      other = create(:issues_project, user: me)
      create(:issue, user: me, project:, title: "Mine here")
      create(:issue, user: me, project: other, title: "Mine elsewhere")
      build(:issue, user: them, project:, title: "Theirs", number: 99)
        .save!(validate: false)
      login_as(me)

      get(project_path(project))

      expect(issue_rows).to eq(["HERE-1 Mine here"])
    end

    it "shows the identifier in grey before the title" do
      user = create(:user)
      project = create(:issues_project, user:, key: "web")
      create(:issue, user:, project:, title: "Fix it")
      login_as(user)

      get(project_path(project))

      expect(page).to have_css(
        "[data-role=issue] span.text-fg-muted", text: "web-1", exact_text: true
      )
    end

    it "shows no branch name or copy button on the issue cards" do
      user = create(:user)
      project = create(:issues_project, user:, key: "web")
      create(:issue, user:, project:, title: "Fix it")
      login_as(user)

      get(project_path(project))

      expect(page).to have_css("[data-role=issue]", text: "Fix it")
      expect(page).not_to have_css("[data-role=branch-name]")
      expect(page).not_to have_css("[data-controller=copy]")
    end

    it "loads the project of each listed issue once", :bullet do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      create_list(:issue, 3, user:, project:)
      login_as(user)

      get(project_path(project))

      expect(response).to be_successful
      expect(issue_rows.size).to eq(3)
    end

    def board_queries(project)
      get(project_path(project))
      sql_during { get(project_path(project)) }
        .reject { it.match?(/\A\s*SELECT .*FROM "users"|pg_|relname/m) }
    end

    def loader_for(project, status)
      id = Issues::BoardColumnLoaderComponent.frame_id(project, status)
      page.all("turbo-frame##{id}", visible: :all)
    end

    def blocked_board(user:, project:, cards:, links:)
      issues = create_list(:issue, cards, user:, project:)
      links.times do |i|
        create(
          :issues_link, source_issue: issues[i], target_issue: issues[i + 1]
        )
      end
      issues
    end

    it "marks a blocked card and lists its open blockers in a panel",
      :bullet do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      other_project = create(:issues_project, user:, key: "P2")
      blocked = create(:issue, user:, project:, title: "Waits")
      late = create(:issue, user:, project:, title: "<b>&", status: :ready)
      early = create(:issue, user:, project:, title: "Early")
      done = create(:issue, user:, project:, title: "Gone", status: :done)
      foreign = create(:issue, user:, project: other_project, title: "Far")
      [early, late, done, foreign].each do |blocker|
        create(:issues_link, source_issue: blocker, target_issue: blocked)
      end
      login_as(user)

      get(project_path(project))

      card = page.find("[data-role=issue][data-issue-id='#{blocked.id}']")
      expect(card).to have_css("[data-role=blocked-indicator] svg", count: 1)
      expect(card).to have_css(
        "[data-role=blocked-text]", text: "blocked by 2 open Issues"
      )
      panel = page.find("#blockers_issue_#{blocked.id}", visible: :all)
      rows = panel.all("li a", visible: :all)
      expect(rows.map { it.text(:all).squish }).to eq(
        ["P1-2 <b>&", "P1-3 Early"]
      )
      expect(rows.map { it["href"] }).to eq(
        [issue_path(late), issue_path(early)]
      )
      expect(panel).not_to have_css("b", visible: :all)
      expect(page).to have_css("[data-role=blocked-indicator]", count: 1)
      expect(page).to have_css(
        "[data-role=blockers-panel]", count: 1, visible: :all
      )
    end

    it "lists only the open same-Project blockers of a Card" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      other_project = create(:issues_project, user:, key: "P2")
      blocked = create(:issue, user:, project:, title: "Waits")
      first = create(:issue, user:, project:, title: "First")
      second = create(:issue, user:, project:, title: "Second", status: :ready)
      done = create(:issue, user:, project:, title: "Gone", status: :done)
      nix = create(:issue, user:, project:, title: "Nix", status: :cancelled)
      far = create(:issue, user:, project: other_project, title: "Far")
      near = create(:issue, user:, project:, title: "Near")
      [first, second, done, nix, far].each do |blocker|
        create(:issues_link, source_issue: blocker, target_issue: blocked)
      end
      create(:issues_link, :related, source_issue: near, target_issue: blocked)
      login_as(user)

      get(project_path(project))

      panel = page.find("#blockers_issue_#{blocked.id}", visible: :all)
      rows = panel.all("li a", visible: :all).map { it.text(:all).squish }
      expect(rows).to eq(["P1-2 First", "P1-3 Second"])
      card = page.find("[data-role=issue][data-issue-id='#{blocked.id}']")
      expect(card).to have_css(
        "[data-role=blocked-text]", text: "blocked by 2 open Issues"
      )
    end

    it "draws a ring and lists the direct Sub-issues of a Parent card",
      :bullet do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      parent = create(:issue, user:, project:, title: "Parent")
      done = create(:issue, user:, project:, parent:, title: "Fin",
        status: :done)
      open = create(:issue, user:, project:, parent:, title: "<b>&")
      create(:issue, user:, project:, parent: open, title: "Grand")
      create(:issue, user:, project:, title: "Lone")
      login_as(user)

      get(project_path(project))

      card = page.find("[data-role=issue][data-issue-id='#{parent.id}']")
      expect(card).to have_css("[data-role=sub-issue-progress]", count: 1)
      expect(card).to have_css(
        "[data-role=sub-issues-text]",
        text: ", 1 of 2 Sub-issues closed", visible: :all
      )
      panel = page.find("#sub_issues_panel_issue_#{parent.id}", visible: :all)
      rows = panel.all("li a", visible: :all).map { it.text(:all).squish }
      expect(rows).to eq(["P1-2 Fin", "P1-3 <b>&"])
      expect(panel.all("li a", visible: :all).map { it["href"] }).to eq(
        [issue_path(done), issue_path(open)]
      )
      expect(panel).not_to have_css("b", visible: :all)
      expect(page).to have_css("[data-role=sub-issue-progress]", count: 2)
      expect(page).to have_css(
        "[data-role=sub-issues-panel]", count: 2, visible: :all
      )
    end

    it "runs the same number of queries for any number of Parent cards" do
      small_user = create(:user)
      small = create(:issues_project, user: small_user)
      create_list(:issue, 3, user: small_user, project: small)
      large_user = create(:user)
      large = create(:issues_project, user: large_user)
      create_list(:issue, 5, user: large_user, project: large).each do |parent|
        create_list(
          :issue, 2, user: large_user, project: large, parent:
        )
      end
      login_as(small_user)
      small_count = board_queries(small).size
      login_as(large_user)
      large_count = board_queries(large).size

      expect(large_count).to eq(small_count)
    end

    it "renders 50 Cards of each over-long closed column and a loader" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      insert_issues(project, 120, status: "done", prefix: "D")
      insert_issues(
        project, 51, status: "cancelled", prefix: "C", start: 1000
      )
      create(:issue, user:, project:, title: "Open", status: :ready)
      login_as(user)

      get(project_path(project))

      done = page.all("[data-status=done] [data-role=issue]")
      cancelled = page.all("[data-status=cancelled] [data-role=issue]")
      expect(done.size).to eq(50)
      expect(done.first.text.squish).to eq("P1-1 D0")
      expect(cancelled.size).to eq(50)
      expect(column_rows("Ready").size).to eq(1)
      done_loader = loader_for(project, "done").sole
      last = Issue.find_by!(title: "D49")
      expect(done_loader["loading"]).to eq("lazy")
      expect(done_loader["src"]).to eq(
        project_board_column_path(project, "done", after: last.position)
      )
      expect(loader_for(project, "cancelled").size).to eq(1)
      expect(loader_for(project, "ready")).to be_empty
    end

    it "renders no loader for a closed column of exactly 50 or of none" do
      user = create(:user)
      project = create(:issues_project, user:)
      insert_issues(project, 50, status: "done", prefix: "D")
      login_as(user)

      get(project_path(project))

      expect(page.all("[data-status=done] [data-role=issue]").size).to eq(50)
      expect(page).not_to have_css("turbo-frame[loading=lazy]", visible: :all)
      list = page.find("[data-status=cancelled]")
      expect(list.native.children.size).to eq(0)
    end

    it "renders every Card of each open column over 50" do
      user = create(:user)
      project = create(:issues_project, user:)
      %w[backlog ready in_progress in_review].each_with_index do |status, i|
        insert_issues(
          project, 60, status:, prefix: status, start: i * 1000
        )
      end
      login_as(user)

      get(project_path(project))

      %w[backlog ready in_progress in_review].each do |status|
        expect(page.all("[data-status=#{status}] [data-role=issue]").size)
          .to eq(60)
      end
      expect(page).not_to have_css("turbo-frame[loading=lazy]", visible: :all)
    end

    it "counts every child of a Parent whose children sit on later pages" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      parent = create(:issue, user:, project:, title: "Parent", status: :done)
      insert_issues(project, 120, status: "done", prefix: "K", start: 10_000)
      Issue.where(project:)
        .where("title LIKE 'K%'").update_all(parent_id: parent.id)
      login_as(user)

      get(project_path(project))

      card = page.find("[data-role=issue][data-issue-id='#{parent.id}']")
      expect(page.all("[data-status=done] [data-role=issue]").size).to eq(50)
      expect(card).to have_css(
        "[data-role=sub-issues-text]",
        text: ", 120 of 120 Sub-issues closed", visible: :all
      )
      panel = page.find("#sub_issues_panel_issue_#{parent.id}", visible: :all)
      expect(panel.all("li a", visible: :all).size).to eq(120)
    end

    it "runs the same number of queries for 3 or 120 closed Issues" do
      small_user = create(:user)
      small = create(:issues_project, user: small_user)
      insert_issues(small, 3, status: "done", prefix: "D")
      large_user = create(:user)
      large = create(:issues_project, user: large_user)
      insert_issues(large, 120, status: "done", prefix: "D")
      login_as(small_user)
      small_count = board_queries(small).size
      login_as(large_user)

      large_count = board_queries(large).size

      expect(page.all("[data-role=issue]").size).to eq(50)
      expect(large_count).to eq(small_count)
    end

    it "marks no card when every blocker is closed or in another Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      other_project = create(:issues_project, user:)
      waits = create(:issue, user:, project:)
      done = create(:issue, user:, project:, status: :done)
      far = create(:issue, user:, project: other_project)
      create(:issues_link, source_issue: done, target_issue: waits)
      create(:issues_link, source_issue: far, target_issue: waits)
      login_as(user)

      get(project_path(project))

      expect(response).to be_successful
      expect(issue_rows.size).to eq(2)
      expect(page).not_to have_css("[data-role=blocked-indicator]")
      expect(page).not_to have_css("[data-role=blockers-panel]", visible: :all)
    end

    it "runs the same number of queries for any number of blocked cards" do
      small_user = create(:user)
      small = create(:issues_project, user: small_user)
      blocked_board(user: small_user, project: small, cards: 2, links: 1)
      large_user = create(:user)
      large = create(:issues_project, user: large_user)
      blocked_board(user: large_user, project: large, cards: 30, links: 25)
      none_user = create(:user)
      none = create(:issues_project, user: none_user)
      create_list(:issue, 3, user: none_user, project: none)
      login_as(small_user)
      small_count = board_queries(small).size
      login_as(large_user)
      large_count = board_queries(large).size
      expect(page).to have_css("[data-role=blocked-indicator]", count: 25)
      login_as(none_user)
      none_count = board_queries(none).size

      expect(small_count).to eq(7)
      expect(large_count).to eq(small_count)
      expect(none_count).to eq(6)
    end

    it "runs no more queries with closed and other-Project blockers" do
      user = create(:user)
      project = create(:issues_project, user:)
      other_project = create(:issues_project, user:)
      issues = create_list(:issue, 6, user:, project:)
      issues.each do |issue|
        done = create(:issue, user:, project:, status: :done)
        far = create(:issue, user:, project: other_project)
        create(:issues_link, source_issue: done, target_issue: issue)
        create(:issues_link, source_issue: far, target_issue: issue)
      end
      create(:issues_link, source_issue: issues[0], target_issue: issues[1])
      login_as(user)

      count = board_queries(project).size

      expect(count).to eq(7)
      expect(page).to have_css("[data-role=blocked-indicator]", count: 1)
    end

    it "shows each card's Labels in name order, ignoring case" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      labels = %w[c A b].map { create(:issues_label, user:, name: it) }
      first, second = create_pair(:issue, user:, project:)
      plain = create(:issue, user:, project:)
      [first, second].each do |issue|
        labels.each { create(:issues_issue_label, issue:, label: it) }
      end
      login_as(user)

      get(project_path(project))

      lists = [first, second].map do |issue|
        page.all("[data-issue-id='#{issue.id}'] ul[aria-label='Labels'] li")
          .map { it.text.squish }
      end
      expect(lists).to eq([%w[A b c], %w[A b c]])
      expect(page).to have_css("ul[aria-label='Labels']", count: 2)
      expect(page.find("[data-issue-id='#{plain.id}']")).not_to have_css("ul")
    end

    it "shows every issue of a status with no pagination" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      create_list(:issue, 21, user:, project:)
      login_as(user)

      get(project_path(project))

      expect(column_rows("Backlog").size).to eq(21)
      expect(page).not_to have_css("nav.pagination")
      expect(page).not_to have_link("2", href: project_path(project, page: 2))
    end

    it "shows six empty columns and no empty message" do
      user = create(:user)
      project = create(:issues_project, user:)
      login_as(user)

      get(project_path(project))

      expect(column_labels.size).to eq(6)
      expect(issue_rows).to eq([])
      expect(page).not_to have_content("No issues yet")
    end

    it "shows no status pill and escapes markup in a title" do
      user = create(:user)
      project = create(:issues_project, user:, key: "P1")
      create(:issue, user:, project:, title: "<b>x</b> & y")
      login_as(user)

      get(project_path(project))

      expect(issue_rows).to eq(["P1-1 <b>x</b> & y"])
      expect(page).not_to have_css("[data-role=issue] b")
    end

    it "marks each card as not draggable by the browser" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      login_as(user)

      get(project_path(project))

      expect(page).to have_css(
        "[data-role=issue][draggable=false][data-issue-id='#{issue.id}']" \
        "[data-position-url='#{issue_position_path(issue)}']"
      )
    end

    it "returns not found for another user's project" do
      user = create(:user)
      project = create(:issues_project)
      login_as(user)

      get(project_path(project))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "edit" do
    it "redirects a signed-out visitor to sign in" do
      project = create(:issues_project)

      get(edit_project_path(project))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders the form for my project" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Infra", key: "INF")
      login_as(user)

      get(edit_project_path(project))

      expect(response).to be_successful
      expect(page).to have_css("h1", text: "Edit Project")
      expect(crumbs).to eq(
        [
          ["Home", home_path],
          ["Projects", projects_path],
          ["Infra", project_path(project)]
        ]
      )
      expect(page).to have_css("form[action='#{project_path(project)}']")
      expect(page).to have_field("Name", with: "Infra")
      expect(page).to have_field("Key", with: "INF")
      expect(page).to have_button("Update Project")
    end

    it "returns not found for another user's project" do
      user = create(:user)
      project = create(:issues_project)
      login_as(user)

      get(edit_project_path(project))

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "update" do
    it "redirects a signed-out visitor and changes nothing" do
      project = create(:issues_project, name: "Before")
      params = {project: {name: "After"}}

      patch(project_path(project), params:)

      expect(response).to redirect_to(new_session_path)
      expect(project.reload.name).to eq("Before")
    end

    it "updates my project and leaves others alone" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Before", key: "B")
      bystander = create(:issues_project, user:, name: "Bystander")
      login_as(user)
      params = {project: {name: " After ", key: " A "}}

      patch(project_path(project), params:)

      project.reload
      expect(response).to redirect_to(project_path(project))
      expect(flash[:notice]).to eq("Project was successfully updated.")
      expect(project.name).to eq("After")
      expect(project.key).to eq("A")
      expect(bystander.reload.name).to eq("Bystander")
    end

    it "rejects a blank name and shows the stored name" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Before", key: "B")
      login_as(user)
      params = {project: {name: "", key: "FRESH"}}

      patch(project_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("can't be blank")
      expect(page).to have_css("h1", text: "Edit Project")
      expect(page).to have_link("Before", href: project_path(project))
      expect(page).to have_field("Key", with: "FRESH")
      expect(project.reload.name).to eq("Before")
      expect(project.key).to eq("B")
    end

    it "rejects a name over 255 characters and keeps it" do
      user = create(:user)
      project = create(:issues_project, user:, name: "Before", key: "B")
      login_as(user)
      name = "a" * 256
      params = {project: {name:}}

      patch(project_path(project), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_content("is too long")
      expect(page).to have_field("Name", with: name)
      expect(page).to have_link("Before", href: project_path(project))
      expect(project.reload.name).to eq("Before")
    end

    it "returns not found for another user's project" do
      user = create(:user)
      project = create(:issues_project, name: "Before")
      login_as(user)
      params = {project: {name: "After"}}

      patch(project_path(project), params:)

      expect(response).to have_http_status(:not_found)
      expect(project.reload.name).to eq("Before")
    end
  end

  describe "destroy" do
    it "redirects a signed-out visitor and deletes nothing" do
      project = create(:issues_project)

      delete(project_path(project))

      expect(response).to redirect_to(new_session_path)
      expect(Issues::Project.exists?(project.id)).to be(true)
    end

    it "deletes my project and leaves others alone" do
      user = create(:user)
      project = create(:issues_project, user:)
      bystander = create(:issues_project, user:)
      login_as(user)

      delete(project_path(project))

      expect(response).to redirect_to(projects_path)
      expect(response).to have_http_status(:see_other)
      expect(flash[:notice]).to eq("Project was successfully deleted.")
      expect(Issues::Project.exists?(project.id)).to be(false)
      expect(Issues::Project.exists?(bystander.id)).to be(true)
    end

    it "refuses to delete a project with issues and says how many" do
      user = create(:user)
      project = create(:issues_project, user:)
      issues = create_list(:issue, 2, user:, project:)
      create(:issue, user:)
      login_as(user)

      delete(project_path(project))

      expect(response).to redirect_to(project_path(project))
      expect(response).to have_http_status(:see_other)
      expect(flash[:alert]).to eq(
        "Project still has 2 issues. Delete them first."
      )
      expect(Issues::Project.exists?(project.id)).to be(true)
      expect(Issue.where(id: issues.map(&:id)).count).to eq(2)

      follow_redirect!

      expect(page.find("h1").text.squish).to eq(
        "#{project.name} (#{project.key})"
      )
      expect(page).to have_css("[data-role=board-column]", count: 6)
      expect(page).to have_no_css("div.flex", text: /Issues:/)
    end

    it "uses the singular for a project with one issue" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      login_as(user)

      delete(project_path(project))

      expect(response).to redirect_to(project_path(project))
      expect(response).to have_http_status(:see_other)
      expect(flash[:alert]).to eq(
        "Project still has 1 issue. Delete them first."
      )
      expect(Issues::Project.exists?(project.id)).to be(true)
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "returns not found for another user's project" do
      user = create(:user)
      project = create(:issues_project)
      login_as(user)

      delete(project_path(project))

      expect(response).to have_http_status(:not_found)
      expect(Issues::Project.exists?(project.id)).to be(true)
    end
  end

  describe "page title" do
    it "is Projects on the index with no Projects" do
      login_as(create(:user))

      get(projects_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Projects")
    end

    it "is Projects on the index with a Project" do
      user = create(:user)
      create(:issues_project, user:)
      login_as(user)

      get(projects_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Projects")
    end

    it "is New Project on the form" do
      login_as(create(:user))

      get(new_project_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("New Project")
    end

    it "keeps the New Project title after a failed create" do
      login_as(create(:user))

      post(projects_path, params: {project: {name: "", key: "X"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.title).to eq("New Project")
    end

    it "is the key as typed on the Board, upper case" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      get(project_path(project))

      expect(page.title).to eq("HPRB")
    end

    it "is the key as typed on the Board, mixed case" do
      project = create(:issues_project, key: "HomeP")
      login_as(project.user)

      get(project_path(project))

      expect(page.title).to eq("HomeP")
    end

    it "is Edit and the key on the Edit Project form" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      get(edit_project_path(project))

      expect(page.title).to eq("Edit HPRB")
    end

    it "keeps the saved key on Edit Project after a failed update" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      patch(
        project_path(project),
        params: {project: {name: "", key: "ZZ"}}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.title).to eq("Edit HPRB")
    end

    it "shows a key with markup characters on the Board as plain text" do
      project = create(:issues_project, key: "<b>&")
      login_as(project.user)

      get(project_path(project))

      expect(page.title).to eq("<b>&")
      expect(page.find("h1").text.squish).to include("(<b>&)")
    end

    it "shows a key with markup characters on Edit Project as plain text" do
      project = create(:issues_project, key: "<b>&")
      login_as(project.user)

      get(edit_project_path(project))

      expect(page.title).to eq("Edit <b>&")
    end

    it "shows the new key on the Board after a key change" do
      project = create(:issues_project, key: "OLD")
      project.update!(key: "FRESH")
      login_as(project.user)

      get(project_path(project))

      expect(page.title).to eq("FRESH")
    end

    it "shows the new key on Edit Project after a key change" do
      project = create(:issues_project, key: "OLD")
      project.update!(key: "FRESH")
      login_as(project.user)

      get(edit_project_path(project))

      expect(page.title).to eq("Edit FRESH")
    end

    it "shows the new key on New Issue after a key change" do
      project = create(:issues_project, key: "OLD")
      project.update!(key: "FRESH")
      login_as(project.user)

      get(new_project_issue_path(project))

      expect(page.title).to eq("New FRESH Issue")
    end

    it "shows the new key on the Issue page after a key change" do
      project = create(:issues_project, key: "OLD")
      issue = create(:issue, user: project.user, project:)
      project.update!(key: "FRESH")
      login_as(project.user)

      get(issue_path(issue))

      expect(page.title).to eq("FRESH-#{issue.number} #{issue.title}")
    end

    it "shows the new key on Edit Issue after a key change" do
      project = create(:issues_project, key: "OLD")
      issue = create(:issue, user: project.user, project:)
      project.update!(key: "FRESH")
      login_as(project.user)

      get(edit_issue_path(issue))

      expect(page.title).to eq("Edit FRESH-#{issue.number} #{issue.title}")
    end

    it "leaves the Board heading as Name (KEY)" do
      project = create(:issues_project, name: "Infra", key: "INF")
      login_as(project.user)

      get(project_path(project))

      expect(page.title).to eq("INF")
      expect(page.find("h1").text.squish).to eq("Infra (INF)")
    end
  end
end
