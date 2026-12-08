require "rails_helper"

RSpec.describe Api::IssuesController do
  describe "show" do
    it "returns the issue in the shared JSON shape" do
      user = create(:user)
      issue = create(
        :issue, :with_pr_url, user:, project_key: "INFRA",
        status: :in_progress, title: "Fix it",
        description: "Hello **world**\r\n- one"
      )
      create(:issue, user:, project: issue.project, title: "Bystander")
      %w[zed Apple].each do |name|
        label = create(:issues_label, user:, name:)
        create(:issues_issue_label, issue:, label:)
      end
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"issue" => {
        "identifier" => "INFRA-1",
        "title" => "Fix it",
        "status" => "in_progress",
        "project_key" => "INFRA",
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "Hello **world**\n- one",
        "labels" => %w[Apple zed]
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key pr_url description labels
      ])
    end

    it "gives null and empty strings for a bare issue" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)

      expect(json_response["issue"].values_at(
        "pr_url", "description", "labels"
      )).to eql([nil, "", []])
      expect(json_response["issue"]).not_to have_key("description_text")
    end

    it "resolves the key in any letter case" do
      user = create(:user)
      create(:issue, user:, project_key: "InFra")
      headers = api_headers_for(user)

      bodies = %w[INFRA-1 infra-1 InFrA-1].map do |identifier|
        get("/api/issues/#{identifier}", headers:)
        [response.status, json_response["issue"].values_at(
          "identifier", "project_key"
        )]
      end

      expect(bodies).to eql([[200, %w[InFra-1 InFra]]] * 3)
    end

    it "resolves an encoded key with odd characters" do
      user = create(:user)
      keys = ["In-fra x", "v1.2", "a/b", "50%", "Ümlaut"]
      keys.each { create(:issue, user:, project_key: it) }
      headers = api_headers_for(user)
      paths = %w[
        In-fra%20x-1 v1.2-1 a%2Fb-1 50%25-1 %C3%9CMLAUT-1
      ]

      results = paths.map do |path|
        get("/api/issues/#{path}", headers:)
        [response.status, json_response.dig("issue", "project_key")]
      end

      expect(results).to eql(keys.map { [200, it] })
    end

    it "hides another user's issue, even for a same-key project" do
      user = create(:user)
      create(:issue, user:, project_key: "infra")
      create(:issue, project_key: "INFRA")
      create(:issue, project_key: "OTHER")
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)
      own = response.status
      get("/api/issues/OTHER-1", headers:)

      expect([own, response.status, json_response]).to eql(
        [200, 404, {"error" => "Issue not found"}]
      )
    end

    it "hides another user's issue behind a same-key project" do
      user = create(:user)
      create(:issue, user:, project_key: "infra")
      other = create(:issue, project_key: "INFRA")
      create(:issue, user: other.user, project: other.project)
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)
      own = json_response.dig("issue", "identifier")
      get("/api/issues/INFRA-2", headers:)

      expect([own, response.status, response.body]).to eql(
        ["infra-1", 404, "{\"error\":\"Issue not found\"}"]
      )
    end

    it "stops a stale identifier after a key rename" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")
      issue.project.update!(key: "PLAT")
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)
      old = [response.status, json_response]
      get("/api/issues/PLAT-1", headers:)

      expect([old, response.status]).to eql(
        [[404, {"error" => "Issue not found"}], 200]
      )
    end

    it "stops a stale identifier after a move" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")
      target = create(:issues_project, user:, key: "PLAT")
      issue.project = target
      issue.save_with_number
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)
      old = [response.status, json_response]
      get("/api/issues/PLAT-1", headers:)

      expect([old, response.status]).to eql(
        [[404, {"error" => "Issue not found"}], 200]
      )
    end

    it "gives one 404 for unknown and malformed identifiers" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      headers = api_headers_for(user)
      paths = %w[
        INFRA-2 NOPE-1 INFRA -1 INFRA- INFRA-1x INFRA-0 INFRA-01
        INFRA-1.json %20INFRA-1 INFRA-99999999999999
      ]

      get("/api/issues/INFRA-1", headers:)
      found = response.status
      results = paths.map do |path|
        get("/api/issues/#{path}", headers:)
        [response.status, json_response]
      end

      expect(found).to eql(200)
      expect(results).to eql(
        [[404, {"error" => "Issue not found"}]] * paths.size
      )
    end

    it "rejects a missing or unknown token" do
      create(:issue, project_key: "INFRA")

      get("/api/issues/INFRA-1")
      missing = [response.status, json_response]
      get("/api/issues/INFRA-1", headers: {"Authorization" => "Bearer no"})

      expect([missing, response.status, json_response]).to eql([
        [401, {"error" => "Token is missing or invalid"}],
        401, {"error" => "Token is missing or invalid"}
      ])
    end

    it "serves a browser session the same issue" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      login_as(user)

      get("/api/issues/INFRA-1")

      expect(json_response.dig("issue", "identifier")).to eql("INFRA-1")
    end

    it "sets no cookie and keeps an existing browser session" do
      browser_user = create(:user)
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      login_as(browser_user)
      get("/home")
      headers = api_headers_for(user)

      get("/api/issues/INFRA-1", headers:)

      expect(response).to have_http_status(:ok)
      expect(response.cookies).to be_empty
      expect(session["warden.user.user.key"]).to eql(browser_user.id)
    end
  end

  describe "create" do
    it "creates an issue in an owned project in the show shape" do
      user = create(:user)
      project = create(:issues_project, user:, key: "InFra")
      other = create(:issue, project_key: "SECRET")
      headers = api_headers_for(user)

      post(
        api_issues_path,
        params: {project: "infra", title: "Fix it"},
        headers:,
        as: :json
      )

      issue = Issue.find_by!(title: "Fix it")
      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"issue" => {
        "identifier" => "InFra-1",
        "title" => "Fix it",
        "status" => "backlog",
        "project_key" => "InFra",
        "pr_url" => nil,
        "description" => "",
        "labels" => []
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key pr_url description labels
      ])
      expect([issue.user, issue.project]).to eql([user, project])
      expect(Issue.pluck(:id)).to contain_exactly(issue.id, other.id)
    end

    it "attaches labels by name in name order and ignores case and space" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      create(:issue, user:, project:)
      bug = create(:issues_label, user:, name: "Bug")
      chore = create(:issues_label, user:, name: "Chore")
      theirs = create(:issues_label, name: "Bug")
      count = Issues::Label.count

      post(
        api_issues_path,
        params: {
          project: "INFRA", title: "L", labels: ["Chore", " BUG ", "bug"]
        },
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "labels")).to eql(%w[Bug Chore])
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key pr_url description labels
      ])
      expect(Issue.find_by!(title: "L").labels.to_a).to eql([bug, chore])
      expect(Issue.find_by!(title: "L").number).to eql(2)
      expect(theirs.reload.name).to eql("Bug")
      expect(Issues::IssueLabel.where(label: theirs)).to be_empty
      expect(Issues::Label.count).to eql(count)
    end

    it "refuses labels: nil with 422 and no issue" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      create(:issues_label, user:, name: "Bug")

      post(
        api_issues_path,
        params: {project: "INFRA", title: "N", labels: nil},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Labels must be an array of names"]}
      )
      expect(Issue.count).to eql(0)
    end

    it "creates with no labels when labels is omitted" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      create(:issues_label, user:, name: "Bug")

      post(
        api_issues_path,
        params: {project: "INFRA", title: "N"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "labels")).to eql([])
      expect(Issue.find_by!(title: "N").labels).to be_empty
    end

    {["Bug", nil] => ["Bug"], [nil] => []}.each do |sent, expected|
      it "drops a null inside labels #{sent.inspect} before resolving" do
        user = create(:user)
        create(:issues_project, :infra, user:)
        create(:issues_label, user:, name: "Bug")

        post(
          api_issues_path,
          params: {project: "INFRA", title: "A", labels: sent},
          headers: api_headers_for(user),
          as: :json
        )

        expect(response).to have_http_status(:created)
        expect(json_response.dig("issue", "labels")).to eql(expected)
      end
    end

    it "lists unknown labels once each and saves nothing" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      create(:issue, user:, project:)
      create(:issues_label, user:, name: "Bug")
      create(:issues_label, name: "Theirs")
      count = Issues::Label.count

      post(
        api_issues_path,
        params: {
          project: "INFRA", title: "U",
          labels: ["Bug", "  Bgu ", "BGU", "Theirs", "Zed"]
        },
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => [
        "Unknown Label: Bgu", "Unknown Label: Theirs", "Unknown Label: Zed"
      ]})
      expect(Issue.count).to eql(1)
      expect(Issues::IssueLabel.count).to eql(0)
      expect(Issues::Label.count).to eql(count)
      expect(project.reload.last_issue_number).to eql(1)
    end

    it "lists issue errors before label errors" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "", labels: ["Bgu"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => [
        "Title can't be blank", "Unknown Label: Bgu"
      ]})
      expect(Issue.count).to eql(0)
    end

    ["Bug", {"a" => "Bug"}, [{"a" => 1}], ["Bgu", 1]].each do |labels|
      it "refuses the malformed labels #{labels.inspect}" do
        user = create(:user)
        create(:issues_project, :infra, user:)
        create(:issues_label, user:, name: "Bug")

        post(
          api_issues_path,
          params: {project: "INFRA", title: "", labels:},
          headers: api_headers_for(user),
          as: :json
        )

        expect(response).to have_http_status(:unprocessable_content)
        expect(json_response).to eql({"errors" => [
          "Title can't be blank", "Labels must be an array of names"
        ]})
        expect(Issue.count).to eql(0)
        expect(Issues::Label.count).to eql(1)
      end
    end

    it "keeps the project 404 when labels are also unknown" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "NOPE", title: "T", labels: ["Bgu"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Project not found"})
      expect(Issue.count).to eql(0)
    end

    it "takes a status key" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "A", status: "in_progress"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(Issue.find_by!(title: "A").status).to eql("in_progress")
    end

    it "defaults a missing status to backlog" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "B"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(Issue.find_by!(title: "B").status).to eql("backlog")
    end

    it "refuses a status that is not a key and creates no issue" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "T", status: "In Progress"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Status is not included in the list"]}
      )
      expect(Issue.count).to eql(0)
    end

    it "refuses a blank title and creates no issue" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: ""},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Title can't be blank"]}
      )
      expect(Issue.count).to eql(0)
    end

    it "gives the same 404 for a project key that another user owns" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      secret = create(:issues_project, key: "SECRET")

      post(
        api_issues_path,
        params: {project: "SECRET", title: "T"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Project not found"})
      expect(secret.issues.count).to eql(0)
      expect(Issue.count).to eql(0)
    end

    it "refuses a missing project and creates no issue" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {title: "T"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => ["Project must exist"]})
      expect(Issue.count).to eql(0)
    end

    it "ignores pr_url, position and number" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      create(:issue, user:, project:, position: 0)
      headers = api_headers_for(user)

      post(
        api_issues_path,
        params: {
          project: "INFRA", title: "T", pr_url: "https://x.y/1",
          position: 99, number: 77, user_id: 0
        },
        headers:,
        as: :json
      )

      issue = Issue.find_by!(title: "T")
      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "pr_url")).to be_nil
      expect([issue.number, issue.position, issue.user]).to eql(
        [2, -1, user]
      )
    end

    it "returns every failure message in one list" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: ["x"], title: {a: 1}, status: ["a"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"]).to contain_exactly(
        "Project must exist", "Title can't be blank",
        "Status is not included in the list"
      )
      expect(Issue.count).to eql(0)
    end

    it "stores a description with Markdown and text unchanged" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      markdown = "# Head \"q\" \\ Äpfel ✓ **b**\n- x"

      post(
        api_issues_path,
        params: {project: "INFRA", title: "B", description: markdown},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "description")).to eql(markdown)
      expect(Issue.find_by!(title: "B").description).to eql(markdown)
    end

    it "rejects a missing token" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "T"},
        headers: {},
        as: :json
      )

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql(
        {"error" => "Token is missing or invalid"}
      )
      expect(Issue.count).to eql(0)
    end

    it "rejects an unknown token" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "T"},
        headers: {"Authorization" => "Bearer no"},
        as: :json
      )

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql(
        {"error" => "Token is missing or invalid"}
      )
      expect(Issue.count).to eql(0)
    end

    it "sets no cookie for a token" do
      user = create(:user)
      create(:issues_project, :infra, user:)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "Token"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(response.cookies).to be_empty
      expect(Issue.find_by!(title: "Token").user).to eql(user)
    end

    it "serves a browser session" do
      browser_user = create(:user)
      create(:issues_project, :web, user: browser_user)
      login_as(browser_user)

      post(
        api_issues_path,
        params: {project: "WEB", title: "Session"},
        headers: {},
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(Issue.find_by!(title: "Session").user).to eql(browser_user)
      expect(session["warden.user.user.key"]).to eql(browser_user.id)
    end
  end

  describe "index" do
    def identifiers
      json_response["issues"].map { it["identifier"] }
    end

    def query_count(headers)
      statements = []
      ignored = %w[SCHEMA TRANSACTION]
      counter = lambda do |_name, _start, _finish, _id, payload|
        statements << payload[:sql] unless ignored.include?(payload[:name])
      end
      ActiveSupport::Notifications.subscribed(
        counter, "sql.active_record"
      ) { get("/api/issues", headers:) }
      statements.size
    end

    it "lists issues newest first, newer id first on a tie" do
      user = create(:user)
      old = create(:issue, user:, project_key: "INFRA", created_at: 2.days.ago)
      time = 1.day.ago
      tied_a = create(:issue, user:, project: old.project, created_at: time)
      tied_b = create(:issue, user:, project: old.project, created_at: time)
      create(:issue, project_key: "INFRA", title: "Bystander")
      old.reposition(target: tied_b, side: "before")
      headers = api_headers_for(user)

      get("/api/issues", headers:)

      expect(response).to have_http_status(:ok)
      expect(identifiers).to eql(
        [tied_b.identifier, tied_a.identifier, old.identifier]
      )
    end

    it "lists each issue in the shape that show gives" do
      user = create(:user)
      issue = create(
        :issue, :with_pr_url, user:, project_key: "INFRA",
        status: :in_progress, title: "Fix it",
        description: "Hello **world**\r\n- one"
      )
      create(:issue, project_key: "INFRA", title: "Bystander")
      %w[zed Apple].each do |name|
        label = create(:issues_label, user:, name:)
        create(:issues_issue_label, issue:, label:)
      end
      headers = api_headers_for(user)

      get("/api/issues", headers:)

      expect(json_response).to eql({"issues" => [{
        "identifier" => "INFRA-1",
        "title" => "Fix it",
        "status" => "in_progress",
        "project_key" => "INFRA",
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "Hello **world**\n- one",
        "labels" => %w[Apple zed]
      }]})
      expect(json_response["issues"].first.keys).to eql(%w[
        identifier title status project_key pr_url description labels
      ])
    end

    it "hides closed issues by default and shows every open status" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      Issue.statuses.each_key do |status|
        create(:issue, user:, project:, status:)
      end
      create(:issue, status: :backlog)
      headers = api_headers_for(user)

      get("/api/issues", headers:)

      expect(identifiers).to match_array(
        %w[INFRA-1 INFRA-2 INFRA-3 INFRA-4]
      )
      expect(json_response["issues"].map { it["status"] }).to match_array(
        %w[backlog ready in_progress in_review]
      )
    end

    it "lists every status for all=true and only that exact value" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      Issue.statuses.each_key do |status|
        create(:issue, user:, project:, status:)
      end
      create(:issue, status: :done)
      headers = api_headers_for(user)

      results = %w[true TRUE 1 false].map do |value|
        get("/api/issues", params: {all: value}, headers:)
        identifiers.size
      end

      expect(results).to eql([6, 4, 4, 4])
    end

    it "limits the list to a project in any letter case" do
      user = create(:user)
      create(:issue, user:, project_key: "InFra")
      create(:issue, user:, project_key: "OTHER")
      create(:issue, project_key: "InFra")
      headers = api_headers_for(user)

      results = %w[InFra INFRA infra].map do |key|
        get("/api/issues", params: {project: key}, headers:)
        [response.status, identifiers]
      end

      expect(results).to eql([[200, %w[InFra-1]]] * 3)
    end

    it "limits the list to one or several statuses, closed included" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      statuses = %i[backlog ready in_review done cancelled]
      statuses.each { create(:issue, user:, project:, status: it) }
      create(:issue, status: :done)
      headers = api_headers_for(user)

      results = [
        "ready", "done", "cancelled", "ready,in_review",
        "done,cancelled", "ready,ready"
      ].map do |value|
        get("/api/issues", params: {status: value}, headers:)
        [response.status, identifiers.sort]
      end

      expect(results).to eql([
        [200, %w[INFRA-2]], [200, %w[INFRA-4]], [200, %w[INFRA-5]],
        [200, %w[INFRA-2 INFRA-3]], [200, %w[INFRA-4 INFRA-5]],
        [200, %w[INFRA-2]]
      ])
    end

    it "ignores all when a status is given" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project:, status: :ready)
      create(:issue, user:, project:, status: :done)
      headers = api_headers_for(user)

      get("/api/issues", params: {status: "ready", all: "true"}, headers:)

      expect(identifiers).to eql(%w[INFRA-1])
    end

    it "combines the project and status filters" do
      user = create(:user)
      infra = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project: infra, status: :ready)
      create(:issue, user:, project: infra, status: :backlog)
      create(:issue, user:, project_key: "OTHER", status: :ready)
      headers = api_headers_for(user)

      get(
        "/api/issues", params: {project: "infra", status: "ready"}, headers:
      )

      expect(identifiers).to eql(%w[INFRA-1])
    end

    it "gives 404 for a project that is unknown, foreign or empty" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      create(:issue, project_key: "SECRET")
      headers = api_headers_for(user)

      results = %w[NOPE SECRET secret].push("").map do |key|
        get("/api/issues", params: {project: key}, headers:)
        [response.status, json_response]
      end

      expect(results).to eql(
        [[404, {"error" => "Project not found"}]] * 4
      )
    end

    it "gives 422 for a status that is not an enum key" do
      user = create(:user)
      create(:issue, user:, status: :ready)
      headers = api_headers_for(user)
      list = "backlog, ready, in_progress, in_review, done, cancelled"

      results = ["In Progress", "Done", "nope", "ready,", "", "ready,Nope,x"]
        .map do |value|
        get("/api/issues", params: {status: value}, headers:)
        [response.status, json_response["error"]]
      end

      expect(results).to eql([
        "In Progress", "Done", "nope", "", "", "Nope"
      ].map { [422, "Unknown status \"#{it}\"; use one of #{list}"] })
    end

    it "gives the usual error for an array or hash parameter" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      headers = api_headers_for(user)
      list = "backlog, ready, in_progress, in_review, done, cancelled"
      status_error = [422, "Unknown status \"\"; use one of #{list}"]
      project_error = [404, "Project not found"]
      paths = {
        "/api/issues?status[]=ready" => status_error,
        "/api/issues?status[a]=ready" => status_error,
        "/api/issues?project[]=INFRA" => project_error,
        "/api/issues?project[a]=INFRA" => project_error
      }

      results = paths.keys.map do |path|
        get(path, headers:)
        [response.status, json_response["error"]]
      end

      expect(results).to eql(paths.values)
    end

    it "never lists another user's issues" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      create(:issue, project_key: "INFRA", status: :ready)
      headers = api_headers_for(user)

      get("/api/issues", params: {all: "true"}, headers:)
      all = identifiers
      get("/api/issues", params: {status: "ready"}, headers:)
      ready = json_response["issues"]
      get("/api/issues", params: {project: "INFRA"}, headers:)

      expect([all, ready, identifiers]).to eql(
        [%w[INFRA-1], [], %w[INFRA-1]]
      )
    end

    it "rejects a missing or unknown token" do
      create(:issue, project_key: "INFRA")

      get("/api/issues")
      missing = [response.status, json_response]
      get("/api/issues", headers: {"Authorization" => "Bearer no"})

      expect([missing, response.status, json_response]).to eql([
        [401, {"error" => "Token is missing or invalid"}],
        401, {"error" => "Token is missing or invalid"}
      ])
    end

    it "serves a browser session the same list" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")
      login_as(user)

      get("/api/issues")

      expect(identifiers).to eql(%w[INFRA-1])
    end

    it "runs a fixed number of queries however many issues there are" do
      user = create(:user)
      headers = api_headers_for(user)
      create(:issue, user:)
      label = create(:issues_label, user:)
      3.times do
        create(:issue, user:, project: create(:issues_project, user:))
        create(:issue, user:, description: "Two")
      end
      Issue.find_each do |issue|
        create(:issues_issue_label, issue:, label:)
      end

      count = query_count(headers)

      expect(json_response["issues"].size).to eql(7)
      expect(count).to eql(6)
    end
  end
end
