module FocusHelpers
  def focused_row_text(role)
    page.evaluate_script(
      "document.activeElement.closest('[data-role=#{role}]')" \
        "?.textContent ?? ''"
    ).squish
  end
end
