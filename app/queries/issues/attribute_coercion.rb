# typed: strict

module Issues
  module AttributeCoercion
    sig { params(value: T.untyped).returns(T.nilable(String)) }
    def self.text(value)
      return nil if value.nil?

      value.is_a?(String) ? value : ""
    end

    sig { params(value: T.untyped).returns(T.nilable(String)) }
    def self.status(value)
      key = text(value)
      return key if key.nil? || ::Issue.statuses.key?(key)

      ""
    end
  end
end
