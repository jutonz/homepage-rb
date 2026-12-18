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
  end
end
