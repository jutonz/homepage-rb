# typed: strict

module Galleries
  class RemoteVideoDownloadRowComponent < ApplicationComponent
    erb_template <<~ERB
      <div
        id="remote_video_download_<%= @remote_video_download.id %>"
        class="flex gap-4 py-3"
        data-role="rvd-row"
      >
        <div class="w-[200px] shrink-0">
          <% if completed_with_image? %>
            <%= render(Galleries::ImageThumbnailComponent.new(
              image: @remote_video_download.image
            )) %>
          <% else %>
            <div
              class="flex items-center justify-center w-full
                     h-[120px] bg-surface-strong rounded text-fg-subtle
                     text-sm"
              data-role="thumbnail-placeholder"
            >
              No video
            </div>
          <% end %>
        </div>

        <div class="flex flex-col items-start gap-1 min-w-0">
          <% if @remote_video_download.linkable_url? %>
            <%= link_to(
              @remote_video_download.url,
              @remote_video_download.url,
              target: "_blank",
              rel: "noopener",
              class: "break-all text-blue-600 dark:text-blue-400 " \
                "hover:text-blue-800 dark:hover:text-blue-300"
            ) %>
          <% else %>
            <span class="break-all" data-role="plain-url">
              <%= @remote_video_download.url %>
            </span>
          <% end %>
          <p class="text-fg-muted text-sm" data-role="created-at">
            <%= l(@remote_video_download.created_at, format: :long) %>
          </p>
          <%= render(Galleries::RemoteVideoDownloadPillComponent.new(
            remote_video_download: @remote_video_download
          )) %>
          <% if failed_with_message? %>
            <p
              class="text-red-600 dark:text-red-400 text-sm"
              data-role="error-message"
            >
              <%= @remote_video_download.error_message %>
            </p>
          <% end %>
          <%= button_to(
            "Retry",
            gallery_remote_video_download_retries_path(
              @remote_video_download.gallery,
              @remote_video_download
            ),
            data: {turbo_confirm: "Re-run this download?"},
            class: "button"
          ) %>
          <%= link_to(
            "Edit",
            edit_gallery_remote_video_download_path(
              @remote_video_download.gallery,
              @remote_video_download
            ),
            class: "button"
          ) %>
          <%= button_to(
            "Delete",
            gallery_remote_video_download_path(
              @remote_video_download.gallery,
              @remote_video_download
            ),
            method: "delete",
            data: {turbo_confirm: "Delete this video download?"},
            class: "button button--danger"
          ) %>
        </div>
      </div>
    ERB

    sig { params(remote_video_download: Galleries::RemoteVideoDownload).void }
    def initialize(remote_video_download:)
      @remote_video_download = remote_video_download
    end

    private

    sig { returns(T::Boolean) }
    def completed_with_image?
      @remote_video_download.status_completed? &&
        @remote_video_download.image.present?
    end

    sig { returns(T::Boolean) }
    def failed_with_message?
      failed? && @remote_video_download.error_message.present?
    end

    sig { returns(T::Boolean) }
    def failed?
      @remote_video_download.status_failed?
    end
  end
end
