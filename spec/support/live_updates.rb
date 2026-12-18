module LiveUpdates
  class Update
    attr_reader :raw, :card

    def initialize(payload)
      @raw = JSON.parse(payload)
      @stream = Capybara.string(raw).find("turbo-stream")
      @card = Capybara.string(raw[%r{<template>(.*)</template>}m, 1])
    end

    def [](name) = @stream[name]
  end

  def live_updates(user)
    ActionCable.server.pubsub.broadcasts(user.issues_stream_name).map do
      Update.new(it)
    end
  end

  def raise_on_broadcast
    allow(Turbo::StreamsChannel).to receive(:broadcast_action_to)
      .and_raise(RuntimeError, "cable down")
  end
end
