require "rails_helper"

RSpec.describe Api::GalleriesController do
  describe "index" do
    it "lists the token user's visible galleries ordered by name" do
      user = create(:user)
      token = create(:api_token, user:)
      banana = create(:gallery, user:, name: "Banana")
      apple = create(:gallery, user:, name: "apple")
      create(:gallery, name: "someone else's")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"galleries" => [
        {"id" => apple.id, "name" => "apple"},
        {"id" => banana.id, "name" => "Banana"}
      ]})
    end

    it "leaves out a hidden gallery of the user" do
      user = create(:user)
      token = create(:api_token, user:)
      visible = create(:gallery, user:, name: "shown")
      create(:gallery, :hidden, user:, name: "secret")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(json_response["galleries"].map { |entry| entry["id"] })
        .to eql([visible.id])
    end

    it "returns an empty list for a user without galleries" do
      token = create(:api_token)
      create(:gallery)
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(response).to have_http_status(:ok)
      expect(json_response).to eql({"galleries" => []})
    end

    it "rejects a missing token" do
      create(:gallery)

      get("/api/galleries")

      expect([response.status, json_response]).to eql(
        [401, {"error" => "Token is missing or invalid"}]
      )
    end

    it "rejects an unknown token" do
      create(:gallery)
      headers = {"Authorization" => "Bearer nope"}

      get("/api/galleries", headers:)

      expect([response.status, json_response]).to eql(
        [401, {"error" => "Token is missing or invalid"}]
      )
    end

    it "lists more galleries than one page holds" do
      user = create(:user)
      token = create(:api_token, user:)
      per_page = Kaminari.config.default_per_page
      galleries = create_list(:gallery, per_page + 1, user:)
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(json_response["galleries"].map { |entry| entry["id"] })
        .to match_array(galleries.map(&:id))
    end

    it "serves a browser session the same list" do
      user = create(:user)
      gallery = create(:gallery, user:)
      create(:gallery)
      login_as(user)

      get("/api/galleries")

      expect(response).to have_http_status(:ok)
      expect(json_response["galleries"].map { |entry| entry["id"] })
        .to eql([gallery.id])
    end

    it "sets no cookie for a token request" do
      user = create(:user)
      token = create(:api_token, user:)
      create(:gallery, user:)
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(response).to have_http_status(:ok)
      expect(response.cookies).to be_empty
    end

    it "does not clobber an existing browser session" do
      browser_user = create(:user)
      token = create(:api_token)
      create(:gallery, user: token.user)
      login_as(browser_user)
      get("/home")
      headers = {"Authorization" => "Bearer #{token.token}"}

      get("/api/galleries", headers:)

      expect(json_response["galleries"].size).to eql(1)
      expect(session["warden.user.user.key"]).to eql(browser_user.id)
    end
  end
end
