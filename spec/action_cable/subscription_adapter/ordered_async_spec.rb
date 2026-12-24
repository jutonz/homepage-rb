require "rails_helper"
require "action_cable/subscription_adapter/ordered_async"

RSpec.describe ActionCable::SubscriptionAdapter::OrderedAsync do
  def subscribe(adapter, subscriber)
    ready = Queue.new
    adapter.subscribe("stream", subscriber, -> { ready << true })
    ready.pop
  end

  describe "#broadcast" do
    it "calls the subscriber on the broadcasting thread, before it returns" do
      adapter = described_class.new(ActionCable.server)
      calls = []
      subscriber = ->(message) { calls << [message, Thread.current] }
      subscribe(adapter, subscriber)

      adapter.broadcast("stream", "payload")

      expect(calls).to eq([["payload", Thread.current]])
    ensure
      adapter.unsubscribe("stream", subscriber)
    end

    it "delivers messages in broadcast order" do
      adapter = described_class.new(ActionCable.server)
      messages = []
      subscriber = ->(message) {
        sleep(0.01) if message == 1
        messages << message
      }
      subscribe(adapter, subscriber)

      (1..5).each { adapter.broadcast("stream", it) }

      expect(messages).to eq([1, 2, 3, 4, 5])
    ensure
      adapter.unsubscribe("stream", subscriber)
    end

    it "logs a subscriber that raises, and returns" do
      adapter = described_class.new(ActionCable.server)
      subscriber = ->(_message) { raise "subscriber down" }
      subscribe(adapter, subscriber)
      allow(Rails.logger).to receive(:error)

      adapter.broadcast("stream", "payload")

      expect(Rails.logger).to have_received(:error)
        .with(a_string_including("subscriber down"))
    ensure
      adapter.unsubscribe("stream", subscriber)
    end

    it "does not rescue an exception that is not a StandardError" do
      adapter = described_class.new(ActionCable.server)
      subscriber = ->(_message) { raise Interrupt }
      subscribe(adapter, subscriber)

      expect { adapter.broadcast("stream", "payload") }
        .to raise_error(Interrupt)
    ensure
      adapter.unsubscribe("stream", subscriber)
    end

    it "returns without an error when no one subscribes" do
      adapter = described_class.new(ActionCable.server)

      expect { adapter.broadcast("empty", "payload") }.not_to raise_error
    end
  end
end
