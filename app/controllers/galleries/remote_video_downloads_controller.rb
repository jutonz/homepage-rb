# typed: strict

module Galleries
  class RemoteVideoDownloadsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      authorize(gallery.remote_video_downloads.new, :index?)
      @remote_video_downloads = T.let(
        gallery.remote_video_downloads
          .includes(image: [:gallery, {file_attachment: :blob}])
          .order(created_at: :desc),
        T.nilable(ActiveRecord::Relation)
      )
    end

    sig { void }
    def new
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      @remote_video_download = T.let(
        authorize(gallery.remote_video_downloads.new),
        T.nilable(Galleries::RemoteVideoDownload)
      )
    end

    sig { void }
    def edit
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      @remote_video_download = T.let(
        authorize(gallery.remote_video_downloads.find(params[:id])),
        T.nilable(Galleries::RemoteVideoDownload)
      )
    end

    sig { void }
    def create
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      remote_video_download = authorize(
        gallery.remote_video_downloads.build(
          remote_video_download_params
        )
      )
      @remote_video_download = T.let(
        remote_video_download,
        T.nilable(Galleries::RemoteVideoDownload)
      )

      if remote_video_download.save
        Galleries::RemoteVideoDownloadJob.perform_later(
          remote_video_download
        )
        redirect_to(
          gallery_remote_video_downloads_path(gallery),
          notice: "Video download queued"
        )
      else
        render :new, status: :unprocessable_content
      end
    end

    sig { void }
    def update
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      remote_video_download = authorize(
        gallery.remote_video_downloads.find(params[:id])
      )
      @remote_video_download = T.let(
        remote_video_download,
        T.nilable(Galleries::RemoteVideoDownload)
      )

      if remote_video_download.update(remote_video_download_params)
        redirect_to(
          gallery_remote_video_downloads_path(gallery),
          notice: "Video download was updated."
        )
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      gallery = find_gallery
      remote_video_download = authorize(
        gallery.remote_video_downloads.find(params[:id])
      )

      remote_video_download.destroy!
      cancel_metube_entry(remote_video_download)

      redirect_to(
        gallery_remote_video_downloads_path(gallery),
        status: :see_other,
        notice: "Video download was deleted."
      )
    end

    private

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
    end

    sig { params(remote_video_download: Galleries::RemoteVideoDownload).void }
    def cancel_metube_entry(remote_video_download)
      Galleries::VideoDownloader::Metube.new
        .delete_by_prefix(remote_video_download.metube_prefix)
    rescue => e
      Rails.logger.warn(
        "RemoteVideoDownload #{remote_video_download.id} " \
        "metube cleanup failed: #{e.message}"
      )
    end

    sig { returns(ActionController::Parameters) }
    def remote_video_download_params
      params
        .require(:remote_video_download)
        .permit(:url)
    end
  end
end
