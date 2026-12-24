require "action_cable/subscription_adapter/async"

module ActionCable
  module SubscriptionAdapter
    # The Async adapter posts each subscriber call to the server's thread pool,
    # which reorders messages. This adapter calls on the broadcasting thread,
    # as the solid_cable ordering initializer does in production.
    class OrderedAsync < Async
      private

      def new_subscriber_map
        OrderedSubscriberMap.new(server.event_loop)
      end

      class OrderedSubscriberMap < AsyncSubscriberMap
        def invoke_callback(callback, message)
          callback.call(message)
        rescue => e
          Rails.logger.error("cable subscriber failed: #{e.message}")
        end
      end
    end
  end
end
