# typed: strict

module Galleries
  class BulkUploadsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def new
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      @bulk_upload = T.let(
        authorize(Galleries::BulkUpload.new(gallery:)),
        T.nilable(Galleries::BulkUpload)
      )
      @tag_search = T.let(
        Galleries::TagSearch.new(gallery:),
        T.nilable(Galleries::TagSearch)
      )
    end

    sig { void }
    def create
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      bulk_upload =
        bulk_upload_params
          .to_h
          .merge({gallery:})
          .then { authorize(Galleries::BulkUpload.new(it)) }
      @bulk_upload = T.let(bulk_upload, T.nilable(Galleries::BulkUpload))

      if bulk_upload.save
        redirect_to(
          gallery_processing_images_path(gallery),
          notice: "Bulk upload successful"
        )
      else
        @tag_search = T.let(
          Galleries::TagSearch.new(gallery:),
          T.nilable(Galleries::TagSearch)
        )
        render :new, status: :unprocessable_content
      end
    end

    private

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
    end

    sig { returns(ActionController::Parameters) }
    def bulk_upload_params
      params
        .require(:bulk_upload)
        .permit(files: [], tag_ids: [])
    end
  end
end
