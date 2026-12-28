require "rails_helper"

RSpec.describe "Host authorization" do
  def send_request(host, path: "/", forwarded_host: nil)
    reached = []
    app = ->(_env) {
      reached << true
      [200, {"content-type" => "text/plain"}, ["ok"]]
    }
    config = Rails.application.config
    middleware = ActionDispatch::HostAuthorization.new(
      app,
      config.x.known_hosts,
      **config.host_authorization
    )
    env = Rack::MockRequest.env_for(path, "HTTP_HOST" => host)
    env["HTTP_X_FORWARDED_HOST"] = forwarded_host if forwarded_host

    status, _headers, body = middleware.call(env)

    {status:, body: body.each.to_a.join, reached: reached.any?}
  end

  def expect_passes(result)
    expect(result).to eq({status: 200, body: "ok", reached: true})
  end

  def expect_refused(result)
    expect(result).to eq({status: 403, body: "", reached: false})
  end

  describe "known hosts" do
    it "lists exactly the two known hosts, frozen" do
      known_hosts = Rails.application.config.x.known_hosts

      expect(known_hosts).to eq(%w[app.jutonz.com app.home.jutonz.com])
      expect(known_hosts).to be_frozen
    end
  end

  describe "a known host" do
    %w[app.jutonz.com app.home.jutonz.com].each do |host|
      it "passes for #{host}" do
        result = send_request(host)

        expect_passes(result)
      end
    end

    %w[APP.JUTONZ.COM App.Home.Jutonz.Com].each do |host|
      it "passes without regard to case for #{host}" do
        result = send_request(host)

        expect_passes(result)
      end
    end

    %w[app.jutonz.com:8443 app.home.jutonz.com:443].each do |host|
      it "passes with any port for #{host}" do
        result = send_request(host)

        expect_passes(result)
      end
    end
  end

  describe "an unknown host" do
    it "gets an empty 403" do
      result = send_request("evil.example")

      expect_refused(result)
    end

    %w[x.app.jutonz.com x.app.home.jutonz.com].each do |host|
      it "gets a 403 for the subdomain #{host}" do
        result = send_request(host)

        expect_refused(result)
      end
    end

    %w[
      evil.jutonz.com
      jutonz.com
      home.jutonz.com
      evilapp.jutonz.com
      app.jutonz.com.evil.example
    ].each do |host|
      it "gets a 403 for the look-alike #{host}" do
        result = send_request(host)

        expect_refused(result)
      end
    end

    %w[app.jutonz.com. app.home.jutonz.com.].each do |host|
      it "gets a 403 for the trailing dot in #{host}" do
        result = send_request(host)

        expect_refused(result)
      end
    end
  end

  describe "X-Forwarded-Host" do
    [
      "evil.example",
      "app.jutonz.com, evil.example"
    ].each do |forwarded_host|
      it "gets a 403 when the last entry is unknown: #{forwarded_host}" do
        result = send_request(
          "app.jutonz.com",
          forwarded_host:
        )

        expect_refused(result)
      end
    end

    [
      ["app.jutonz.com", "app.home.jutonz.com"],
      ["app.home.jutonz.com", "app.home.jutonz.com"],
      ["app.jutonz.com", "evil.example, app.jutonz.com"]
    ].each do |host, forwarded_host|
      it "passes when the last entry is known: #{host}, #{forwarded_host}" do
        result = send_request(host, forwarded_host:)

        expect_passes(result)
      end
    end
  end

  describe "the /up path" do
    [
      ["10.0.0.5:3000", "/up"],
      ["10.0.0.5", "/up"],
      ["10.0.0.5:3000", "/up?x=1"],
      ["evil.example", "/up"]
    ].each do |host, path|
      it "passes on any host: #{host} #{path}" do
        result = send_request(host, path:)

        expect_passes(result)
      end
    end

    %w[/ /upload /up/x /up.json].each do |path|
      it "gets a 403 on an IP host for the path #{path}" do
        result = send_request("10.0.0.5:3000", path:)

        expect_refused(result)
      end
    end
  end

  describe "the test environment" do
    it "has no host list and no host check in the stack" do
      config = Rails.application.config
      stack = Rails.application.middleware.middlewares

      expect(config.hosts).to be_empty
      expect(stack).not_to include(ActionDispatch::HostAuthorization)
    end

    it "lets a request for any host reach the app" do
      env = Rack::MockRequest.env_for("/", "HTTP_HOST" => "evil.example")

      status, _headers, _body = Rails.application.call(env)

      expect(status).not_to eq(403)
    end
  end
end
