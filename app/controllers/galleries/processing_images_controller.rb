# typed: strict

module Galleries
  class ProcessingImagesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      gallery = find_gallery
      authorize(gallery, policy_class: Galleries::ProcessingImagesPolicy)
      @gallery = T.let(gallery, T.nilable(Gallery))
      @images = T.let(
        Galleries::ImagePolicy.scope_for(current_user)
          .where(gallery:)
          .unprocessed
          .includes(
            :gallery,
            file_attachment: {blob: :preview_image_attachment}
          ),
        T.nilable(ActiveRecord::Relation)
      )
    end

    private

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user)
        .find(params[:gallery_id])
    end
  end
end
