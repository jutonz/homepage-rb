module PaletteHelpers
  def open_palette
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("command-palette")
    send_palette_shortcut
  end

  def palette_field
    find_field("Search Issues and Projects")
  end

  def action_labels
    page.all("[data-palette-action]").map { it["data-palette-action"] }
  end

  def open_link_mode
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("command-palette")
    find("#issue_links").click_button("Add link")
    expect(page).to have_css(
      "dialog[open] [data-command-palette-target=linkChip]"
    )
  end

  def link_through_palette(search, result, type: nil)
    open_link_mode
    select(type, from: "Link type") if type
    palette_field.fill_in(with: search)
    find("[data-role=palette-result]", text: result).click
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
