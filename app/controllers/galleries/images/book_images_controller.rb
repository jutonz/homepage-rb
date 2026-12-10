# typed: strict

module Galleries
  module Images
    class BookImagesController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def new
        gallery = find_gallery
        image = find_image(gallery)
        authorize(Galleries::BookImage)
        assign_new_view_state(gallery, image)
      end

      sig { void }
      def create
        gallery = find_gallery
        image = find_image(gallery)
        book = find_book(gallery)
        book_image = authorize(
          book.book_images.new(
            image:,
            order: next_order(book)
          )
        )

        if book_image.save
          redirect_to(
            [gallery, image],
            notice: "Image added to book."
          )
        else
          assign_new_view_state(gallery, image)
          flash.now[:alert] = book_image.errors.full_messages.to_sentence
          render :new, status: :unprocessable_content
        end
      end

      private

      sig { params(gallery: Gallery, image: Galleries::Image).void }
      def assign_new_view_state(gallery, image)
        @gallery = T.let(gallery, T.nilable(Gallery))
        @image = T.let(image, T.nilable(Galleries::Image))
        @books = T.let(
          gallery.books.order(:name),
          T.nilable(ActiveRecord::Relation)
        )
      end

      sig { returns(Gallery) }
      def find_gallery
        GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
      end

      sig { params(gallery: Gallery).returns(Galleries::Image) }
      def find_image(gallery)
        Galleries::ImagePolicy.scope_for(current_user)
          .where(gallery:)
          .find(params[:image_id])
      end

      sig { params(gallery: Gallery).returns(Galleries::Book) }
      def find_book(gallery)
        Galleries::BookPolicy.scope_for(current_user)
          .where(gallery:)
          .find(params[:book_id])
      end

      sig { params(book: Galleries::Book).returns(Integer) }
      def next_order(book)
        (book.book_images.maximum(:order) || 0) + 1
      end
    end
  end
end
