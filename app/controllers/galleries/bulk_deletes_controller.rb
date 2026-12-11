# typed: strict

module Galleries
  class BulkDeletesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def create
      gallery = find_gallery
      bulk_delete = authorize(
        Galleries::BulkDelete.new(
          bulk_delete_params.merge(gallery:)
        )
      )

      if bulk_delete.save
        redirect_to(
          gallery_path(
            gallery,
            **existing_query_params.except(
              "selected_ids"
            )
          ),
          notice: "Selected images deleted"
        )
      else
        redirect_to(
          gallery_path(
            gallery,
            **existing_query_params,
            selected_ids: bulk_delete.image_ids
          ),
          alert: "Could not delete images"
        )
      end
    end

    private

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
    end

    sig { returns(ActionController::Parameters) }
    def bulk_delete_params
      params.require(:bulk_delete)
        .permit(image_ids: [])
    end

    sig { returns(T::Hash[String, T.untyped]) }
    def existing_query_params
      request.query_parameters
    end
  end
end
