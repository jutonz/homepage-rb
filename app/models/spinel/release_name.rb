# typed: strict

module Spinel
  class ReleaseName
    include Comparable

    class Malformed < StandardError; end

    FORMAT = /\A(?<date>\d{4}\.\d{2}\.\d{2})(?:\.(?<serial>[1-9]\d*))?\z/

    sig { params(text: T.nilable(String)).returns(ReleaseName) }
    def self.parse(text)
      match = text&.match(FORMAT)
      unless match
        raise(Malformed, "Not a Spinel release name: #{text.inspect}")
      end

      new(
        text: match.string,
        date: Date.strptime(T.must(match[:date]), "%Y.%m.%d"),
        serial: match[:serial].to_i
      )
    rescue Date::Error
      raise(Malformed, "Not a Spinel release name: #{text.inspect}")
    end

    sig { returns(Date) }
    attr_reader :date

    sig { returns(Integer) }
    attr_reader :serial

    sig { params(text: String, date: Date, serial: Integer).void }
    def initialize(text:, date:, serial:)
      @text = text
      @date = date
      @serial = serial
    end

    sig { params(other: T.untyped).returns(T.nilable(Integer)) }
    def <=>(other)
      return unless other.is_a?(ReleaseName)

      [date, serial] <=> [other.date, other.serial]
    end

    sig { returns(String) }
    def to_s = @text
  end
end
