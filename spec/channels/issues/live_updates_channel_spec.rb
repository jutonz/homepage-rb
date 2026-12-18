require "rails_helper"

RSpec.describe Issues::LiveUpdatesChannel do
  def forged_name(user)
    encoded = Base64.strict_encode64(user.issues_stream_name.to_json)
    "#{encoded}--forged"
  end

  it "confirms and streams from the subscriber's own signed name" do
    user = create(:user)
    stub_connection(current_user: user)
    signed = Turbo::StreamsChannel.signed_stream_name(user.issues_stream_name)

    subscribe(signed_stream_name: signed)

    expect(subscription).to be_confirmed
    expect(subscription).to have_stream_from(user.issues_stream_name)
  end

  it "refuses another user's valid signed name" do
    user = create(:user)
    other = create(:user)
    stub_connection(current_user: user)
    signed = Turbo::StreamsChannel.signed_stream_name(other.issues_stream_name)

    subscribe(signed_stream_name: signed)

    expect(subscription).to be_rejected
  end

  it "refuses an unsigned stream name" do
    user = create(:user)
    stub_connection(current_user: user)

    subscribe(signed_stream_name: user.issues_stream_name)

    expect(subscription).to be_rejected
  end

  it "refuses a forged signature" do
    user = create(:user)
    stub_connection(current_user: user)

    subscribe(signed_stream_name: forged_name(user))

    expect(subscription).to be_rejected
  end
end
