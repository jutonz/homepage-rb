# typed: strict

module Api
  class GalleriesController < BaseController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      authorize(Gallery)
      galleries = GalleryPolicy.scope_for(current_user).visible.order(:name)
      render(json: {galleries: galleries.map { |gallery| entry(gallery) }})
    end

    private

    sig { params(gallery: Gallery).returns(T::Hash[Symbol, T.untyped]) }
    def entry(gallery)
      {id: gallery.id, name: gallery.name}
    end
  end
end
