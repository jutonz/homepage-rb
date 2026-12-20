# typed: strict

module Galleries
  module TagSearches
    module ResultActions
      class ImageComponent < BaseComponent
        sig { override.returns(String) }
        def call
          helpers.button_to(
            "Add tag",
            gallery_image_tags_path(gallery, tag_search.image, tag_id: tag.id),
            class: "button",
            data: ACTION_DATA
          )
        end
      end
    end
  end
end
