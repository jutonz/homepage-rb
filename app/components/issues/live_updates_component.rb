# typed: strict

module Issues
  class LiveUpdatesComponent < ApplicationComponent
    erb_template <<~ERB
      <%= helpers.turbo_stream_from(
        @user.issues_stream_name,
        channel: "Issues::LiveUpdatesChannel",
        data: {controller: "reconnect-refresh"}
      ) %>
    ERB

    sig { params(user: User).void }
    def initialize(user:)
      @user = T.let(user, User)
    end
  end
end
