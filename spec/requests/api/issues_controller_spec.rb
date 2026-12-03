require "rails_helper"

RSpec.describe Api::IssuesController do
  describe "show" do
    it "returns the issue in the shared JSON shape" do
      user = create(:user)
      token = create(:api_token, user:)
      issue = create(
        :issue, :with_pr_url, user:, project_key: "INFRA",
        status: :in_progress, title: "Fix it",
        description: "<div>Hello <strong>world</strong></div>"
      )
      create(:issue, user:, project: issue.project, title: "Bystander")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"issue" => {
        "identifier" => "INFRA-1",
        "title" => "Fix it",
        "status" => "in_progress",
        "project_key" => "INFRA",
        "pr_url" => "https://github.com/o/r/pull/1",
        "description" => "<div>Hello <strong>world</strong></div>",
        "description_text" => "Hello world"
      }})
      expect(json_response["issue"].keys).to eql(%w[
        identifier title status project_key pr_url description
        description_text
      ])
    end

    it "gives null and empty strings for a bare issue" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "INFRA")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)

      expect(json_response["issue"].values_at(
        "pr_url", "description", "description_text"
      )).to eql([nil, "", ""])
    end

    it "resolves the key in any letter case" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "InFra")
      headers = {"Authorization" => "Bearer #{token.token}"}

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
      token = create(:api_token, user:)
      keys = ["In-fra x", "v1.2", "a/b", "50%", "Ümlaut"]
      keys.each { create(:issue, user:, project_key: it) }
      headers = {"Authorization" => "Bearer #{token.token}"}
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
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "infra")
      create(:issue, project_key: "INFRA")
      create(:issue, project_key: "OTHER")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)
      own = response.status
      get("/api/issues/OTHER-1", headers:)

      expect([own, response.status, json_response]).to eql(
        [200, 404, {"error" => "Issue not found"}]
      )
    end

    it "hides another user's issue behind a same-key project" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "infra")
      other = create(:issue, project_key: "INFRA")
      create(:issue, user: other.user, project: other.project)
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)
      own = json_response.dig("issue", "identifier")
      get("/api/issues/INFRA-2", headers:)

      expect([own, response.status, response.body]).to eql(
        ["infra-1", 404, "{\"error\":\"Issue not found\"}"]
      )
    end

    it "stops a stale identifier after a key rename" do
      user = create(:user)
      token = create(:api_token, user:)
      issue = create(:issue, user:, project_key: "INFRA")
      issue.project.update!(key: "PLAT")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)
      old = [response.status, json_response]
      get("/api/issues/PLAT-1", headers:)

      expect([old, response.status]).to eql(
        [[404, {"error" => "Issue not found"}], 200]
      )
    end

    it "stops a stale identifier after a move" do
      user = create(:user)
      token = create(:api_token, user:)
      issue = create(:issue, user:, project_key: "INFRA")
      target = create(:issues_project, user:, key: "PLAT")
      issue.project = target
      issue.save_with_number
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)
      old = [response.status, json_response]
      get("/api/issues/PLAT-1", headers:)

      expect([old, response.status]).to eql(
        [[404, {"error" => "Issue not found"}], 200]
      )
    end

    it "gives one 404 for unknown and malformed identifiers" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "INFRA")
      headers = {"Authorization" => "Bearer #{token.token}"}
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
      token = create(:api_token)
      create(:issue, user: token.user, project_key: "INFRA")
      login_as(browser_user)
      get("/home")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/INFRA-1", headers:)

      expect(response).to have_http_status(:ok)
      expect(response.cookies).to be_empty
      expect(session["warden.user.user.key"]).to eql(browser_user.id)
    end
  end
end
