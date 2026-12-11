# typed: strict

module Galleries
  module Images
    class BooksController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def create
        gallery = find_gallery
        image = gallery.images.find(params[:image_id])
        new_book = authorize(gallery.books.new(book_params))
        new_book.book_images.new(image:, order: 1)

        if new_book.save
          name = new_book.name.truncate(100)
          redirect_to(
            [gallery, image],
            status: :see_other,
            notice: "Created #{name} and added this image."
          )
        else
          @gallery = T.let(gallery, T.nilable(Gallery))
          @image = T.let(image, T.nilable(Galleries::Image))
          @new_book = T.let(new_book, T.nilable(Galleries::Book))
          @books = T.let(
            gallery.books.order(:name),
            T.nilable(ActiveRecord::Relation)
          )
          render(
            "galleries/images/book_images/new",
            status: :unprocessable_content
          )
        end
      end

      private

      sig { returns(Gallery) }
      def find_gallery
        GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
      end

      sig { returns(ActionController::Parameters) }
      def book_params
        params.require(:book).permit(:name)
      end
    end
  end
end
