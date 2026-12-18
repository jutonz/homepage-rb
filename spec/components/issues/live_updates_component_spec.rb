require "rails_helper"

RSpec.describe Issues::LiveUpdatesComponent, type: :component do
  it "subscribes to the signed Issues stream of the user" do
    user = build_stubbed(:user)

    render_inline(described_class.new(user:))

    source = page.find("turbo-cable-stream-source", visible: :all)
    expect(source["channel"]).to eq("Issues::LiveUpdatesChannel")
    expect(source["data-controller"]).to eq("reconnect-refresh")
    name = Turbo::StreamsChannel.verified_stream_name(
      source["signed-stream-name"]
    )
    expect(name).to eq(user.issues_stream_name)
  end
end
