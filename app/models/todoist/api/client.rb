# typed: strict

# frozen_string_literal: true

module Todoist
  module Api
    class Client
      URL = "https://api.todoist.com"

      sig do
        params(
          path: String,
          params: T.nilable(T::Hash[String, T.untyped])
        ).returns(Faraday::Response)
      end
      def self.get(path, params = nil) = new.get(path, params)

      sig do
        params(
          path: String,
          params: T.nilable(T::Hash[String, T.untyped])
        ).returns(Faraday::Response)
      end
      def self.post(path, params = nil) = new.post(path, params)

      sig { void }
      def initialize
        @connection = T.let(build_connection, Faraday::Connection)
      end

      sig do
        params(
          path: String,
          params: T.nilable(T::Hash[String, T.untyped])
        ).returns(Faraday::Response)
      end
      def get(path, params = nil) = connection.get(path, params)

      sig do
        params(
          path: String,
          params: T.nilable(T::Hash[String, T.untyped])
        ).returns(Faraday::Response)
      end
      def post(path, params = nil) = connection.post(path, params)

      private

      sig { returns(Faraday::Connection) }
      attr_reader :connection

      sig { returns(Faraday::Connection) }
      def build_connection
        Faraday.new(url: URL) do |conn|
          conn.headers["Authorization"] = "Bearer #{api_key}"
          conn.request(:json)
          conn.response(:json)
          conn.response(:raise_error)
          conn.response(:logger) unless Rails.env.test?
        end
      end

      sig { returns(T.nilable(String)) }
      def api_key
        Rails.application.credentials.todoist_api_key
      end
    end
  end
end
