# typed: strict

module Galleries
  class RemoteVideoDownloadPillComponent < ApplicationComponent
    STATUS_COLORS = T.let(
      {
        "pending" => :gray,
        "downloading" => :blue,
        "completed" => :green,
        "failed" => :red
      }.freeze,
      T::Hash[String, Symbol]
    )

    erb_template <<~ERB
      <%= render(PillComponent.new(
        text: @remote_video_download.status,
        color: STATUS_COLORS.fetch(@remote_video_download.status, :gray)
      )) %>
    ERB

    sig { params(remote_video_download: Galleries::RemoteVideoDownload).void }
    def initialize(remote_video_download:)
      @remote_video_download = remote_video_download
    end
  end
end
