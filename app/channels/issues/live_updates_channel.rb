# typed: strict

module Issues
  class LiveUpdatesChannel < Turbo::StreamsChannel
    sig { void }
    def subscribed
      name = verified_stream_name_from_params
      if name == current_user.issues_stream_name
        stream_from(name)
      else
        reject
      end
    end

    private

    # Action Cable hands each message to a worker pool, which reorders them.
    # Transmitting inline keeps the order that the listener polled.
    sig do
      params(
        broadcasting: String,
        user_handler: T.untyped,
        coder: T.untyped
      ).returns(T.untyped)
    end
    def worker_pool_stream_handler(broadcasting, user_handler, coder: nil)
      stream_handler(broadcasting, user_handler, coder:)
    end
  end
end
