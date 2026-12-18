require "rails_helper"

RSpec.describe SessionsController do
  describe "new" do
    it "sends app.home.jutonz.com to the home provider" do
      host!("app.home.jutonz.com")
      https!

      get("/session/new")

      query = Rack::Utils.parse_query(response.location.split("?", 2).last)
      expect(response.location)
        .to start_with("https://home.jutonz.com/#/login?")
      expect(query["sso_redirect"]).to eq(
        "https://app.home.jutonz.com/session/callback"
      )
    end

    it "sends app.jutonz.com to the default provider" do
      host!("app.jutonz.com")
      https!

      get("/session/new")

      query = Rack::Utils.parse_query(response.location.split("?", 2).last)
      expect(response.location).to start_with("https://jutonz.com/#/login?")
      expect(query["sso_redirect"]).to eq(
        "https://app.jutonz.com/session/callback"
      )
    end

    it "sends localhost to the default provider" do
      host!("localhost")

      get("/session/new")

      expect(response.location).to start_with("https://jutonz.com/#/login?")
    end

    it "sends home.jutonz.com to the default provider" do
      host!("home.jutonz.com")

      get("/session/new")

      expect(response.location).to start_with("https://jutonz.com/#/login?")
    end

    it "sends x.app.home.jutonz.com to the default provider" do
      host!("x.app.home.jutonz.com")

      get("/session/new")

      expect(response.location).to start_with("https://jutonz.com/#/login?")
    end

    it "sends APP.HOME.JUTONZ.COM to the default provider" do
      host!("APP.HOME.JUTONZ.COM")

      get("/session/new")

      expect(response.location).to start_with("https://jutonz.com/#/login?")
    end

    it "ignores the port when it picks the provider" do
      host!("app.home.jutonz.com:8443")

      get("/session/new")

      expect(response.location)
        .to start_with("https://home.jutonz.com/#/login?")
    end

    it "sends the default test host to the default provider" do
      get("/session/new")

      expect(response.location).to start_with("https://jutonz.com/#/login?")
    end
  end

  describe "an unauthenticated request on app.home.jutonz.com" do
    it "stores return_to and signs in at the home provider" do
      host!("app.home.jutonz.com")
      https!

      get("/settings")

      expect(session[:return_to]).to eq("/settings")
      expect(response)
        .to redirect_to("https://app.home.jutonz.com/session/new")

      follow_redirect!

      expect(response.location)
        .to start_with("https://home.jutonz.com/#/login?")
    end
  end

  describe "credentials" do
    it "reads no provider_url from the credentials" do
      readers = Dir.glob("{app,config,spec}/**/*.rb").select do |path|
        next false if path == __FILE__.delete_prefix("#{Dir.pwd}/")

        File.read(path).match?(/credentials.*provider_url/)
      end

      expect(readers).to eq([])
    end
  end
end
