module Hprb
  class UploadProgress
    STEPS = 10

    def initialize(io, name)
      @io = io
      @name = name
      @shown = -1
    end

    def update(sent, total)
      step = sent * STEPS / total
      while @shown < step
        @shown += 1
        show(total * @shown / STEPS, total)
        @io.print("\n") if @shown == STEPS
      end
    end

    def interrupt
      @io.print("\n") if @shown >= 0 && @shown < STEPS
    end

    private

    def show(bytes, total)
      @io.print("\rUploading #{@name}: #{@shown * 10}% " \
        "(#{megabytes(bytes)} / #{megabytes(total)} MB)")
    end

    def megabytes(bytes)
      format("%.1f", bytes / 1_048_576.0)
    end
  end
end
