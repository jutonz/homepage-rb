module JobFailure
  def self.capture
    yield
    nil
  rescue Minitest::UnexpectedError => failure
    failure.error
  end
end
