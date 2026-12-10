# typed: strict

module Galleries
  class ImagesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      find_gallery
      authorize(Galleries::Image)
    end

    sig { void }
    def show
      gallery = find_gallery
      image = authorize(find_image(gallery))
      @gallery = T.let(gallery, T.nilable(Gallery))
      @image = T.let(image, T.nilable(Galleries::Image))
      @books = T.let(
        image.books # mutineer:disable-line chain_link -- eager load
          .includes(:gallery)
          .order(:name),
        T.nilable(ActiveRecord::Relation)
      )
      @tag_search = T.let(
        Galleries::TagSearch.new(
          gallery:,
          image:,
          query: params[:tag_query]
        ),
        T.nilable(Galleries::TagSearch)
      )
    end

    sig { void }
    def edit
      gallery = find_gallery
      @gallery = gallery
      @image = authorize(find_image(gallery))
    end

    sig { void }
    def update
      gallery = find_gallery
      image = authorize(find_image(gallery))
      @gallery = gallery
      @image = image

      if image.update(image_params)
        redirect_to [gallery, image], notice: "Image was successfully updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      gallery = find_gallery
      image = authorize(find_image(gallery))
      image.destroy!

      redirect_to(
        gallery_path(gallery),
        status: :see_other,
        notice: "Image was successfully destroyed."
      )
    end

    private

    sig { returns(Gallery) }
    def find_gallery
      GalleryPolicy.scope_for(current_user).find(params[:gallery_id])
    end

    sig { params(gallery: Gallery).returns(Galleries::Image) }
    def find_image(gallery)
      Galleries::ImagePolicy.scope_for(current_user)
        .where(gallery:)
        .find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def image_params
      params.require(:image).permit(:file, :source_url)
    end
  end
end
