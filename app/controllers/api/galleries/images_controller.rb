# typed: strict

module Api
  module Galleries
    class ImagesController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def create
        gallery = find_gallery
        image = authorize(gallery.images.build(image_params))

        if image.save
          image.add_tag(tagging_needed(gallery))
          ::Galleries::ImageProcessingJob.perform_later(image)
          render json: image, status: :created
        else
          render json: {
            errors: image.errors.full_messages
          }, status: :bad_request
        end
      end

      private

      sig { returns(Gallery) }
      def find_gallery
        GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
      end

      sig { returns(T::Hash[Symbol, T.untyped]) }
      def image_params
        {file: params[:file], source_url: params[:source_url]}
      end

      sig { params(gallery: Gallery).returns(::Galleries::Tag) }
      def tagging_needed(gallery)
        ::Galleries::Tag.tagging_needed(gallery)
      end
    end
  end
end
