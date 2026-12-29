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
        "parent" => nil,
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "Hello **world**\n- one",
        "labels" => %w[Apple zed],
        "url" => "http://www.example.com/issues/#{issue.identifier}",
        "sub_issues" => [],
        "links" => []
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url sub_issues links
      ])
    end

    it "lists the direct sub-issues in number order" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      parent = create(:issue, user:, project:)
      open = create(
        :issue, user:, project:, parent:, title: "Open", status: :in_progress
      )
      done = create(
        :issue, user:, project:, parent:, title: "Done", status: :done
      )
      cancelled = create(
        :issue, user:, project:, parent:, title: "Gone", status: :cancelled
      )
      create(:issue, user:, project:, title: "Bystander")
      open.update_columns(number: 90)
      done.update_columns(number: 80)

      get("/api/issues/#{parent.identifier}", headers: api_headers_for(user))

      expect(json_response["issue"]["sub_issues"]).to eql([
        {"identifier" => cancelled.identifier, "title" => "Gone",
         "status" => "cancelled"},
        {"identifier" => "INFRA-80", "title" => "Done", "status" => "done"},
        {"identifier" => "INFRA-90", "title" => "Open",
         "status" => "in_progress"}
      ])
      expect(json_response["issue"].keys.last(2)).to eql(
        %w[sub_issues links]
      )
    end

    it "lists only direct sub-issues at each level of a family" do
      user = create(:user)
      project = create(:issues_project, user:)
      top = create(:issue, user:, project:)
      middle = create(:issue, user:, project:, parent: top)
      leaf = create(:issue, user:, project:, parent: middle)
      headers = api_headers_for(user)

      get("/api/issues/#{top.identifier}", headers:)
      from_top = json_response["issue"]
      get("/api/issues/#{middle.identifier}", headers:)
      from_middle = json_response["issue"]
      get("/api/issues/#{leaf.identifier}", headers:)
      from_leaf = json_response["issue"]

      expect(from_top["sub_issues"].map { it["identifier"] })
        .to eql([middle.identifier])
      expect(from_middle["parent"]).to eql(top.identifier)
      expect(from_middle["sub_issues"].map { it["identifier"] })
        .to eql([leaf.identifier])
      expect(from_leaf["parent"]).to eql(middle.identifier)
      expect(from_leaf["sub_issues"]).to eql([])
    end

    it "runs the same number of queries for one sub-issue or many" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      create(:issue, user:, project:, parent:)
      headers = api_headers_for(user)
      path = "/api/issues/#{parent.identifier}"
      get(path, headers:)
      few = sql_during { get(path, headers:) }.size
      3.times { create(:issue, user:, project:, parent:) }

      many = sql_during { get(path, headers:) }.size

      expect(json_response["issue"]["sub_issues"].size).to eql(4)
      expect(many).to eql(few)
    end

    it "puts an Issue first when a status-only update closes it" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      moving, top = create_list(:issue, 2, user:, project:)
      patch(
        "/api/issues/#{moving.identifier}",
        params: {status: "done"}, headers: api_headers_for(user), as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(project.issues.order(:position)).to eq([moving, top])
      expect(moving.reload.status).to eq("done")
    end

    it "puts an Issue first when an update closes it and sets Labels" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      create(:issues_label, user:, name: "Bug")
      moving, top = create_list(:issue, 2, user:, project:)
      patch(
        "/api/issues/#{moving.identifier}",
        params: {status: "cancelled", labels: ["Bug"]},
        headers: api_headers_for(user), as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(project.issues.order(:position)).to eq([moving, top])
      expect(moving.reload.labels.map(&:name)).to eq(["Bug"])
    end

    it "puts an Issue that goes from Done to Cancelled first" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      done = create(:issue, user:, project:, status: :done)
      top = create(:issue, user:, project:)

      patch(
        "/api/issues/#{done.identifier}",
        params: {status: "cancelled"}, headers: api_headers_for(user),
        as: :json
      )

      expect(project.issues.order(:position)).to eq([done, top])
    end

    it "keeps the place of an Issue that reopens from Cancelled to Ready" do
      user = create(:user)
      project = create(:issues_project, :infra, user:)
      cancelled = create(:issue, user:, project:, status: :cancelled)
      top = create(:issue, user:, project:)
      position = cancelled.position

      patch(
        "/api/issues/#{cancelled.identifier}",
        params: {status: "ready"}, headers: api_headers_for(user), as: :json
      )

      expect(cancelled.reload).to have_attributes(status: "ready", position:)
      expect(project.issues.order(:position)).to eq([top, cancelled])
    end

    it "leaves sub_issues out of the update response" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      create(:issue, user:, project:, parent:)
      headers = api_headers_for(user)
      patch(
        "/api/issues/#{parent.identifier}",
        params: {title: "Renamed"}, headers:, as: :json
      )

      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url
      ])
    end

    it "leaves sub_issues out of the index response" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      create(:issue, user:, project:, parent:)
      headers = api_headers_for(user)
      get("/api/issues", headers:)

      expect(json_response["issues"].map { it.key?("sub_issues") })
        .to eql([false, false])
    end

    it "lists the issue links in the order of the links endpoint" do
      user = create(:user)
      a, b, c, d, e = create_list(:issue, 5, user:, status: :in_progress)
      create(:issues_link, :related, source_issue: d, target_issue: a)
      create(:issues_link, source_issue: c, target_issue: a)
      create(:issues_link, source_issue: a, target_issue: b)
      create(:issues_link, source_issue: a, target_issue: e)
      create(:issues_link, source_issue: b, target_issue: c)
      headers = api_headers_for(user)

      get("/api/issues/#{a.identifier}", headers:)

      links = json_response["issue"]["links"]
      expect(links.map { it["type"] }).to eql(
        %w[blocks blocks blocked_by related]
      )
      expect(links.first).to eql({
        "type" => "blocks",
        "issue" => {
          "identifier" => b.identifier,
          "title" => b.title,
          "status" => "in_progress"
        }
      })
    end

    it "lists a Duplicate link as duplicate_of and duplicated_by" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, :duplicate, source_issue: a, target_issue: b)
      headers = api_headers_for(user)

      get("/api/issues/#{a.identifier}", headers:)
      from_duplicate = json_response["issue"]["links"].map { it["type"] }
      get("/api/issues/#{b.identifier}", headers:)
      from_original = json_response["issue"]["links"].map { it["type"] }

      expect(from_duplicate).to eql(["duplicate_of"])
      expect(from_original).to eql(["duplicated_by"])
    end

    it "lists the same links as the links endpoint" do
      user = create(:user)
      a, b, c = create_list(:issue, 3, user:)
      create(:issues_link, :related, source_issue: c, target_issue: a)
      create(:issues_link, source_issue: a, target_issue: b)
      headers = api_headers_for(user)

      get("/api/issues/#{a.identifier}/links", headers:)
      from_links = json_response["links"]
      get("/api/issues/#{a.identifier}", headers:)

      expect(from_links.size).to eql(2)
      expect(json_response["issue"]["links"]).to eql(from_links)
    end

    it "shows a blocks link on one side and blocked_by on the other" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, source_issue: a, target_issue: b)
      headers = api_headers_for(user)

      get("/api/issues/#{a.identifier}", headers:)
      from_a = json_response["issue"]["links"]
      get("/api/issues/#{b.identifier}", headers:)
      from_b = json_response["issue"]["links"]

      expect([from_a, from_b].map { |links| links.map { it["type"] } }).to(
        eql([%w[blocks], %w[blocked_by]])
      )
      expect([from_a, from_b].map { it.first["issue"]["identifier"] }).to(
        eql([b.identifier, a.identifier])
      )
    end

    it "shows a related link as related on both issues" do
      user = create(:user)
      a, b = create_pair(:issue, user:)
      create(:issues_link, :related, source_issue: a, target_issue: b)
      headers = api_headers_for(user)

      types = [a, b].map do |issue|
        get("/api/issues/#{issue.identifier}", headers:)
        json_response["issue"]["links"].map { it["type"] }
      end

      expect(types).to eql([%w[related], %w[related]])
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
    it "sends a Live update that places the new Card first" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:, key: "InFra")
      older = create(:issue, user:, project:, status: :ready)
      create(:issues_label, user:, name: "Bug")

      post(
        api_issues_path,
        params: {
          project: "infra", title: "<b>&", status: "ready", labels: ["Bug"]
        },
        headers: api_headers_for(user),
        as: :json
      )

      issue = Issue.find_by!(title: "<b>&")
      update = card_update(user)
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
      expect(response).to have_http_status(:created)
      expect(update["target"])
        .to eql(Issues::BoardComponent.column_id(project, "ready"))
      expect(update["previous-card"]).to be_nil
      expect(issue.position).to be < older.position
      expect(update.card).to have_text("Bug")
      expect(update.card).to have_no_css("[data-role=blocked-indicator]")
      expect(live_updates(other)).to be_empty
    end

    it "sends a Live update for an Issue created under a parent" do
      user = create(:user)
      parent = create(:issue, user:, project_key: "INFRA")

      post(
        api_issues_path,
        params: {project: "INFRA", title: "Sub", parent: parent.identifier},
        headers: api_headers_for(user),
        as: :json
      )

      update = card_update(user)
      expect(live_update_actions(user))
        .to eq(LiveUpdates::ALL_ACTIONS + %w[update_card update])
      expect(response).to have_http_status(:created)
      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("li", text: "Sub")
      expect(update.card).to have_text("Sub")
      expect(update.card).to have_no_css("[data-role=blocked-indicator]")
      parent_update = updated_card(user, parent)
      expect(parent_update.card).to have_css("[data-role=sub-issue-progress]")
      expect(parent_update.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(parent)}",
        text: "Sub", visible: :all
      )
    end

    it "sends no Live update for a refused Label, Parent or title" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      headers = api_headers_for(user)
      allow(Rails.logger).to receive(:warn)
      bodies = [
        {title: "A", labels: ["Nope"]},
        {title: "B", parent: "INFRA-99"},
        {title: ""}
      ]

      statuses = bodies.map do |body|
        post(
          api_issues_path,
          params: {project: "INFRA"}.merge(body),
          headers:,
          as: :json
        )
        response.status
      end

      expect(statuses).to eql([422, 422, 422])
      expect(Issue.count).to eql(0)
      expect(Issues::ActivityEntry.count).to eql(0)
      expect(live_updates(user)).to be_empty
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "creates the Issue and answers 201 when the broadcast raises" do
      user = create(:user)
      create(:issues_project, user:, key: "InFra")
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      post(
        api_issues_path,
        params: {project: "infra", title: "Fix it"},
        headers: api_headers_for(user),
        as: :json
      )

      issue = Issue.find_by!(title: "Fix it")
      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "identifier")).to eql("InFra-1")
      expect(json_response.dig("issue", "title")).to eql("Fix it")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "writes only a created entry for a starting status" do
      user = create(:user)
      create(:issues_project, user:, key: "InFra")

      post(
        api_issues_path,
        params: {project: "infra", title: "Fix it", status: "ready"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:created)
      issue = Issue.find_by!(title: "Fix it")
      expect(issue.status).to eq("ready")
      expect(issue.activity_entries.pluck(:kind)).to eq(["created"])
    end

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
        "parent" => nil,
        "pr_url" => nil,
        "description" => "",
        "labels" => [],
        "url" => "http://www.example.com/issues/#{issue.identifier}"
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url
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
        identifier title status project_key parent pr_url description labels
        url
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

  describe "update" do
    def snapshot(issue)
      issue.reload.attributes.except("updated_at")
    end

    def labelled_issue(user, labels_trait = :with_label, **attributes)
      create(
        :issue, :with_pr_url, labels_trait, user:, project_key: "INFRA",
        description: "Old", **attributes
      )
    end

    def infra_issue(user, **attributes)
      create(
        :issue, :with_pr_url, user:, project_key: "INFRA",
        description: "Old", **attributes
      )
    end

    def label_names(issue)
      issue.reload.labels.map(&:name)
    end

    it "changes only the title and returns the show shape" do
      user = create(:user)
      issue = labelled_issue(user, status: :in_progress)
      bystander = create(:issue, user:, project: issue.project)
      create(:issues_link, source_issue: issue, target_issue: bystander)
      before = snapshot(issue)
      bystander_before = snapshot(bystander)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"issue" => {
        "identifier" => "INFRA-1",
        "title" => "New",
        "status" => "in_progress",
        "project_key" => "INFRA",
        "parent" => nil,
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "Old",
        "labels" => %w[Bug],
        "url" => "http://www.example.com/issues/#{issue.identifier}"
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url
      ])
      expect(snapshot(issue)).to eql(before.merge("title" => "New"))
      expect(label_names(issue)).to eql(%w[Bug])
      expect(snapshot(bystander)).to eql(bystander_before)
      update = card_update(user)
      expect(update["target"])
        .to eql(Issues::BoardComponent.column_id(issue.project, "in_progress"))
      expect(update.card).to have_text("New")
      expect(live_update_actions(user))
        .to eql(LiveUpdates::ALL_ACTIONS + %w[update_card replace])
      expect(link_rows_updates(user, bystander).sole.card)
        .to have_css("li a", text: "New")
      expect(header_update(user, issue).card).to have_text("New")
      blocked = updated_card(user, bystander)
      expect(blocked["action"]).to eql("update_card")
      expect(blocked.card).to have_text("New")
    end

    it "sends the Issue page messages for every field" do
      user = create(:user)
      mom = create(:issue, user:, project_key: "INFRA", title: "Mom")
      issue = create(:issue, :sibling_of, sibling: mom, title: "Before")
      create(:issues_label, user:, name: "Bugz")

      patch(
        "/api/issues/#{issue.identifier}",
        params: {
          description: "**New** text", status: "done", parent: mom.identifier,
          labels: ["Bugz"], pr_url: "https://github.com/a/b/pull/77"
        },
        headers: api_headers_for(user),
        as: :json
      )

      panel = panel_update(user).card
      expect(response).to have_http_status(:ok)
      expect(description_update(user, issue).card)
        .to have_css("strong", text: "New")
      expect(panel).to have_panel_status("Done")
      expect(panel).to have_text("Mom")
      expect(panel).to have_css("#issue_labels li", text: "Bugz")
      expect(panel).to have_text("#77")
      expect(sub_issues_updates(user, mom).sole.card)
        .to have_css("li", text: issue.identifier)
    end

    it "sends a panel without the parent when the API clears it" do
      user = create(:user)
      mom = create(:issue, user:, project_key: "INFRA", title: "Mom")
      issue = create(:issue, :sibling_of, sibling: mom, parent: mom)

      patch(
        "/api/issues/#{issue.identifier}",
        params: {parent: ""},
        headers: api_headers_for(user),
        as: :json
      )

      expect(panel_update(user).card).to have_no_text("Mom")
      expect(panel_update(user).card).to have_button("Add parent")
      expect(sub_issues_updates(user, mom).sole.card).to have_no_css("li")
    end

    it "updates the Parent's Sub-issues when the API changes a Sub-issue" do
      user = create(:user)
      mom = create(:issue, user:, project_key: "INFRA")
      issue = create(:issue, :sibling_of, sibling: mom, parent: mom)

      patch(
        "/api/issues/#{issue.identifier}",
        params: {title: "Renamed", status: "done"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(sub_issues_updates(user, mom).sole.card)
        .to have_css("section li", text: "Renamed")
      expect(sub_issues_updates(user, mom).sole.card)
        .to have_css("section", text: "1 of 1 closed")
    end

    it "sends a Live update for a status change with a token" do
      user = create(:user)
      issue = infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {status: "done"},
        headers: api_headers_for(user),
        as: :json
      )

      update = card_update(user)
      expect(response).to have_http_status(:ok)
      expect(update["target"])
        .to eql(Issues::BoardComponent.column_id(issue.project, "done"))
    end

    it "updates the Parent's ring for a status change with a token" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, title: "Old")

      patch(
        "/api/issues/#{child.identifier}",
        params: {status: "done", title: "New"},
        headers: api_headers_for(user),
        as: :json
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

    it "unblocks the Cards that a status change to Done released" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      blocker = create(:issue, user:, project:, status: :ready)
      waits = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: waits)

      patch(
        "/api/issues/#{blocker.identifier}",
        params: {status: "done"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(updated_card(user, waits).card)
        .to have_css("##{Issues::IssueCardComponent.target_id(waits)}")
      expect(updated_card(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "keeps the change and answers 200 when the broadcast raises" do
      user = create(:user)
      issue = infra_issue(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["title"]).to eql("New")
      expect(issue.reload.title).to eql("New")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "changes status, pr_url and description together" do
      user = create(:user)
      issue = infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {
          status: "in_progress",
          pr_url: "http://example.com/pull/2",
          description: "a\r\nb\rc"
        },
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"].slice(
        "status", "pr_url", "description"
      )).to eql({
        "status" => "in_progress",
        "pr_url" => "http://example.com/pull/2",
        "description" => "a\nb\nc"
      })
      issue.reload
      expect(issue.status).to eql("in_progress")
      expect(issue.pr_url).to eql("http://example.com/pull/2")
      expect(issue.description).to eql("a\nb\nc")
      expect(issue.activity_entries.map(&:kind))
        .to eq(%w[status_changed pr_url_changed])
      expect(timeline_appends(user).map { it.card.find("li")[:id] }).to eq(
        issue.activity_entries.order(:id).map { "activity_entry_#{it.id}" }
      )
    end

    it "treats PUT like PATCH" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")

      put(
        "/api/issues/INFRA-1",
        params: {title: "Put"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.title).to eql("Put")
    end

    it "refuses a status that is a display name and changes nothing" do
      user = create(:user)
      issue = infra_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {status: "In Progress"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Status is not included in the list"]}
      )
      expect(snapshot(issue)).to eql(before)
    end

    it "refuses a status that is not a string and changes nothing" do
      user = create(:user)
      issue = infra_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {status: 3},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Status is not included in the list"]}
      )
      expect(snapshot(issue)).to eql(before)
    end

    it "refuses a pr_url that is not an HTTP URL" do
      user = create(:user)
      issue = infra_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {pr_url: "ftp://x"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"].size).to eql(1)
      expect(snapshot(issue)).to eql(before)
    end

    it "clears the pr_url and the description with empty strings" do
      user = create(:user)
      issue = infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {pr_url: "", description: ""},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"].values_at("pr_url", "description"))
        .to eql([nil, ""])
      issue.reload
      expect([issue.pr_url, issue.description]).to eql([nil, ""])
      expect(entries(issue).map(&:first)).to eq(%w[pr_url_changed])
      append = timeline_appends(user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(issue))
      expect(append.card)
        .to have_css("li#activity_entry_#{issue.activity_entries.sole.id}")
    end

    it "keeps every field that is null, and labels null" do
      user = create(:user)
      issue = labelled_issue(user, status: :in_progress)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {
          title: nil, status: nil, description: nil, pr_url: nil,
          labels: nil
        },
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "changes the title and keeps the labels when labels is null" do
      user = create(:user)
      issue = labelled_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "Next", labels: nil},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.title).to eql("Next")
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "clears a description and a pr_url that are not strings" do
      user = create(:user)
      issue = infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {description: 5, pr_url: 5},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      issue.reload
      expect([issue.description, issue.pr_url]).to eql(["", nil])
    end

    it "keeps the issue for an empty object" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["identifier"]).to eql("INFRA-1")
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "keeps the issue for no body" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch("/api/issues/INFRA-1", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["identifier"]).to eql("INFRA-1")
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "refuses a title that is not a string and changes nothing" do
      user = create(:user)
      issue = infra_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: 5},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"].size).to eql(1)
      expect(snapshot(issue)).to eql(before)
    end

    it "refuses a title of 256 characters and changes nothing" do
      user = create(:user)
      issue = infra_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "a" * 256},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"].size).to eql(1)
      expect(snapshot(issue)).to eql(before)
      expect(live_updates(user)).to be_empty
    end

    it "accepts a title of 255 characters" do
      user = create(:user)
      issue = infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "a" * 255},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.title).to eql("a" * 255)
    end

    it "lists every validation error in one reply" do
      user = create(:user)
      infra_issue(user)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "", status: "x"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(json_response["errors"]).to contain_exactly(
        "Title can't be blank", "Status is not included in the list"
      )
    end

    it "hides another user's issue" do
      user = create(:user)
      mine = create(:issue, user:, project_key: "INFRA")
      theirs = create(:issue, project_key: "SECRET")
      before = snapshot(theirs)
      mine_before = snapshot(mine)

      patch(
        "/api/issues/SECRET-1",
        params: {title: "X"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(snapshot(theirs)).to eql(before)
      expect(snapshot(mine)).to eql(mine_before)
    end

    it "hides a malformed identifier" do
      user = create(:user)
      mine = create(:issue, user:, project_key: "INFRA")
      before = snapshot(mine)

      patch(
        "/api/issues/nonsense",
        params: {title: "X"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(snapshot(mine)).to eql(before)
    end

    it "hides an identifier with number zero" do
      user = create(:user)
      mine = create(:issue, user:, project_key: "INFRA")
      before = snapshot(mine)

      patch(
        "/api/issues/INFRA-0",
        params: {title: "X"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(snapshot(mine)).to eql(before)
    end

    it "rejects a missing token" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA", title: "Keep")

      patch(
        "/api/issues/INFRA-1",
        params: {title: "X"},
        headers: {},
        as: :json
      )

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql(
        {"error" => "Token is missing or invalid"}
      )
      expect(issue.reload.title).to eql("Keep")
    end

    it "rejects an unknown token" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA", title: "Keep")

      patch(
        "/api/issues/INFRA-1",
        params: {title: "X"},
        headers: {"Authorization" => "Bearer no"},
        as: :json
      )

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql(
        {"error" => "Token is missing or invalid"}
      )
      expect(issue.reload.title).to eql("Keep")
    end

    it "ignores a project, a project_key and a project_id" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")
      other = create(:issues_project, user:, key: "WEB")
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {
          title: "Stay", project: "WEB", project_key: "WEB",
          project_id: other.id
        },
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"].values_at("identifier", "project_key"))
        .to eql(%w[INFRA-1 INFRA])
      expect(snapshot(issue)).to eql(before.merge("title" => "Stay"))
    end

    it "replaces the label set by name, ignoring case and space" do
      user = create(:user)
      issue = labelled_issue(user, :with_labels)
      zed = create(:issues_label, user:, name: "Zed")
      theirs = create(:issues_label, name: "Zed")
      count = Issues::Label.count

      patch(
        "/api/issues/INFRA-1",
        params: {labels: ["zed", " ZED ", " chore"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response.dig("issue", "labels")).to eql(%w[Chore Zed])
      expect(json_response.dig("issue", "url"))
        .to eql("http://www.example.com/issues/#{issue.identifier}")
      expect(issue.reload.labels.to_a.map(&:id)).to contain_exactly(
        zed.id, Issues::Label.find_by!(user:, name: "Chore").id
      )
      expect(Issues::IssueLabel.where(label: theirs)).to be_empty
      expect(Issues::Label.count).to eql(count)
    end

    it "clears the label set with an empty array" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {labels: []},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response.dig("issue", "labels")).to eql([])
      expect(label_names(issue)).to eql([])
      expect(snapshot(issue)).to eql(before)
    end

    it "lists each unknown or foreign label once and saves nothing" do
      user = create(:user)
      issue = labelled_issue(user)
      create(:issues_label, name: "Theirs")
      before = snapshot(issue)
      count = Issues::Label.count

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New", labels: ["Zed", "Theirs", "Bug"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => [
        "Unknown Label: Zed", "Unknown Label: Theirs"
      ]})
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
      expect(Issues::Label.count).to eql(count)
      expect(live_updates(user)).to be_empty
    end

    it "keeps the label set when a field fails" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "", labels: []},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql({"errors" => ["Title can't be blank"]})
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "lists field errors before label errors" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "", labels: ["Zed"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(json_response).to eql({"errors" => [
        "Title can't be blank", "Unknown Label: Zed"
      ]})
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "refuses labels that are a string" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New", labels: "bug"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Labels must be an array of names"]}
      )
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "refuses labels that are a hash" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New", labels: {"a" => "Bug"}},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Labels must be an array of names"]}
      )
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "refuses labels that are an array of numbers" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New", labels: [1]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Labels must be an array of names"]}
      )
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end

    it "refuses labels that are an array of an empty name" do
      user = create(:user)
      issue = labelled_issue(user)
      before = snapshot(issue)

      patch(
        "/api/issues/INFRA-1",
        params: {title: "New", labels: [""]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response).to eql(
        {"errors" => ["Labels must be an array of names"]}
      )
      expect(snapshot(issue)).to eql(before)
      expect(label_names(issue)).to eql(%w[Bug])
    end
  end

  describe "destroy" do
    it "deletes the Issue and answers its entry with Parent and labels" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      parent = create(:issue, user:, project:)
      issue = create(
        :issue, user:, project:, parent:, title: "Äpfel ✓",
        description: "Body"
      )
      bystander = create(:issue, user:, project:)
      %w[zed Apple].each do |name|
        label = create(:issues_label, user:, name:)
        create(:issues_issue_label, issue:, label:)
      end

      delete("/api/issues/INFRA-2", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"issue" => {
        "identifier" => "INFRA-2",
        "title" => "Äpfel ✓",
        "status" => "backlog",
        "project_key" => "INFRA",
        "parent" => "INFRA-1",
        "pr_url" => nil,
        "description" => "Body",
        "labels" => %w[Apple zed],
        "url" => "http://www.example.com/issues/#{issue.identifier}"
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url
      ])
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issue.exists?(parent.id)).to be(true)
      expect(Issue.exists?(bystander.id)).to be(true)
    end

    it "answers an empty label list for an Issue with no labels" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")

      delete("/api/issues/INFRA-1", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["labels"]).to eql([])
      expect(json_response["issue"]["parent"]).to be_nil
    end

    it "matches the identifier without regard to case" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")

      delete("/api/issues/infra-1", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["identifier"]).to eql("INFRA-1")
      expect(Issue.exists?(issue.id)).to be(false)
    end

    it "answers 404 and keeps another user's Issue" do
      user = create(:user)
      mine = create(:issue, user:)
      theirs = create(:issue)

      delete("/api/issues/#{theirs.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issue.exists?(theirs.id)).to be(true)
      expect(Issue.exists?(mine.id)).to be(true)
      expect(live_updates(theirs.user)).to be_empty
    end

    it "answers 404 for an unknown project key" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")

      delete("/api/issues/NOPE-1", headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "answers 404 for a number with no Issue" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")

      delete("/api/issues/INFRA-9", headers: api_headers_for(user))

      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "answers 404 for a second delete of the same Issue" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")
      headers = api_headers_for(user)
      delete("/api/issues/INFRA-1", headers:)
      first = response.status

      delete("/api/issues/INFRA-1", headers:)

      expect(first).to eql(200)
      expect(response).to have_http_status(:not_found)
      expect(json_response).to eql({"error" => "Issue not found"})
      expect(Issue.exists?(issue.id)).to be(false)
    end

    it "answers 404 for a malformed identifier and keeps the Issue" do
      user = create(:user)
      issue = create(:issue, user:, project_key: "INFRA")
      headers = api_headers_for(user)

      statuses = %w[garbage INFRA-1.5 INFRA-0 INFRA-01].map do |identifier|
        delete("/api/issues/#{identifier}", headers:)
        [response.status, json_response]
      end

      expect(statuses).to eql(
        [[404, {"error" => "Issue not found"}]] * 4
      )
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "answers 401 without a token and deletes nothing" do
      issue = create(:issue, project_key: "INFRA")

      delete("/api/issues/INFRA-1")

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql({"error" => "Token is missing or invalid"})
      expect(Issue.exists?(issue.id)).to be(true)
      expect(live_updates(issue.user)).to be_empty
    end

    it "answers 401 for an unknown token and deletes nothing" do
      issue = create(:issue, project_key: "INFRA")
      api_headers_for(issue.user)

      delete(
        "/api/issues/INFRA-1",
        headers: {"Authorization" => "Bearer nope"}
      )

      expect(response).to have_http_status(:unauthorized)
      expect(json_response).to eql({"error" => "Token is missing or invalid"})
      expect(Issue.exists?(issue.id)).to be(true)
    end

    it "sends a Live update that removes the Card to the owner only" do
      user = create(:user)
      other = create(:user)
      issue = create(:issue, user:)

      delete("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      update = live_updates(user).sole
      expect(update["action"]).to eq("remove")
      expect(update["targets"]).to eq(
        "##{Issues::IssueCardComponent.target_id(issue)}, " \
          "##{Issues::BlockersPanelComponent.panel_id(issue)}, " \
          "##{Issues::SubIssuesPanelComponent.panel_id(issue)}"
      )
      expect(live_updates(other)).to be_empty
    end

    it "re-renders the Issue it blocked and the Issue that blocked it" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      blocked = create(:issue, user:, project:)
      blocker = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)
      create(:issues_link, source_issue: blocker, target_issue: issue)

      delete("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(live_update_actions(user)).to include("remove", "place_card")
      expect(card_update(user).card)
        .to have_css("##{Issues::IssueCardComponent.target_id(blocked)}")
      expect(link_rows_updates(user, blocked).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, blocker).sole.card).to have_no_css("li")
    end

    it "re-renders the Parent's Sub-issues and a linked Issue's rows" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child, target_issue: linked)

      delete("/api/issues/#{child.identifier}", headers: api_headers_for(user))

      expect(sub_issues_updates(user, parent).sole.card).to have_no_css("li")
      expect(link_rows_updates(user, linked).sole.card).to have_no_css("li")
    end

    it "deletes the Issue and answers 200 when the broadcast raises" do
      user = create(:user)
      issue = create(:issue, user:)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      delete("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["identifier"]).to eql(issue.identifier)
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "deletes its Comments, Labels, Links and Activity entries" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue, other, bystander = create_list(:issue, 3, user:, project:)
      label = create(:issues_label, user:)
      create(:issues_issue_label, issue:, label:)
      create(:issues_link, source_issue: issue, target_issue: other)
      create(:issues_link, source_issue: bystander, target_issue: issue)
      create(:issues_comment, issue:)
      create(:issues_comment, issue:, api_token_name: "agent")
      create(:issues_activity_entry, issue:)
      kept_comment = create(:issues_comment, issue: bystander)

      delete("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(Issues::Comment.all).to eq([kept_comment])
      expect(Issues::IssueLabel.where(issue_id: issue.id)).to be_empty
      expect(Issues::Label.exists?(label.id)).to be(true)
      expect(Issues::Link.where(source_issue_id: issue.id)).to be_empty
      expect(Issues::Link.where(target_issue_id: issue.id)).to be_empty
      expect(Issues::ActivityEntry.where(issue_id: issue.id)).to be_empty
    end

    it "leaves each Sub-issue in place with no Parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      first = create(:issue, user:, project:, parent:)
      second = create(:issue, user:, project:, parent:)

      delete("/api/issues/#{parent.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(Issue.exists?(parent.id)).to be(false)
      expect([first.reload.parent_id, second.reload.parent_id])
        .to eql([nil, nil])
    end

    it "keeps another Issue's Timeline entry about the deleted Link" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue, other = create_list(:issue, 2, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: other)
      kept = create(
        :issues_activity_entry, :link_added, issue: other,
        other_issue: issue, other_issue_identifier: issue.identifier
      )
      reading = kept.link_reading

      delete("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      kept.reload
      expect(kept.other_issue_id).to be_nil
      expect(kept.other_issue_identifier).to eql(issue.identifier)
      expect(kept.link_reading).to eql(reading)
      expect(Issues::ActivityEntry.all).to eq([kept])
    end
  end

  describe "index" do
    def identifiers
      json_response["issues"].map { it["identifier"] }
    end

    def query_count(headers, params: {}, matching: nil)
      statements = []
      ignored = %w[SCHEMA TRANSACTION]
      counter = lambda do |_name, _start, _finish, _id, payload|
        statements << payload[:sql] unless ignored.include?(payload[:name])
      end
      ActiveSupport::Notifications.subscribed(
        counter, "sql.active_record"
      ) { get("/api/issues", params:, headers:) }
      statements.count { matching.nil? || it.include?(matching) }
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
      closed = create(:issue, user:, project: issue.project, status: :done)
      create(:issues_link, source_issue: issue, target_issue: closed)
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
        "parent" => nil,
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "Hello **world**\n- one",
        "labels" => %w[Apple zed],
        "url" => "http://www.example.com/issues/#{issue.identifier}"
      }]})
      expect(json_response["issues"].first.keys).to eql(%w[
        identifier title status project_key parent pr_url description labels
        url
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

    it "searches the user's issues in any letter case" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project:, title: "Fix Café")
      create(:issue, user:, project:, title: "Other")
      create(:issue, project_key: "INFRA", title: "Fix Café")
      headers = api_headers_for(user)

      get("/api/issues", params: {search: "CAFÉ"}, headers:)

      expect([response.status, identifiers]).to eql([200, %w[INFRA-1]])
    end

    it "answers an empty list when a search matches nothing" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA", title: "Present")
      headers = api_headers_for(user)

      get("/api/issues", params: {search: "absent"}, headers:)

      expect([response.status, json_response]).to eql(
        [200, {"issues" => []}]
      )
    end

    describe "search with other filters" do
      def seed_zed_issues(user)
        infra = create(:issues_project, user:, key: "INFRA")
        create(:issue, user:, project: infra, title: "Zed", status: :ready)
        create(:issue, user:, project: infra, title: "Zed", status: :done)
        create(:issue, user:, project_key: "OTHER", title: "Zed")
        create(:issue, user:, project: infra, title: "Nope", status: :ready)
        create(:issue, user:, project: infra, title: "Nope", status: :done)
      end

      it "hides a closed issue by default" do
        user = create(:user)
        seed_zed_issues(user)

        get(
          "/api/issues",
          params: {search: "zed"},
          headers: api_headers_for(user)
        )

        expect(identifiers).to eql(%w[OTHER-1 INFRA-1])
      end

      it "shows a closed issue with all" do
        user = create(:user)
        seed_zed_issues(user)

        get(
          "/api/issues",
          params: {search: "zed", all: "true"},
          headers: api_headers_for(user)
        )

        expect(identifiers).to eql(%w[OTHER-1 INFRA-2 INFRA-1])
      end

      it "narrows by project and status" do
        user = create(:user)
        seed_zed_issues(user)

        get(
          "/api/issues",
          params: {search: "zed", project: "infra", status: "done"},
          headers: api_headers_for(user)
        )

        expect(identifiers).to eql(%w[INFRA-2])
      end

      it "answers 404 for an unknown project" do
        user = create(:user)
        seed_zed_issues(user)

        get(
          "/api/issues",
          params: {search: "zed", project: "NOPE"},
          headers: api_headers_for(user)
        )

        expect(response).to have_http_status(:not_found)
      end

      it "answers 422 for an unknown status" do
        user = create(:user)
        seed_zed_issues(user)

        get(
          "/api/issues",
          params: {search: "zed", status: "nope"},
          headers: api_headers_for(user)
        )

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "ignores a blank or non-String search" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      create(:issue, user:, project:, title: "One")
      create(:issue, user:, project:, title: "Two")
      headers = api_headers_for(user)
      paths = ["/api/issues?search=", "/api/issues?search=%20%20",
        "/api/issues?search[]=x", "/api/issues?search[a]=x"]

      results = paths.map do |path|
        get(path, headers:)
        identifiers
      end

      expect(results).to eql([%w[INFRA-2 INFRA-1]] * 4)
    end

    it "keeps label order under a search" do
      user = create(:user)
      headers = api_headers_for(user)
      issue = create(:issue, user:, title: "Hit")
      create(:issue, user:, title: "Hit")
      create(:issue, user:, title: "Miss")
      %w[c A b].each do |name|
        label = create(:issues_label, user:, name:)
        create(:issues_issue_label, issue:, label:)
      end

      get("/api/issues", params: {search: "hit"}, headers:)

      expect(json_response["issues"].map { it["labels"] }).to eql(
        [[], %w[A b c]]
      )
    end

    it "runs as many queries under a search as without one" do
      user = create(:user)
      headers = api_headers_for(user)
      issue = create(:issue, user:, title: "Hit")
      create(:issue, user:, title: "Hit")
      create(:issue, user:, title: "Miss")
      label = create(:issues_label, user:, name: "A")
      create(:issues_issue_label, issue:, label:)

      plain = query_count(headers)
      searched = query_count(headers, params: {search: "hit"})

      expect(searched).to eql(plain)
    end

    it "lists issues that carry every label in labels[], in the usual shape" do
      user = create(:user)
      headers = api_headers_for(user)
      x, y, z = %w[X Y Z].map { create(:issues_label, user:, name: it) }
      create(:issue, user:, attached_labels: [x])
      both = create(:issue, user:, attached_labels: [x, y, z])
      create(:issue, user:)

      plain, filtered = ["", "?labels[]=x&labels[]=Y"].map do |query|
        get("/api/issues#{query}", headers:)
        json_response
      end

      entry = filtered["issues"].first
      expect(filtered["issues"].map { it["identifier"] }).to eql(
        [both.identifier]
      )
      expect(entry["labels"]).to eql(%w[X Y Z])
      expect(entry.keys).to eql(plain["issues"].first.keys)
      expect(filtered.keys).to eql(["issues"])
    end

    it "treats an empty labels[] array as no label filter" do
      user = create(:user)
      headers = api_headers_for(user)
      label = create(:issues_label, user:, name: "X")
      with = create(:issue, user:, attached_labels: [label])
      without = create(:issue, user:)
      done = create(:issue, user:, status: :done)

      listed, everything = ["?labels[]", "?labels[]&all=true"].map do |query|
        get("/api/issues#{query}", headers:)
        identifiers
      end

      expect(listed).to eql([without, with].map(&:identifier))
      expect(everything).to eql([done, without, with].map(&:identifier))
    end

    it "answers 422 for an unknown, blank or malformed labels parameter" do
      user = create(:user)
      headers = api_headers_for(user)
      create(:issues_label, user:, name: "bug")
      create(:issues_label, name: "theirs")
      create(:issue, user:)
      malformed = "Labels must be an array of names"
      paths = {
        "labels[]=nope" => "Unknown Label: nope",
        "labels[]=bug&labels[]=nope" => "Unknown Label: nope",
        "labels[]=nope&labels[]=nah" =>
          "Unknown Label: nope; Unknown Label: nah",
        "labels[]=nope&labels[]=bug&labels[]=nah" =>
          "Unknown Label: nope; Unknown Label: nah",
        "labels[]=nope&labels[]=nope" => "Unknown Label: nope",
        "labels[]=nope&labels[]=NOPE" => "Unknown Label: nope",
        "labels[]=theirs" => "Unknown Label: theirs",
        "labels[]=" => malformed,
        "labels[]=%20%20" => malformed,
        "labels[]=bug&labels[]=" => malformed,
        "labels[]=nope&labels[]=" => malformed,
        "labels=bug" => malformed,
        "labels=a&labels=b" => malformed,
        "labels=" => malformed,
        "labels[x]=a" => malformed,
        "labels[][a]=b" => malformed
      }

      results = paths.keys.map do |query|
        get("/api/issues?#{query}", headers:)
        [response.status, json_response]
      end

      expect(results).to eql(
        paths.values.map { [422, {"error" => it}] }
      )
    end

    it "reports an unknown project or status before a bad label" do
      user = create(:user)
      headers = api_headers_for(user)
      create(:issue, user:, project_key: "INFRA")

      project, status = %w[project=NOPE status=bogus].map do |filter|
        get("/api/issues?#{filter}&labels[]=nope", headers:)
        [response.status, json_response["error"]]
      end

      expect(project).to eql([404, "Project not found"])
      expect(status.first).to eql(422)
      expect(status.last).to start_with("Unknown status \"bogus\"")
    end

    it "looks up label names only when labels is given" do
      user = create(:user)
      headers = api_headers_for(user)
      label = create(:issues_label, user:, name: "X")
      create(:issue, user:, attached_labels: [label])

      without = query_count(headers, matching: "lower(name)")
      with = query_count(
        headers, params: {labels: %w[X]}, matching: "lower(name)"
      )

      expect([without, with]).to eql([0, 1])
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

    it "runs the same number of queries however many issues have parents" do
      user = create(:user)
      headers = api_headers_for(user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      create(:issue, user:, project:, parent:)
      few = query_count(headers)
      3.times do
        other_parent = create(:issue, user:, project:)
        create(:issue, user:, project:, parent: other_parent)
      end

      many = query_count(headers)

      expect(json_response["issues"].size).to eql(8)
      expect(many).to eql(few)
    end
  end

  describe "parent" do
    def patch_parent(identifier, parent, user:)
      patch(
        "/api/issues/#{identifier}",
        params: {parent:},
        headers: api_headers_for(user),
        as: :json
      )
    end

    def family(user)
      parent = create(:issue, user:, project_key: "INFRA")
      [parent, create(:issue, :sibling_of, sibling: parent)]
    end

    it "shows the parent identifier in show and the sub-issue's key" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)

      get("/api/issues/#{child.identifier}", headers: api_headers_for(user))

      expect(json_response["issue"]["parent"]).to eql("INFRA-1")
      expect(json_response["issue"].keys.last).to eql("links")
    end

    it "sets the parent on update, matching the key's case" do
      user = create(:user)
      parent, child = family(user)
      bystander = create(:issue, user:, project: parent.project)

      patch_parent("infra-2", "infra-1", user:)

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["parent"]).to eql("INFRA-1")
      expect(child.reload.parent).to eq(parent)
      expect(bystander.reload.parent_id).to be_nil
      expect(parent.reload.parent_id).to be_nil
    end

    it "writes a parent entry marked with the token name" do
      user = create(:user)
      parent, child = family(user)

      patch(
        "/api/issues/#{child.identifier}",
        params: {parent: parent.identifier},
        headers: api_headers_for(user, name: "CLI"),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(child.activity_entries.sole).to have_attributes(
        kind: "parent_changed",
        from_value: nil,
        to_value: parent.identifier,
        api_token_name: "CLI"
      )
      expect(parent.activity_entries).to be_empty
      append = timeline_appends(user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(child))
      expect(append.card).to have_css(
        "li#activity_entry_#{child.activity_entries.sole.id}",
        text: "via CLI"
      )
    end

    it "writes entries for status and PR URL changes with the token name" do
      user = create(:user)
      issue = create(:issue, user:)

      patch(
        "/api/issues/#{issue.identifier}",
        params: {status: "done", pr_url: "https://x.test/1"},
        headers: api_headers_for(user, name: "CLI"),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(issue.activity_entries.map { [it.kind, it.api_token_name] })
        .to eq([["status_changed", "CLI"], ["pr_url_changed", "CLI"]])
      appends = timeline_appends(user)
      expect(appends.map { it.card.find("li")[:id] }).to eq(
        issue.activity_entries.order(:id).map { "activity_entry_#{it.id}" }
      )
      expect(appends.map { it.card.find("li").text }).to all(include("via CLI"))
    end

    it "writes no entry when nothing tracked changes" do
      user = create(:user)
      issue = create(:issue, user:)

      patch(
        "/api/issues/#{issue.identifier}",
        params: {title: "Renamed"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.title).to eql("Renamed")
      expect(Issues::ActivityEntry.count).to eql(0)
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end

    it "clears the parent with an empty string" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)

      patch_parent(child.identifier, "", user:)

      expect(response).to have_http_status(:ok)
      expect(json_response["issue"]["parent"]).to be_nil
      expect(child.reload.parent_id).to be_nil
      expect(entries(child)).to eql([["parent_changed", "INFRA-1", nil]])
      expect(timeline_appends(user).map { it.card.find("li")[:id] })
        .to eq(["activity_entry_#{child.activity_entries.sole.id}"])
    end

    it "appends an entry when the API changes the parent" do
      user = create(:user)
      parent, child = family(user)
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch_parent(child.identifier, fresh.identifier, user:)

      expect(response).to have_http_status(:ok)
      expect(child.reload.parent).to eq(fresh)
      expect(entries(child)).to eql(
        [["parent_changed", parent.identifier, fresh.identifier]]
      )
      append = timeline_appends(user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(child))
      expect(append.card).to have_css(
        "li#activity_entry_#{child.activity_entries.sole.id}",
        text: fresh.identifier
      )
    end

    it "updates both Parents when the API moves a Sub-issue" do
      user = create(:user)
      parent, child = family(user)
      fresh = create(:issue, :sibling_of, sibling: parent)
      child.update!(parent:)

      patch_parent(child.identifier, fresh.identifier, user:)

      expect(updated_card(user, parent).card).to have_no_css(
        "[data-role=sub-issue-progress]", visible: :all
      )
      expect(updated_card(user, fresh).card).to have_css(
        "[data-role=sub-issue-progress]"
      )
    end

    it "updates the old Parent when the API clears the parent" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)

      patch_parent(child.identifier, "", user:)

      expect(updated_card(user, parent).card).to have_no_css(
        "[data-role=sub-issue-progress]", visible: :all
      )
    end

    it "keeps the parent when the key is absent or null" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)
      headers = api_headers_for(user)

      patch("/api/issues/INFRA-2", params: {title: "A"}, headers:, as: :json)
      absent = json_response["issue"]["parent"]
      patch("/api/issues/INFRA-2", params: {parent: nil}, headers:, as: :json)

      expect([absent, json_response["issue"]["parent"]])
        .to eql(%w[INFRA-1 INFRA-1])
      expect(child.reload.parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eql(0)
    end

    it "accepts a closed parent of the same project" do
      user = create(:user)
      parent, child = family(user)
      parent.update!(status: :done)

      patch_parent(child.identifier, parent.identifier, user:)

      expect(response).to have_http_status(:ok)
      expect(child.reload.parent).to eq(parent)
    end

    it "refuses an unknown, malformed or foreign parent and changes nothing" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)
      theirs = create(:issue, project_key: "THEIRS")
      cases = ["INFRA-99", "junk", theirs.identifier]

      results = cases.map do |value|
        patch_parent(child.identifier, value, user:)
        [response.status, json_response]
      end

      expect(results).to eql(
        [[422, {"errors" => ["Parent not found"]}]] * 3
      )
      expect(child.reload.parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eql(0)
    end

    it "refuses a parent in another project" do
      user = create(:user)
      _, child = family(user)
      other = create(:issue, user:, project_key: "OTHER")

      patch_parent(child.identifier, other.identifier, user:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"])
        .to include("Parent must be in the same Project")
      expect(child.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eql(0)
    end

    it "refuses the issue itself and any descendant as parent" do
      user = create(:user)
      project = create(:issues_project, user:, key: "INFRA")
      a = create(:issue, user:, project:)
      b = create(:issue, user:, project:, parent: a)
      c = create(:issue, user:, project:, parent: b)

      results = [a, b, c].map do |target|
        patch_parent(a.identifier, target.identifier, user:)
        [response.status, json_response["errors"]]
      end

      message = "Parent cannot be this Issue or one of its Sub-issues"
      expect(results).to eql([[422, [message]]] * 3)
      expect(a.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eql(0)
    end

    it "refuses a parent that is not a string and changes nothing" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)

      results = [1, ["INFRA-1"], {"a" => 1}, true, false].map do |value|
        patch_parent(child.identifier, value, user:)
        [response.status, json_response["errors"]]
      end

      expect(results).to eql(
        [[422, ["Parent must be an Issue identifier"]]] * 5
      )
      expect(child.reload.parent).to eq(parent)
    end

    it "lists the parent error with another field's error and saves nothing" do
      user = create(:user)
      _, child = family(user)

      patch(
        "/api/issues/#{child.identifier}",
        params: {title: "", parent: "INFRA-99", labels: ["Nope"]},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"]).to include(
        "Parent not found", "Title can't be blank", "Unknown Label: Nope"
      )
      expect(child.reload.parent_id).to be_nil
      expect(child.title).not_to eql("")
    end

    it "creates an issue under a parent and writes only a created entry" do
      user = create(:user)
      parent, = family(user)

      post(
        api_issues_path,
        params: {project: "INFRA", title: "Sub", parent: parent.identifier},
        headers: api_headers_for(user, name: "CLI"),
        as: :json
      )

      expect(response).to have_http_status(:created)
      expect(json_response["issue"]["parent"]).to eql("INFRA-1")
      expect(Issue.find_by!(title: "Sub").parent).to eq(parent)
      expect(Issues::ActivityEntry.count).to eql(1)
      expect(Issue.find_by!(title: "Sub").activity_entries.sole)
        .to have_attributes(kind: "created", api_token_name: "CLI")
    end

    it "writes a created entry marked with the token name" do
      user = create(:user)
      create(:issues_project, :infra, user:)
      create(:issues_label, user:, name: "Bug")

      post(
        api_issues_path,
        params: {project: "INFRA", title: "New", labels: ["Bug"]},
        headers: api_headers_for(user, name: "CLI"),
        as: :json
      )

      issue = Issue.find_by!(title: "New")
      expect(response).to have_http_status(:created)
      expect(issue.activity_entries.sole).to have_attributes(
        kind: "created",
        from_value: nil,
        to_value: nil,
        api_token_name: "CLI",
        created_at: issue.created_at
      )
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end

    it "creates an issue with no parent for an empty, null or no value" do
      user = create(:user)
      family(user)
      headers = api_headers_for(user)

      parents = [{parent: ""}, {parent: nil}, {}].map do |extra|
        post(
          api_issues_path,
          params: {project: "INFRA", title: "S"}.merge(extra),
          headers:,
          as: :json
        )
        [response.status, json_response["issue"].fetch("parent")]
      end

      expect(parents).to eql([[201, nil]] * 3)
    end

    it "refuses a bad parent on create and creates nothing" do
      user = create(:user)
      family(user)
      other = create(:issue, user:, project_key: "OTHER")
      headers = api_headers_for(user)
      count = Issue.count

      results = ["INFRA-99", other.identifier, 5].map do |value|
        post(
          api_issues_path,
          params: {project: "INFRA", title: "S", parent: value},
          headers:,
          as: :json
        )
        [response.status, json_response["errors"]]
      end

      expect(results).to eql([
        [422, ["Parent not found"]],
        [422, ["Parent must be in the same Project"]],
        [422, ["Parent must be an Issue identifier"]]
      ])
      expect(Issue.count).to eql(count)
    end

    it "lists the parent identifier or null for each issue" do
      user = create(:user)
      parent, child = family(user)
      child.update!(parent:)

      get("/api/issues", headers: api_headers_for(user))

      expect(json_response["issues"].to_h { [it["identifier"], it["parent"]] })
        .to eql({"INFRA-1" => nil, "INFRA-2" => "INFRA-1"})
    end
  end

  describe "url" do
    it "gives each issue the path of its own identifier" do
      user = create(:user)
      other = create(:issue, user:, project_key: "OTHER")
      project = create(:issues_project, user:, key: "INFRA")
      first, second = create_pair(:issue, user:, project:)

      get("/api/issues", headers: api_headers_for(user))

      urls = json_response["issues"].to_h { [it["identifier"], it["url"]] }
      base = "http://www.example.com/issues"
      expect(urls).to eql({
        other.identifier => "#{base}/#{other.identifier}",
        first.identifier => "#{base}/#{first.identifier}",
        second.identifier => "#{base}/#{second.identifier}"
      })
    end

    it "lists nothing for a user with no issues" do
      user = create(:user)

      get("/api/issues", headers: api_headers_for(user))

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"issues" => []})
    end

    it "names the issue created in the 201 response" do
      user = create(:user)
      create(:issue, user:, project_key: "INFRA")

      post(
        api_issues_path,
        params: {project: "INFRA", title: "New one"},
        headers: api_headers_for(user),
        as: :json
      )

      created = Issue.find_by!(title: "New one")
      expect(response).to have_http_status(:created)
      expect(json_response.dig("issue", "url"))
        .to eql("http://www.example.com/issues/#{created.identifier}")
    end

    it "uses https for an HTTPS request" do
      user = create(:user)
      issue = create(:issue, user:)
      https!

      get("/api/issues", headers: api_headers_for(user))

      expect(json_response["issues"].first["url"])
        .to eql("https://www.example.com/issues/#{issue.identifier}")
    end

    it "keeps a nonstandard port on an HTTP request" do
      user = create(:user)
      issue = create(:issue, user:)
      host!("example.test:3000")

      get("/api/issues/#{issue.identifier}", headers: api_headers_for(user))

      expect(json_response.dig("issue", "url"))
        .to eql("http://example.test:3000/issues/#{issue.identifier}")
    end

    it "keeps a nonstandard port on an HTTPS request" do
      user = create(:user)
      issue = create(:issue, user:)
      https!
      host!("app.example.test:8443")

      patch(
        "/api/issues/#{issue.identifier}",
        params: {title: "Moved"},
        headers: api_headers_for(user),
        as: :json
      )

      expect(response).to have_http_status(:ok)
      expect(json_response.dig("issue", "url"))
        .to eql("https://app.example.test:8443/issues/#{issue.identifier}")
    end

    it "uses the forwarded host and scheme" do
      user = create(:user)
      issue = create(:issue, user:)
      headers = api_headers_for(user).merge(
        "X-Forwarded-Host" => "proxy.example.test",
        "X-Forwarded-Proto" => "https"
      )

      get("/api/issues/#{issue.identifier}", headers:)

      expect(json_response.dig("issue", "url"))
        .to eql("https://proxy.example.test/issues/#{issue.identifier}")
    end
  end
end
