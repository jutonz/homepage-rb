# typed: strict

Rails.application.config.after_initialize do
  require "action_cable/subscription_adapter/solid_cable"

  # solid_cable posts every subscriber call to the server's thread pool, which
  # runs the calls in parallel and reorders them. Calling on the polling
  # thread keeps the order of the stored rows. The listener thread rescues
  # only connection errors, so the rescue below keeps one failing subscriber
  # from ending the thread and stopping every stream in the process.
  ActionCable::SubscriptionAdapter::SolidCable::Listener.prepend(
    Module.new do
      sig { params(callback: T.untyped, message: T.untyped).void }
      def invoke_callback(callback, message)
        callback.call(message)
      rescue => e
        Rails.logger.error("solid_cable subscriber failed: #{e.message}")
      end
    end
  )
end
