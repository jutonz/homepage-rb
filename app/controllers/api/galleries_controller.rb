# typed: true

module Api
  class GalleriesController < BaseController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    def index
      authorize(Gallery)
      galleries = GalleryPolicy.scope_for(current_user).visible.order(:name)
      render(json: {galleries: galleries.map { |gallery| entry(gallery) }})
    end

    private

    def entry(gallery)
      {id: gallery.id, name: gallery.name}
    end
  end
end
