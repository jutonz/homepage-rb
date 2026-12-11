# typed: strict

module Galleries
  module BulkUploads
    class TagsController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def create
        gallery = find_gallery
        @gallery = T.let(gallery, T.nilable(Gallery))
        authorize(gallery, :show?)
        @tag = T.let(find_tag, T.nilable(Galleries::Tag))

        respond_to do |format|
          format.turbo_stream
          format.html do
            redirect_to(
              new_gallery_bulk_upload_path(gallery)
            )
          end
        end
      end

      sig { void }
      def destroy
        gallery = find_gallery
        @gallery = T.let(gallery, T.nilable(Gallery))
        authorize(gallery, :show?)
        @tag = T.let(find_tag, T.nilable(Galleries::Tag))

        respond_to do |format|
          format.turbo_stream
          format.html do
            redirect_to(
              new_gallery_bulk_upload_path(gallery)
            )
          end
        end
      end

      private

      sig { returns(Gallery) }
      def find_gallery
        GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
      end

      sig { returns(Galleries::Tag) }
      def find_tag
        T.must(@gallery).tags.find(
          params[:tag_id] || params[:id]
        )
      end
    end
  end
end
