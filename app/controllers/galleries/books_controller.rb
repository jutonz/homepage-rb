# typed: strict

module Galleries
  class BooksController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    PER_PAGE = 20

    sig { void }
    def index
      gallery = find_gallery
      authorize Galleries::Book
      @gallery = T.let(gallery, T.nilable(Gallery))
      @books = T.let(
        Galleries::BookPolicy.scope_for(current_user)
          .where(gallery:)
          .order(:name),
        T.nilable(ActiveRecord::Relation)
      )
    end

    sig { void }
    def show
      gallery = find_gallery
      book = authorize(find_book(gallery))
      @gallery = T.let(gallery, T.nilable(Gallery))
      @book = T.let(book, T.nilable(Galleries::Book))
      @images = T.let(
        book
          .images
          .includes(:gallery)
          .includes(file_attachment: :blob)
          .page(params[:page])
          .per(PER_PAGE),
        T.nilable(ActiveRecord::Relation)
      )
    end

    sig { void }
    def new
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      @book = T.let(
        authorize(gallery.books.new),
        T.nilable(Galleries::Book)
      )
    end

    sig { void }
    def create
      gallery = find_gallery
      book = authorize(gallery.books.new(book_params))
      @gallery = T.let(gallery, T.nilable(Gallery))
      @book = T.let(book, T.nilable(Galleries::Book))

      if book.save
        redirect_to(
          [gallery, book],
          notice: "Book was successfully created."
        )
      else
        render :new, status: :unprocessable_content
      end
    end

    sig { void }
    def edit
      gallery = find_gallery
      @gallery = T.let(gallery, T.nilable(Gallery))
      @book = T.let(
        authorize(find_book(gallery)),
        T.nilable(Galleries::Book)
      )
    end

    sig { void }
    def update
      gallery = find_gallery
      book = authorize(find_book(gallery))
      @gallery = T.let(gallery, T.nilable(Gallery))
      @book = T.let(book, T.nilable(Galleries::Book))

      if book.update(book_params)
        redirect_to(
          [gallery, book],
          notice: "Book was successfully updated."
        )
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      gallery = find_gallery
      book = authorize(find_book(gallery))
      book.destroy!

      redirect_to(
        gallery_books_path(gallery),
        status: :see_other,
        notice: "Book was successfully destroyed."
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
        .find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def book_params
      params.require(:book).permit(:name)
    end
  end
end
