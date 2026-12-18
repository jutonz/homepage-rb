require "rails_helper"

RSpec.describe ActionCable::SubscriptionAdapter::SolidCable::Listener do
  describe "#invoke_callback" do
    it "calls the subscriber on the calling thread, before it returns" do
      caller_thread = Thread.current
      executor = Concurrent::SingleThreadExecutor.new
      listener = described_class.allocate
      listener.instance_variable_set(:@executor, executor)
      calls = []
      subscriber = ->(message) {
        calls << [message, Thread.current.equal?(caller_thread)]
      }

      listener.send(:invoke_callback, subscriber, "payload")

      expect(calls).to eq([["payload", true]])
    ensure
      executor.shutdown
    end

    it "logs a subscriber that raises, and returns" do
      listener = described_class.allocate
      subscriber = ->(_message) { raise "subscriber down" }
      allow(Rails.logger).to receive(:error)

      listener.invoke_callback(subscriber, "payload")

      expect(Rails.logger).to have_received(:error)
        .with(a_string_including("subscriber down"))
    end

    it "does not rescue an exception that is not a StandardError" do
      listener = described_class.allocate
      subscriber = ->(_message) { raise Interrupt }

      expect { listener.invoke_callback(subscriber, "payload") }
        .to raise_error(Interrupt)
    end
  end
end
