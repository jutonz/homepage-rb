require "webmock"

module FakeSpinelRelease
  extend WebMock::API

  URL = "https://api.github.com/repos/matz/spinel/releases/latest"

  def self.stub
    stub_request(:get, URL)
  end

  def self.latest(tag_name)
    stub.to_return(
      status: 200,
      body: {tag_name:}.to_json,
      headers: {"content-type" => "application/json"}
    )
  end

  def self.with_pin(contents)
    Tempfile.create("spinel-version") do |file|
      file.write(contents)
      file.flush
      yield(Pathname.new(file.path))
    end
  end
end
