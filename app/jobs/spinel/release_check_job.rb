# typed: strict

module Spinel
  class ReleaseCheckJob < ApplicationJob
    queue_as :background

    retry_on Faraday::ServerError

    sig { void }
    def perform
      Spinel::ReleaseNotice.open
    end
  end
end
