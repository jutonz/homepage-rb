require_relative "../support/harness"

RSpec.describe Hprb::CommentList do
  def comment(**overrides)
    {
      "id" => 1, "body" => "b", "created_at" => "2026-12-01T10:00:00.000Z",
      "updated_at" => "2026-12-01T11:00:00.000Z", "via" => nil
    }.merge(overrides.transform_keys(&:to_s))
  end

  def build(comments)
    described_class.from_response({"comments" => comments}, "http://x")
  end

  it "says there are no comments for an empty list" do
    list = build([])

    expect([list.lines, list.to_json]).to eq(
      [["No comments."], "{\"comments\":[]}"]
    )
  end

  it "prints the date, then the body, with a blank line between two" do
    list = build([
      comment(body: "First\nline two"),
      comment(id: 2, body: "Äpfel ✓", created_at: "2026-12-02T10:00:00.000Z")
    ])

    expect(list.lines).to eq([
      "2026-12-01T10:00:00.000Z", "First", "line two", "",
      "2026-12-02T10:00:00.000Z", "Äpfel ✓"
    ])
  end

  it "adds the token name to the header when the comment has one" do
    list = build([comment(via: "agent"), comment(id: 2)])

    expect(list.lines).to eq([
      "2026-12-01T10:00:00.000Z via agent", "b", "",
      "2026-12-01T10:00:00.000Z", "b"
    ])
  end

  it "keeps the five keys, in order, and the server's row order" do
    entries = [comment(id: 2, via: "agent"), comment(id: 1)].map do |entry|
      entry.to_a.reverse.to_h.merge("extra" => 1)
    end

    list = build(entries)

    expect(list.to_json).to eq(
      "{\"comments\":[" \
        "{\"id\":2,\"body\":\"b\"," \
        "\"created_at\":\"2026-12-01T10:00:00.000Z\"," \
        "\"updated_at\":\"2026-12-01T11:00:00.000Z\",\"via\":\"agent\"}," \
        "{\"id\":1,\"body\":\"b\"," \
        "\"created_at\":\"2026-12-01T10:00:00.000Z\"," \
        "\"updated_at\":\"2026-12-01T11:00:00.000Z\",\"via\":null}]}"
    )
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"comments" => nil}, {"comments" => {}}, {"comments" => [1]},
      {"comments" => [comment, nil]},
      {"comments" => [comment.except("via")]},
      {"comments" => [comment(via: 5)]}
    ]
    bad += %w[id body created_at updated_at].flat_map do |key|
      [{"comments" => [comment.except(key)]},
        {"comments" => [comment(key => nil)]},
        {"comments" => [comment(key => [])]}]
    end

    messages = bad.map do |body|
      described_class.from_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end

  it "gives false, not nil, for a comment that is not a hash" do
    expect(described_class.valid_entry?(42)).to be(false)
  end

  it "rejects a comment that is no hash or has a bad id" do
    bad = [nil, 5, [], comment(id: "1"), comment(id: 1.5)]

    messages = bad.map do |entry|
      described_class.copy_entry(entry, "http://x")
    rescue Hprb::Error => error
      error.message
    end

    expect(messages).to eq(["unexpected response from http://x"] * 5)
  end
end
