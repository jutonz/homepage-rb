require_relative "../support/harness"

RSpec.describe Hprb::LabelList do
  def build(labels)
    described_class.from_response({"labels" => labels}, "http://x")
  end

  it "prints one name per line, as the server sent them" do
    list = build([{"name" => "B, C"}, {"name" => "A", "id" => 1}])

    expect(list.lines).to eq(["B, C", "A"])
  end

  it "says there are no labels for an empty list" do
    list = build([])

    expect([list.lines, list.to_json]).to eq(
      [["No labels."], "{\"labels\":[]}"]
    )
  end

  it "keeps only the name of each label" do
    list = build([{"name" => "A", "id" => 1}, {"name" => "B, C"}])

    expect(list.to_json).to eq(
      "{\"labels\":[{\"name\":\"A\"},{\"name\":\"B, C\"}]}"
    )
  end

  it "reads the name of a created label" do
    name = described_class.created_name(
      {"label" => {"name" => "New", "id" => 3}}, "http://x"
    )

    expect(name).to eq("New")
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"labels" => nil}, {"labels" => {}}, {"labels" => [1]},
      {"labels" => [{"name" => nil}]}, {"labels" => [{"name" => 1}]},
      {"labels" => [{}]}, {"labels" => [{"name" => "A"}, nil]}
    ]

    messages = bad.map do |body|
      described_class.from_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end

  it "rejects a created label with a bad shape" do
    bad = [
      {}, {"label" => nil}, {"label" => []}, {"label" => {}},
      {"label" => {"name" => 1}}
    ]

    messages = bad.map do |body|
      described_class.created_name(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end
end
