# typed: strict

module Galleries
  class BulkTag
    include ActiveModel::Model

    sig { returns(T.nilable(Gallery)) }
    attr_accessor :gallery

    sig { returns(T.nilable(T::Array[T.any(String, Integer)])) }
    attr_accessor :image_ids

    sig { returns(T.nilable(T.any(String, Integer))) }
    attr_accessor :tag_id

    validates :gallery, presence: true
    validates :tag_id, presence: true
    validates :image_ids, presence: true

    sig { returns(T::Boolean) }
    def save
      return false unless valid?

      gallery = T.must(self.gallery) # mutineer:disable-line statement_removal -- accessor gives the same value
      tag = gallery.tags.find(T.must(tag_id))
      images = gallery.images.where(id: image_ids)

      ActiveRecord::Base.transaction do
        images.each { |image| image.add_tag(tag) }
      end

      true
    rescue ActiveRecord::RecordNotFound, ActiveRecord::RecordInvalid
      false
    end
  end
end
