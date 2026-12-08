module Hprb
  class Error < StandardError
    attr_reader :status

    def initialize(message, status = 1)
      super(message)
      @status = status
    end
  end

  class ValidationError < Error
    attr_reader :messages

    def initialize(messages)
      super(messages.join("\n"))
      @messages = messages
    end
  end

  class UsageError < Error
    def initialize(message)
      super(message, 2)
    end
  end

  class Interrupted < Error
  end

  class NotFound < Error
  end
end
