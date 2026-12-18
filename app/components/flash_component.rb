# typed: strict

class FlashComponent < ApplicationComponent
  DISMISS_DELAY_MS = 5000

  erb_template <<~ERB
    <%= tag.div(
      @message,
      class: classes,
      data: {
        role: "flash",
        flash_type: @type,
        controller: "flash",
        flash_delay_value: DISMISS_DELAY_MS
      }
    ) %>
  ERB

  sig { params(message: String, type: T.any(String, Symbol)).void }
  def initialize(message:, type:)
    @message = message
    @type = type
  end

  private

  sig { returns(String) }
  def classes
    base_classes =
      "border-4 rounded-sm px-4 py-3 shadow-md md:min-w-[300px]"
    "#{base_classes} #{color_classes}"
  end

  sig { returns(String) }
  def color_classes
    case @type.to_sym
    when :success
      "border-emerald-500 bg-emerald-50 dark:bg-emerald-950"
    when :error, :alert
      "border-rose-500 bg-rose-50 dark:bg-rose-950"
    when :warning
      "border-amber-500 bg-amber-50 dark:bg-amber-950"
    else
      "border-sky-500 bg-sky-50 dark:bg-sky-950"
    end
  end
end
