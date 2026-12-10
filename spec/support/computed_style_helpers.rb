module ComputedStyleHelpers
  def computed_style(element, property)
    element.evaluate_script("getComputedStyle(this)['#{property}']")
  end

  def offset_height(element)
    element.evaluate_script("this.offsetHeight")
  end
end
