require "uri"

module Hprb
  class MultipartStream
    BOUNDARY = "hprb-upload-7d1c5e0b9f3a4c28a6e4b2d0f8c6a4e2"
    CONTENT_TYPE = "multipart/form-data; boundary=#{BOUNDARY}"

    attr_reader :total

    def initialize(file, size, name, progress)
      @file = file
      @name = name
      @head = "--#{BOUNDARY}\r\n" \
        "Content-Disposition: form-data; name=\"file\"; " \
        "filename=\"#{URI.encode_uri_component(name)}\"\r\n" \
        "Content-Type: application/octet-stream\r\n\r\n"
      @tail = "\r\n--#{BOUNDARY}--\r\n"
      @file_left = size
      @total = @head.bytesize + size + @tail.bytesize
      @sent = 0
      @progress = progress
      @phase = 0
    end

    def readpartial(length, outbuf = nil)
      chunk = next_chunk(length, outbuf)
      raise(EOFError.new("end of file reached")) if chunk.nil?
      @sent += chunk.bytesize
      @progress.update(@sent, @total)
      # CRuby's IO.copy_stream passes outbuf and ignores the return value.
      # Spinel passes one argument and uses the return value.
      outbuf&.replace(chunk)
      chunk
    end

    private

    def next_chunk(length, outbuf)
      if @phase == 0
        @phase = 1
        return @head
      end
      if @phase == 1
        return file_chunk(length, outbuf) if @file_left > 0
        @phase = 2
        return @tail
      end
      nil
    end

    def file_chunk(length, outbuf)
      size = [length, @file_left].min
      chunk = outbuf ? @file.read(size, outbuf) : @file.read(size)
      raise(Error.new("#{@name} changed during the upload")) if chunk.nil?
      @file_left -= chunk.bytesize
      chunk
    end
  end
end
