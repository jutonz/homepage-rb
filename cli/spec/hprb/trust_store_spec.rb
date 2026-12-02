require_relative "../support/harness"

RSpec.describe Hprb::TrustStore do
  def with_bundle
    Dir.mktmpdir do |dir|
      bundle = File.join(dir, "cert.pem")
      File.write(bundle, "pem")
      yield(bundle)
    end
  end

  it "sets SSL_CERT_FILE to the bundle when neither variable is set" do
    with_bundle do |bundle|
      env = {}

      described_class.prepare(env, bundle)

      expect(env).to eq({"SSL_CERT_FILE" => bundle})
    end
  end

  it "keeps a SSL_CERT_FILE that the user set" do
    with_bundle do |bundle|
      env = {"SSL_CERT_FILE" => "/mine.pem"}

      described_class.prepare(env, bundle)

      expect(env).to eq({"SSL_CERT_FILE" => "/mine.pem"})
    end
  end

  it "leaves the env alone when the user set SSL_CERT_DIR" do
    with_bundle do |bundle|
      env = {"SSL_CERT_DIR" => "/mine"}

      described_class.prepare(env, bundle)

      expect(env).to eq({"SSL_CERT_DIR" => "/mine"})
    end
  end

  it "counts an empty SSL_CERT_FILE as unset" do
    with_bundle do |bundle|
      env = {"SSL_CERT_FILE" => ""}

      described_class.prepare(env, bundle)

      expect(env).to eq({"SSL_CERT_FILE" => bundle})
    end
  end

  it "counts an empty SSL_CERT_DIR as unset" do
    with_bundle do |bundle|
      env = {"SSL_CERT_DIR" => ""}

      described_class.prepare(env, bundle)

      expect(env).to eq({"SSL_CERT_DIR" => "", "SSL_CERT_FILE" => bundle})
    end
  end

  it "leaves the env alone when the bundle does not exist" do
    Dir.mktmpdir do |dir|
      env = {}

      described_class.prepare(env, File.join(dir, "missing.pem"))

      expect(env).to eq({})
    end
  end

  it "uses /etc/ssl/cert.pem as the default bundle" do
    expect(described_class::SYSTEM_BUNDLE).to eq("/etc/ssl/cert.pem")
  end
end
