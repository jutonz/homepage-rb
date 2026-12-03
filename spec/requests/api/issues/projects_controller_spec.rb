require "rails_helper"

RSpec.describe Api::Issues::ProjectsController do
  describe "index" do
    it "lists the token user's projects ordered by name" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issues_project, user:, key: "B", name: "banana")
      create(:issues_project, user:, key: "A", name: "Cherry")
      create(:issues_project, user:, key: "C", name: "apple")
      create(:issues_project, key: "Z", name: "someone else's")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/projects", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"projects" => [
        {"key" => "C", "name" => "apple"},
        {"key" => "B", "name" => "banana"},
        {"key" => "A", "name" => "Cherry"}
      ]})
    end

    it "gives an empty list to a user without projects" do
      token = create(:api_token)
      create(:issues_project)
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/projects", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"projects" => []})
    end

    it "does not read the path as an identifier" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:issue, user:, project_key: "projects")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/projects", headers:)
      listing = json_response.keys
      get("/api/issues/projects-1", headers:)

      expect([listing, json_response.dig("issue", "identifier")]).to eql(
        [["projects"], "projects-1"]
      )
    end

    it "rejects a missing or unknown token" do
      create(:issues_project)

      get("/api/issues/projects")
      missing = [response.status, json_response]
      get("/api/issues/projects", headers: {"Authorization" => "Bearer no"})

      expect([missing, response.status, json_response]).to eql([
        [401, {"error" => "Token is missing or invalid"}],
        401, {"error" => "Token is missing or invalid"}
      ])
    end

    it "serves a browser session the same data" do
      user = create(:user)
      create(:issues_project, user:, key: "A", name: "a")
      create(:issues_project)
      login_as(user)

      get("/api/issues/projects")

      expect(json_response).to eql(
        {"projects" => [{"key" => "A", "name" => "a"}]}
      )
    end

    it "sets no cookie and keeps an existing browser session" do
      browser_user = create(:user)
      token = create(:api_token)
      create(:issues_project, user: token.user)
      login_as(browser_user)
      get("/home")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/issues/projects", headers:)

      expect(json_response["projects"].size).to eql(1)
      expect(response.cookies).to be_empty
      expect(session["warden.user.user.key"]).to eql(browser_user.id)
    end
  end
end
