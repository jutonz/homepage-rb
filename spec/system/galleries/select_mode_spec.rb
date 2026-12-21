require "rails_helper"

RSpec.describe "Gallery select mode" do
  it "enters select mode when clicking Select", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    login_as(user)

    visit(gallery_path(gallery))

    expect(page).to have_button("Select")
    expect(page).to have_link("Edit")

    click_button("Select")

    expect(page).to have_link("Cancel")
    expect(page).not_to have_link("Edit")
    expect(page).not_to have_button("Select")
    expect(URI.parse(current_url).query).to include("select=true")
  end

  it "selects and deselects an image in select mode", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, :with_real_file, gallery:)
    login_as(user)

    visit(gallery_path(gallery, select: true))

    thumbnail = find("[data-image-id='#{image.id}']")
    expect(thumbnail).not_to match_css(".gallery-image--selected")

    thumbnail.click

    thumbnail = find("[data-image-id='#{image.id}']")
    expect(thumbnail).to match_css(".gallery-image--selected")
    expect(URI.parse(current_url).query).to include(
      "selected_ids%5B%5D=#{image.id}"
    )

    thumbnail.click

    thumbnail = find("[data-image-id='#{image.id}']")
    expect(thumbnail).not_to match_css(".gallery-image--selected")
    expect(URI.parse(current_url).query.to_s).not_to include(
      "selected_ids%5B%5D=#{image.id}"
    )
  end

  it "preserves tag filter and selection after page refresh", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    tag = create(:galleries_tag, gallery:)
    tagged_image = create(:galleries_image, :with_real_file, gallery:)
    untagged_image = create(:galleries_image, :with_real_file, gallery:)
    tagged_image.add_tag(tag)
    login_as(user)

    visit(
      gallery_path(gallery, tag_ids: [tag.id], select: true)
    )

    expect(page).to have_css("[data-image-id='#{tagged_image.id}']")
    expect(page).not_to have_css(
      "[data-image-id='#{untagged_image.id}']"
    )

    find("[data-image-id='#{tagged_image.id}']").click

    expect(find("[data-image-id='#{tagged_image.id}']")).to(
      match_css(".gallery-image--selected")
    )

    page.refresh

    expect(page).to have_css("[data-image-id='#{tagged_image.id}']")
    expect(page).not_to have_css(
      "[data-image-id='#{untagged_image.id}']"
    )
    expect(find("[data-image-id='#{tagged_image.id}']")).to(
      match_css(".gallery-image--selected")
    )
  end

  it "preserves selection when navigating between pages", :js do
    stub_const("GalleriesController::PER_PAGE", 1)
    user = create(:user)
    gallery = create(:gallery, user:)
    image1, image2 = create_pair(:galleries_image, :with_real_file, gallery:)
    login_as(user)

    # images are ordered created_at desc, so image2 is on page 1
    enter_select_mode_on_page_two(gallery_path(gallery))

    expect(page).to have_css("[data-image-id='#{image1.id}']")
    find("[data-image-id='#{image1.id}']").click
    expect(find("[data-image-id='#{image1.id}']")).to(
      match_css(".gallery-image--selected")
    )

    click_on("‹ Prev")

    expect(page).to have_css("[data-image-id='#{image2.id}']")
    expect(URI.parse(current_url).query).to include(
      "selected_ids%5B%5D=#{image1.id}"
    )

    click_on("Next ›")

    expect(find("[data-image-id='#{image1.id}']")).to(
      match_css(".gallery-image--selected")
    )
  end

  it "opens and closes the bulk tag dialog via Cancel and " \
    "ESC", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, :with_real_file, gallery:)
    login_as(user)

    visit(gallery_path(gallery, select: true))

    find("[data-image-id='#{image.id}']").click
    expect(page).to have_no_css("dialog[open]")

    click_button("Add tag")
    expect(page).to have_css("dialog[open]")
    within("dialog[open]") { click_button("Cancel") }
    expect(page).to have_no_css("dialog[open]")

    click_button("Add tag")
    expect(page).to have_css("dialog[open]")
    find("dialog[open]").send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
  end

  it "bulk tags selected images across pages", :js do
    stub_const("GalleriesController::PER_PAGE", 1)
    user = create(:user)
    gallery = create(:gallery, user:)
    nature = create(:galleries_tag, gallery:, name: "nature")
    people = create(:galleries_tag, gallery:, name: "people")
    # images are ordered created_at desc, so image1 is on page 2
    image1, _image2 = create_pair(:galleries_image, :with_real_file, gallery:)
    login_as(user)

    enter_select_mode_on_page_two(gallery_path(gallery))
    find("[data-image-id='#{image1.id}']").click
    expect(find("[data-image-id='#{image1.id}']")).to(
      match_css(".gallery-image--selected")
    )

    click_on("Add tag")
    within(find("dialog[open]")) do
      fill_in("tag_search[query]", with: "nat")
      within("[data-role=tag-search-result]", text: nature.display_name) do
        click_on("Select")
      end
      expect(page).to have_field("tag_search[query]", with: "")
      expect(page).to have_text("Selected tag: #{nature.display_name}")
      click_button("Add tag")
    end

    expect(page).to have_content("Tag added to selected images")
    expect(page).to have_current_path(
      gallery_path(
        gallery,
        select: true,
        selected_ids: [image1.id],
        page: 2
      )
    )
    expect(page).to have_link("Cancel")
    expect(find("[data-image-id='#{image1.id}']")).to(
      match_css(".gallery-image--selected")
    )
    expect(image1.reload.tags).to include(nature)

    click_on("Add tag")
    within(find("dialog[open]")) do
      fill_in("tag_search[query]", with: "peo")
      within("[data-role=tag-search-result]", text: people.display_name) do
        click_on("Select")
      end
      click_button("Add tag")
    end

    expect(page).to have_no_css("dialog[open]")
    click_on("Add tag")
    within(find("dialog[open]")) do
      fill_in("tag_search[query]", with: "peo")
      expect(page).to have_text("people (1)")
    end
  end

  it "cancels select mode and clears selection", :js do
    user = create(:user)
    gallery = create(:gallery, user:)
    image = create(:galleries_image, :with_real_file, gallery:)
    login_as(user)

    visit(gallery_path(gallery, select: true))

    find("[data-image-id='#{image.id}']").click
    expect(find("[data-image-id='#{image.id}']")).to(
      match_css(".gallery-image--selected")
    )

    click_on("Cancel")

    expect(page).to have_link("Edit")
    expect(page).not_to have_link("Cancel")
    query = URI.parse(current_url).query.to_s
    expect(query).not_to include("select")
    expect(query).not_to include("selected_ids")
    expect(find("[data-image-id='#{image.id}']")).not_to(
      match_css(".gallery-image--selected")
    )
  end

  it "preserves page when removing a tag filter in select mode", :js do
    stub_const("GalleriesController::PER_PAGE", 1)
    user = create(:user)
    gallery = create(:gallery, user:)
    tag = create(:galleries_tag, gallery:, name: "nature")
    # images are ordered created_at desc, so image1 is on page 2
    image1, image2 = create_pair(
      :galleries_image,
      :with_real_file,
      gallery:
    )
    create(:galleries_image_tag, image: image1, tag:)
    create(:galleries_image_tag, image: image2, tag:)
    login_as(user)

    enter_select_mode_on_page_two(
      gallery_path(gallery, tag_ids: [tag.id])
    )

    find("[data-image-id='#{image1.id}']").click
    expect(find("[data-image-id='#{image1.id}']")).to(
      match_css(".gallery-image--selected")
    )

    find("[data-role='tag-filter-remove-button']").click
    wait_for_turbo

    expect(page).to have_current_path(
      /page=2/
    )
  end

  it "preserves page when adding a tag filter in select mode", :js do
    stub_const("GalleriesController::PER_PAGE", 1)
    user = create(:user)
    gallery = create(:gallery, user:)
    tag = create(:galleries_tag, gallery:, name: "nature")
    # images are ordered created_at desc, so image1 is on page 2
    image1, _image2 = create_pair(
      :galleries_image,
      :with_real_file,
      gallery:
    )
    login_as(user)

    enter_select_mode_on_page_two(gallery_path(gallery))

    find("[data-image-id='#{image1.id}']").click
    expect(page).to have_css(
      "[data-image-id='#{image1.id}'].gallery-image--selected"
    )

    fill_in("tag_search[query]", with: "nat")
    expect(page).to have_css(
      "[data-role='tag-search-result']",
      text: tag.display_name
    )
    click_link("Add")
    wait_for_turbo

    expect(page).to have_current_path(
      /page=2/
    )
  end

  def enter_select_mode_on_page_two(path)
    visit(path)
    click_on("Next ›")
    wait_for_turbo
    expect(page).to have_button("Select", disabled: false)
    click_button("Select")
    expect(page).to have_link("Cancel")
  end
end
