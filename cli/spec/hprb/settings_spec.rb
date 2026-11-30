require_relative "../support/harness"

RSpec.describe Hprb::Settings do
  it "prefers the file URL over the default" do
    settings = described_class.resolve({}, {"url" => "http://file"})

    expect(settings.url).to eq("http://file")
  end

  it "prefers HPRB_URL over the file URL" do
    env = {"HPRB_URL" => "http://env"}

    settings = described_class.resolve(env, {"url" => "http://file"})

    expect(settings.url).to eq("http://env")
  end

  it "prefers the flag over HPRB_URL" do
    env = {"HPRB_URL" => "http://env"}

    settings = described_class.resolve(env, {}, "http://flag")

    expect(settings.url).to eq("http://flag")
  end

  it "counts an empty URL as unset at every level" do
    env = {"HPRB_URL" => ""}

    settings = described_class.resolve(env, {"url" => ""}, "")

    expect(settings.url).to eq("https://app.jutonz.com")
  end

  it "falls through an empty flag to HPRB_URL" do
    env = {"HPRB_URL" => "http://env"}

    settings = described_class.resolve(env, {}, "")

    expect(settings.url).to eq("http://env")
  end

  it "reads the token from the file" do
    settings = described_class.resolve({}, {"api_token" => "from-file"})

    expect(settings.api_token).to eq("from-file")
  end

  it "prefers HPRB_API_TOKEN over the file token" do
    env = {"HPRB_API_TOKEN" => "from-env"}

    settings = described_class.resolve(env, {"api_token" => "from-file"})

    expect(settings.api_token).to eq("from-env")
  end

  it "counts an empty HPRB_API_TOKEN as unset" do
    env = {"HPRB_API_TOKEN" => ""}

    settings = described_class.resolve(env, {"api_token" => "from-file"})

    expect(settings.api_token).to eq("from-file")
  end

  it "ignores file values that are not strings" do
    file_data = {"url" => 5, "api_token" => ["x"]}

    settings = described_class.resolve({}, file_data)

    expect([settings.url, settings.api_token]).to eq(
      ["https://app.jutonz.com", nil]
    )
  end
end
