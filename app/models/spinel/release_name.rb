# typed: strict

module Spinel
  class ReleaseName
    include Comparable

    class Malformed < StandardError; end

    FORMAT = /\A\d{4}\.\d{2}\.\d{2}\z/

    sig { params(text: T.nilable(String)).returns(ReleaseName) }
    def self.parse(text)
      unless text&.match?(FORMAT)
        raise(Malformed, "Not a Spinel release name: #{text.inspect}")
      end

      new(text:, date: Date.strptime(text, "%Y.%m.%d"))
    rescue Date::Error
      raise(Malformed, "Not a Spinel release name: #{text.inspect}")
    end

    sig { returns(Date) }
    attr_reader :date

    sig { params(text: String, date: Date).void }
    def initialize(text:, date:)
      @text = text
      @date = date
    end

    sig { params(other: T.untyped).returns(T.nilable(Integer)) }
    def <=>(other)
      return unless other.is_a?(ReleaseName)

      date <=> other.date
    end

    sig { returns(String) }
    def to_s = @text
  end
end
