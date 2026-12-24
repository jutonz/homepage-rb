require "rails_helper"

RSpec.describe Api::Issues::LabelsController do
  describe "index" do
    it "lists the token user's labels in name order, ignoring case" do
      user = create(:user)
      create(:issues_label, user:, name: "banana")
      create(:issues_label, user:, name: "Cherry")
      create(:issues_label, user:, name: "apple")
      create(:issues_label, name: "someone else's")
      headers = api_headers_for(user)

      get("/api/issues/labels", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"labels" => [
        {"name" => "apple"}, {"name" => "banana"}, {"name" => "Cherry"}
      ]})
    end

    it "gives an empty list to a user without labels" do
      user = create(:user)
      create(:issues_label)
      headers = api_headers_for(user)

      get("/api/issues/labels", headers:)

      expect(json_response).to eql({"labels" => []})
    end

    it "returns a name with markup unchanged" do
      user = create(:user)
      create(:issues_label, user:, name: "<b>\"x\"&")
      headers = api_headers_for(user)

      get("/api/issues/labels", headers:)

      expect(json_response).to eql({"labels" => [{"name" => "<b>\"x\"&"}]})
    end

    it "does not read the path as an identifier" do
      user = create(:user)
      create(:issue, user:, project_key: "labels")
      headers = api_headers_for(user)

      get("/api/issues/labels", headers:)
      listing = json_response.keys
      get("/api/issues/labels-1", headers:)

      expect([listing, json_response.dig("issue", "identifier")]).to eql(
        [["labels"], "labels-1"]
      )
    end

    it "rejects a missing or unknown token" do
      get("/api/issues/labels")
      missing = [response.status, json_response]
      get("/api/issues/labels", headers: {"Authorization" => "Bearer no"})

      expect([missing, response.status, json_response]).to eql([
        [401, {"error" => "Token is missing or invalid"}],
        401, {"error" => "Token is missing or invalid"}
      ])
    end

    it "serves a browser session the same data" do
      user = create(:user)
      create(:issues_label, user:, name: "a")
      create(:issues_label)
      login_as(user)

      get("/api/issues/labels")

      expect(json_response).to eql({"labels" => [{"name" => "a"}]})
    end
  end

  describe "create" do
    it "creates a label with the stripped name and the case typed" do
      user = create(:user)
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: "  iOS "}, headers:)

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"label" => {"name" => "iOS"}})
      expect(user.issues_labels.pluck(:name)).to eq(["iOS"])
    end

    it "creates a gray label and returns no color" do
      user = create(:user)
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: "Bug"}, headers:)
      created = json_response
      get("/api/issues/labels", headers:)

      expect(created).to eql({"label" => {"name" => "Bug"}})
      expect(json_response).to eql({"labels" => [{"name" => "Bug"}]})
      expect(user.issues_labels.pluck(:color)).to eq(["gray"])
    end

    it "ignores a color param and saves gray" do
      user = create(:user)
      headers = api_headers_for(user)

      post(
        "/api/issues/labels",
        params: {name: "Bug", color: "amber"},
        headers:
      )

      expect(response).to have_http_status(:created)
      expect(json_response).to eql({"label" => {"name" => "Bug"}})
      expect(user.issues_labels.pluck(:color)).to eq(["gray"])
    end

    it "creates a label for a browser session" do
      user = create(:user)
      login_as(user)

      post("/api/issues/labels", params: {name: "Bug"})

      expect(response).to have_http_status(:created)
      expect(user.issues_labels.pluck(:name)).to eq(["Bug"])
    end

    it "rejects a missing or unknown token and stores nothing" do
      post("/api/issues/labels", params: {name: "Bug"})
      missing = response.status
      post(
        "/api/issues/labels",
        params: {name: "Bug"},
        headers: {"Authorization" => "Bearer no"}
      )

      expect([missing, response.status]).to eql([401, 401])
      expect(Issues::Label.count).to eq(0)
    end

    it "refuses a blank, missing, or too long name" do
      user = create(:user)
      headers = api_headers_for(user)

      results = [
        {name: ""}, {name: "   "}, {}, {name: "a" * 51}
      ].map do |params|
        post("/api/issues/labels", params:, headers:)
        [response.status, json_response["errors"].class]
      end

      expect(results).to all(eq([422, Array]))
      expect(user.issues_labels.count).to eq(0)
    end

    it "names the problem in the errors" do
      user = create(:user)
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: ""}, headers:)

      expect(json_response).to eql({"errors" => ["Name can't be blank"]})
    end

    it "refuses a name that duplicates one of mine ignoring case" do
      user = create(:user)
      create(:issues_label, user:, name: "Bug")
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: "BUG"}, headers:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response["errors"]).to eq(["Name has already been taken"])
      expect(user.issues_labels.pluck(:name)).to eq(["Bug"])
    end

    it "accepts a name that another user holds" do
      create(:issues_label, name: "Bug")
      user = create(:user)
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: "Bug"}, headers:)

      expect(response).to have_http_status(:created)
    end

    it "refuses a name that is not a string" do
      user = create(:user)
      headers = api_headers_for(user)

      post("/api/issues/labels", params: {name: ["x"]}, headers:)
      as_array = [response.status, json_response["errors"].class]
      post("/api/issues/labels", params: {name: {a: "b"}}, headers:)

      expect([as_array, response.status]).to eq([[422, Array], 422])
      expect(user.issues_labels.count).to eq(0)
    end
  end
end
