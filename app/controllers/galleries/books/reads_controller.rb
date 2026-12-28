# typed: strict

module Galleries
  module Books
    class ReadsController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def show
        gallery = find_gallery
        book = authorize(find_book(gallery))
        @gallery = T.let(gallery, T.nilable(Gallery))
        @book = T.let(book, T.nilable(Galleries::Book))
        @images = T.let(
          book.images.includes(file_attachment: :blob),
          T.nilable(ActiveRecord::Relation)
        )
      end

      private

      sig { returns(Gallery) }
      def find_gallery
        GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
      end

      sig { params(gallery: Gallery).returns(Galleries::Book) }
      def find_book(gallery)
        Galleries::BookPolicy.scope_for(current_user)
          .where(gallery:)
          .find(params[:book_id])
      end
    end
  end
end
