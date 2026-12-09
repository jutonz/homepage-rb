require_relative "../support/harness"

RSpec.describe Hprb::MultipartStream do
  def framing(name)
    boundary = described_class::BOUNDARY
    head = "--#{boundary}\r\nContent-Disposition: form-data; name=\"file\"; " \
      "filename=\"#{name}\"\r\nContent-Type: application/octet-stream" \
      "\r\n\r\n"
    [head, "\r\n--#{boundary}--\r\n"]
  end

  def drain(stream, length)
    chunks = []
    loop { chunks << stream.readpartial(length).dup }
  rescue EOFError
    chunks
  end

  def open_stream(path, size, name, progress, &block)
    File.open(path, "rb") do |file|
      block.call(described_class.new(file, size, name, progress))
    end
  end

  it "frames the file as one multipart part with a fixed boundary" do
    Harness.with_file("a.bin", "0123456789") do |path|
      progress = Harness::ProgressLog.new([])

      body = open_stream(path, 10, "a.bin", progress) do |stream|
        [stream.total, drain(stream, 4).join]
      end

      head, tail = framing("a.bin")
      expect(body).to eq(
        [head.bytesize + 10 + tail.bytesize, head + "0123456789" + tail]
      )
      expect(described_class::BOUNDARY.size).to be >= 40
      expect(described_class::CONTENT_TYPE).to eq(
        "multipart/form-data; boundary=#{described_class::BOUNDARY}"
      )
    end
  end

  it "percent-encodes every byte of the name outside the unreserved set" do
    Harness.with_file("a.bin", "x") do |path|
      name = "a \"b\" 100%\\\r\nÄ✓.png"
      silent = Harness::ProgressLog.new([])

      body = open_stream(path, 1, name, silent) do |stream|
        drain(stream, 4096).join
      end

      expect(body).to include(
        "filename=\"a%20%22b%22%20100%25%5C%0D%0A%C3%84%E2%9C%93.png\""
      )
    end
  end

  it "hands out the head, then chunks of at most the length, then the tail" do
    Harness.with_file("a.bin", "0123456789") do |path|
      silent = Harness::ProgressLog.new([])
      chunks = open_stream(path, 10, "a.bin", silent) do |stream|
        drain(stream, 4)
      end

      head, tail = framing("a.bin")
      expect(chunks).to eq([head, "0123", "4567", "89", tail])
    end
  end

  it "reports the bytes sent and the total after each chunk" do
    Harness.with_file("a.bin", "0123456789") do |path|
      progress = Harness::ProgressLog.new([])

      total = open_stream(path, 10, "a.bin", progress) do |stream|
        drain(stream, 4)
        stream.total
      end

      head, _tail = framing("a.bin")
      expect(progress.calls).to eq([
        [head.bytesize, total], [head.bytesize + 4, total],
        [head.bytesize + 8, total], [head.bytesize + 10, total],
        [total, total]
      ])
    end
  end

  it "raises EOFError once the tail is out, and again on the next call" do
    Harness.with_file("a.bin", "") do |path|
      updates = Harness::ProgressLog.new([])
      outcome = open_stream(path, 0, "a.bin", updates) do |stream|
        head = stream.readpartial(4096)
        tail = stream.readpartial(4096)
        errors = 2.times.map do
          stream.readpartial(4096)
        rescue EOFError => error
          error.class
        end
        [head.bytesize > 0, tail.bytesize > 0, errors]
      end

      expect(outcome).to eq([true, true, [EOFError, EOFError]])
    end
  end

  it "reads into the caller's buffer and returns the same bytes" do
    Harness.with_file("a.bin", "0123456789") do |path|
      File.open(path, "rb") do |file|
        log = Harness::ReadLog.new(file, [])
        silent = Harness::ProgressLog.new([])
        stream = described_class.new(log, 10, "a.bin", silent)
        buffer = +""

        stream.readpartial(4096, buffer)
        head = buffer.dup
        returned = stream.readpartial(4, buffer)

        expect([head, returned, buffer, log.calls]).to eq(
          [framing("a.bin").first, "0123", "0123", [[4, 1]]]
        )
      end
    end
  end

  it "reads with one argument when it gets no buffer" do
    Harness.with_file("a.bin", "0123456789") do |path|
      File.open(path, "rb") do |file|
        log = Harness::ReadLog.new(file, [])
        silent = Harness::ProgressLog.new([])
        stream = described_class.new(log, 10, "a.bin", silent)

        stream.readpartial(4096)
        stream.readpartial(4)

        expect(log.calls).to eq([[4, 0]])
      end
    end
  end

  it "never sends more file bytes than the size it announced" do
    Harness.with_file("a.bin", "0123456789ABCDEF") do |path|
      silent = Harness::ProgressLog.new([])
      body = open_stream(path, 10, "a.bin", silent) do |stream|
        [stream.total, drain(stream, 4).join]
      end

      head, tail = framing("a.bin")
      expect(body).to eq(
        [head.bytesize + 10 + tail.bytesize, head + "0123456789" + tail]
      )
    end
  end

  it "raises when the file ends before the announced size" do
    Harness.with_file("a.bin", "01234") do |path|
      updates = Harness::ProgressLog.new([])
      outcome = open_stream(path, 10, "a.bin", updates) do |stream|
        stream.readpartial(4096)
        got = [stream.readpartial(4), stream.readpartial(4)]
        begin
          stream.readpartial(4)
        rescue Hprb::Error => error
          [got, error.class, error.message]
        end
      end

      expect(outcome).to eq(
        [["0123", "4"], Hprb::Error, "a.bin changed during the upload"]
      )
    end
  end
end
