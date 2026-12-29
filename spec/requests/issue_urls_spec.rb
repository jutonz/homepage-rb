require "rails_helper"

RSpec.describe "Issue and Project URLs", type: :request do
  describe "an Issue at its identifier" do
    it "shows the page and does not redirect" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      get("/issues/HPRB-#{issue.number}")

      expect(response).to have_http_status(:ok)
      expect(page.find("h1").text.squish)
        .to start_with("HPRB-#{issue.number} #{issue.title}")
    end

    it "shows the comment edit page and does not redirect" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      get("/issues/INFRA-#{issue.number}/comments/#{comment.id}/edit")

      expect(response).to have_http_status(:ok)
    end
  end

  describe "a Project at its key" do
    it "shows the page and does not redirect" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      get("/projects/HPRB")

      expect(response).to have_http_status(:ok)
      expect(page.find("h1").text).to include(issue.project.name)
    end

    it "opens the Project whose digits key equals another Project's id" do
      user = create(:user)
      other = create(:issues_project, user:, key: "INFRA")
      digits = create(:issues_project, user:, key: other.id.to_s)
      login_as(user)

      get("/projects/#{other.id}")

      expect(response).to have_http_status(:ok)
      expect(page.find("h1").text).to include(digits.name)
    end
  end

  describe "links and form actions" do
    it "points the Issue page at identifier paths" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      base = "/issues/INFRA-#{issue.number}"
      login_as(issue.user)

      get(base)

      hrefs = page.all("[href]").map { it[:href] }
      actions = page.all("[action]").map { it[:action] }
      expect(hrefs).to include("#{base}/comments/#{comment.id}/edit")
      expect(actions).to include("#{base}/label_set")
      expect(actions).to include("#{base}/comments")
    end

    it "points the Project page at key paths" do
      issue = create(:issue, project_key: "In-fra x")
      login_as(issue.user)

      get("/projects/In-fra%20x")

      hrefs = page.all("[href]").map { it[:href] }
      expect(hrefs).to include("/issues/In-fra%20x-#{issue.number}")
      expect(hrefs).to include("/projects/In-fra%20x/issues/new")
    end

    it "points the Project edit form at the key path" do
      project = create(:issues_project, key: "INFRA")
      login_as(project.user)

      get("/projects/INFRA/edit")

      expect(page.find("form[action='/projects/INFRA']")).to be_present
    end
  end

  describe "nested Issue actions at an identifier path" do
    it "changes the status" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      patch("/issues/INFRA-#{issue.number}/status", params: {status: "done"})

      expect(issue.reload.status).to eq("done")
    end

    it "changes the position" do
      issue = create(:issue, project_key: "INFRA")
      target = create(:issue, user: issue.user, project: issue.project)
      login_as(issue.user)

      patch(
        "/issues/INFRA-#{issue.number}/position",
        params: {target_id: target.id, side: "after"}
      )

      expect(response).to have_http_status(:no_content)
      expect(issue.project.issues.order(:position).to_a)
        .to eq([target, issue])
    end

    it "creates a comment" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      post(
        "/issues/INFRA-#{issue.number}/comments",
        params: {comment: {body: "first"}}
      )

      expect(issue.comments.pluck(:body)).to eq(["first"])
    end

    it "updates a comment" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      patch(
        "/issues/INFRA-#{issue.number}/comments/#{comment.id}",
        params: {comment: {body: "second"}}
      )

      expect(comment.reload.body).to eq("second")
    end

    it "deletes a comment" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      delete("/issues/INFRA-#{issue.number}/comments/#{comment.id}")

      expect(issue.comments.reload).to be_empty
    end

    it "shows a comment" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      get("/issues/INFRA-#{issue.number}/comments/#{comment.id}")

      expect(response).to have_http_status(:ok)
    end

    it "creates an Issue link" do
      issue = create(:issue, project_key: "INFRA")
      other = create(:issue, user: issue.user, project: issue.project)
      login_as(issue.user)

      post(
        "/issues/INFRA-#{issue.number}/links",
        params: {link: {type: "blocks", issue_id: other.id}}
      )

      expect(Issues::Link.last.source_issue).to eq(issue)
    end

    it "deletes an Issue link" do
      source = create(:issue, project_key: "INFRA")
      link = create(:issues_link, source_issue: source)
      login_as(source.user)

      delete("/issues/INFRA-#{source.number}/links/#{link.id}")

      expect(Issues::Link.count).to eq(0)
    end

    it "searches for link candidates" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      get("/issues/INFRA-#{issue.number}/link_search?type=blocks&query=a")

      expect(response).to have_http_status(:ok)
    end

    it "sets the parent" do
      issue = create(:issue, project_key: "INFRA")
      parent = create(:issue, user: issue.user, project: issue.project)
      login_as(issue.user)

      patch(
        "/issues/INFRA-#{issue.number}/parent",
        params: {parent_id: parent.id}
      )

      expect(issue.reload.parent).to eq(parent)
    end

    it "clears the parent" do
      parent = create(:issue, project_key: "INFRA")
      issue = create(
        :issue, user: parent.user, project: parent.project, parent:
      )
      login_as(issue.user)

      delete("/issues/INFRA-#{issue.number}/parent")

      expect(issue.reload.parent).to be_nil
    end

    it "searches for parent candidates" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      get("/issues/INFRA-#{issue.number}/parent_search?query=a")

      expect(response).to have_http_status(:ok)
    end

    it "updates the label set" do
      issue = create(:issue, project_key: "INFRA")
      label = create(:issues_label, user: issue.user)
      login_as(issue.user)

      patch(
        "/issues/INFRA-#{issue.number}/label_set",
        params: {label_ids: [label.id]}
      )

      expect(issue.reload.labels).to eq([label])
    end
  end

  describe "the new-Issue form at a key path" do
    it "shows the form" do
      project = create(:issues_project, key: "OPS")
      login_as(project.user)

      get("/projects/OPS/issues/new")

      expect(response).to have_http_status(:ok)
    end

    it "creates the Issue in that Project and redirects to it" do
      project = create(:issues_project, key: "OPS")
      login_as(project.user)

      post("/projects/OPS/issues", params: {issue: {title: "Made here"}})

      created = project.issues.find_by!(title: "Made here")
      expect(response).to redirect_to("/issues/OPS-#{created.number}")
    end
  end

  describe "a numeric Issue path" do
    it "redirects a GET to the identifier path with a 302" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      get("/issues/#{issue.id}")

      expect(response).to have_http_status(:found)
      expect(response.location)
        .to end_with("/issues/HPRB-#{issue.number}")
    end

    it "keeps the rest of the path and the query string" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      get("/issues/#{issue.id}/comments/#{comment.id}/edit?x=1")

      expect(response).to have_http_status(:found)
      expect(URI(response.location).request_uri).to eq(
        "/issues/INFRA-#{issue.number}/comments/#{comment.id}/edit?x=1"
      )
    end

    it "runs a PATCH by database id and redirects to the identifier" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      patch("/issues/#{issue.id}/status", params: {status: "done"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to("/issues/INFRA-#{issue.number}")
      expect(issue.reload.status).to eq("done")
    end

    it "runs a position PATCH by database id" do
      issue = create(:issue, project_key: "INFRA")
      target = create(:issue, user: issue.user, project: issue.project)
      login_as(issue.user)

      patch(
        "/issues/#{issue.id}/position",
        params: {target_id: target.id, side: "after"}
      )

      expect(response).to have_http_status(:no_content)
      expect(issue.project.issues.order(:position).to_a)
        .to eq([target, issue])
    end

    it "runs a comment POST by database id" do
      issue = create(:issue, project_key: "INFRA")
      login_as(issue.user)

      post("/issues/#{issue.id}/comments", params: {comment: {body: "hi"}})

      expect(response.location).to end_with("/issues/INFRA-#{issue.number}")
      expect(issue.comments.pluck(:body)).to eq(["hi"])
    end

    it "runs a comment DELETE by database id" do
      issue = create(:issue, project_key: "INFRA")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      delete("/issues/#{issue.id}/comments/#{comment.id}")

      expect(response).to have_http_status(:see_other)
      expect(issue.comments.reload).to be_empty
    end
  end

  describe "a numeric Project path" do
    it "redirects a GET to the key path with a 302" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      get("/projects/#{project.id}")

      expect(response).to have_http_status(:found)
      expect(response.location).to end_with("/projects/HPRB")
    end

    it "keeps the rest of the path and the query string" do
      project = create(:issues_project, key: "INFRA")
      login_as(project.user)

      get("/projects/#{project.id}/issues/new?issue%5Btitle%5D=t")

      expect(response).to have_http_status(:found)
      expect(URI(response.location).request_uri)
        .to eq("/projects/INFRA/issues/new?issue%5Btitle%5D=t")
    end

    it "creates an Issue in the Project with a POST by database id" do
      project = create(:issues_project, key: "INFRA")
      login_as(project.user)

      post("/projects/#{project.id}/issues", params: {issue: {title: "T"}})

      created = project.issues.find_by!(title: "T")
      expect(response).to redirect_to("/issues/INFRA-#{created.number}")
    end
  end

  describe "a path in the wrong case" do
    it "redirects an Issue GET to the canonical case" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      get("/issues/hprb-#{issue.number}")

      expect(response).to have_http_status(:found)
      expect(response.location).to end_with("/issues/HPRB-#{issue.number}")
    end

    it "redirects a Project GET to the canonical case" do
      project = create(:issues_project, key: "HPRB")
      login_as(project.user)

      get("/projects/hprb")

      expect(response).to have_http_status(:found)
      expect(response.location).to end_with("/projects/HPRB")
    end

    it "keeps the rest of the path and the query string" do
      issue = create(:issue, project_key: "HPRB")
      comment = create(:issues_comment, issue:)
      login_as(issue.user)

      get("/issues/hprb-#{issue.number}/comments/#{comment.id}/edit?x=1")

      expect(URI(response.location).request_uri).to eq(
        "/issues/HPRB-#{issue.number}/comments/#{comment.id}/edit?x=1"
      )
    end

    it "runs a PATCH with no redirect" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      patch(
        "/issues/hprb-#{issue.number}/status", params: {status: "done"}
      )

      expect(response).not_to have_http_status(:found)
      expect(issue.reload.status).to eq("done")
    end
  end

  describe "a Project key with special characters" do
    ["In-fra x", "v1.5", "a/b", "42"].each do |key|
      it "opens the Project page of the key #{key.inspect}" do
        project = create(:issues_project, key:)
        login_as(project.user)

        get(project_path(project))

        expect(response).to have_http_status(:ok)
        expect(project_path(project))
          .to eq("/projects/#{ERB::Util.url_encode(key)}")
      end

      it "opens the Issue page of the key #{key.inspect}" do
        issue = create(:issue, project_key: key)
        login_as(issue.user)

        get(issue_path(issue))

        expect(response).to have_http_status(:ok)
        expect(issue_path(issue))
          .to eq("/issues/#{ERB::Util.url_encode("#{key}-#{issue.number}")}")
      end

      it "opens the comment edit page of the key #{key.inspect}" do
        issue = create(:issue, project_key: key)
        comment = create(:issues_comment, issue:)
        login_as(issue.user)

        get(edit_issue_comment_path(issue, comment))

        expect(response).to have_http_status(:ok)
      end

      it "opens the new-Issue form of the key #{key.inspect}" do
        project = create(:issues_project, key:)
        login_as(project.user)

        get(new_project_issue_path(project))

        expect(response).to have_http_status(:ok)
      end
    end

    it "opens an Issue when a slash in the key is not encoded" do
      issue = create(:issue, project_key: "a/b")
      login_as(issue.user)

      get("/issues/a/b-#{issue.number}")

      expect(response).to have_http_status(:ok)
      expect(page.find("h1").text.squish).to start_with("a/b-#{issue.number}")
    end
  end

  describe "an Issue or Project of another user" do
    it "returns not found for the identifier of an Issue" do
      mine = create(:issue, project_key: "INFRA")
      stranger = create(:issue)
      login_as(mine.user)

      get("/issues/#{stranger.identifier}")

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for the id of an Issue" do
      mine = create(:issue, project_key: "INFRA")
      stranger = create(:issue)
      login_as(mine.user)

      get("/issues/#{stranger.id}")

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for the key of a Project" do
      mine = create(:issue, project_key: "INFRA")
      stranger = create(:issue)
      login_as(mine.user)

      get("/projects/#{stranger.project.key}")

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for the id of a Project" do
      mine = create(:issue, project_key: "INFRA")
      stranger = create(:issue)
      login_as(mine.user)

      get("/projects/#{stranger.project.id}")

      expect(response).to have_http_status(:not_found)
    end

    it "refuses a nested action" do
      mine = create(:issue, project_key: "INFRA")
      stranger = create(:issue)
      login_as(mine.user)

      patch(
        "/issues/#{stranger.identifier}/status", params: {status: "done"}
      )

      expect(response).to have_http_status(:not_found)
      expect(stranger.reload.status).not_to eq("done")
    end
  end

  describe "an unknown Issue or Project" do
    [
      "/issues/HPRB-99999", "/issues/NOPE-1", "/issues/HPRB",
      "/projects/NOPE", "/issues/999999999", "/projects/999999999"
    ].each do |path|
      it "returns not found for #{path}" do
        issue = create(:issue, project_key: "HPRB")
        login_as(issue.user)

        get(path)

        expect(response).to have_http_status(:not_found)
      end
    end

    it "returns not found for extra text after an identifier" do
      issue = create(:issue, project_key: "HPRB")
      login_as(issue.user)

      get("/issues/HPRB-#{issue.number}/bogus")

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found for /issues/new" do
      login_as(create(:user))

      get("/issues/new")

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "a Project key change" do
    it "gives 404 for an Issue at the old key" do
      issue = create(:issue, project_key: "INFRA")
      issue.project.update!(key: "OPS")
      login_as(issue.user)

      get("/issues/INFRA-#{issue.number}")

      expect(response).to have_http_status(:not_found)
    end

    it "gives 404 for the Project at the old key" do
      project = create(:issues_project, key: "INFRA")
      project.update!(key: "OPS")
      login_as(project.user)

      get("/projects/INFRA")

      expect(response).to have_http_status(:not_found)
    end

    it "opens an Issue at the new key" do
      issue = create(:issue, project_key: "INFRA")
      issue.project.update!(key: "OPS")
      login_as(issue.user)

      get("/issues/OPS-#{issue.number}")

      expect(response).to have_http_status(:ok)
    end

    it "opens the Project at the new key" do
      project = create(:issues_project, key: "INFRA")
      project.update!(key: "OPS")
      login_as(project.user)

      get("/projects/OPS")

      expect(response).to have_http_status(:ok)
    end

    it "links an Activity entry to the other Issue by its id" do
      issue = create(:issue, project_key: "OLD")
      other = create(:issue, user: issue.user, project_key: "OTHER")
      Issues::ActivityRecorder.new.add_link(
        build(:issues_link, source_issue: issue, target_issue: other)
      )
      other.project.update!(key: "NEW2")
      login_as(issue.user)

      get("/issues/OLD-#{issue.number}")

      href = page.find("#issue_timeline a", text: /\w/)[:href]
      expect(href).to eq("/issues/#{other.id}")
    end

    it "redirects that Activity link to the new identifier" do
      issue = create(:issue, project_key: "OLD")
      other = create(:issue, user: issue.user, project_key: "OTHER")
      other.project.update!(key: "NEW2")
      login_as(issue.user)

      get("/issues/#{other.id}")

      expect(response).to have_http_status(:found)
      expect(response.location)
        .to end_with("/issues/NEW2-#{other.number}")
    end
  end

  describe "a deleted Issue" do
    it "returns not found at its identifier" do
      issue = create(:issue, project_key: "INFRA")
      identifier = issue.identifier
      issue.destroy!
      login_as(issue.user)

      get("/issues/#{identifier}")

      expect(response).to have_http_status(:not_found)
    end

    it "returns not found at its id" do
      issue = create(:issue, project_key: "INFRA")
      id = issue.id
      issue.destroy!
      login_as(issue.user)

      get("/issues/#{id}")

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "a failed Project rename" do
    it "keeps the stored key in the form action when the key is taken" do
      project = create(:issues_project, key: "MINE")
      create(:issues_project, user: project.user, key: "TAKEN")
      login_as(project.user)

      patch("/projects/MINE", params: {project: {key: "TAKEN"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css("form[action='/projects/MINE']")
    end

    it "keeps the stored key in the form action for the key new" do
      project = create(:issues_project, key: "MINE")
      login_as(project.user)

      patch("/projects/MINE", params: {project: {key: "new"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css("form[action='/projects/MINE']")
    end
  end
end
