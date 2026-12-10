module PaletteHelpers
  def open_palette
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("command-palette")
    send_palette_shortcut
  end

  # Turbo's morph removes the -loaded markers while the controllers stay
  # connected, so wait_for_stimulus never finds them again.
  def reopen_palette_after_refresh
    send_palette_shortcut
  end

  private

  def send_palette_shortcut
    page.send_keys([:meta, "k"])
    expect(page).to have_css("dialog[open][aria-label='Command palette']")
  end
end
