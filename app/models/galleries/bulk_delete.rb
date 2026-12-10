# typed: strict

module Galleries
  class BulkDelete
    include ActiveModel::Model

    sig { returns(T.nilable(Gallery)) }
    attr_accessor :gallery

    sig { returns(T.nilable(T::Array[T.any(String, Integer)])) }
    attr_accessor :image_ids

    validates :gallery, presence: true
    validates :image_ids, presence: true

    sig { returns(T::Boolean) }
    def save
      return false unless valid?

      images = T.must(gallery).images.where(id: image_ids)

      ActiveRecord::Base.transaction do
        images.destroy_all
      end

      true
    end
  end
end
