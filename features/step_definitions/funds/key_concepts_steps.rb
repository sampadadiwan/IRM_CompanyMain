# The Key concepts popups (features/funds/key_concepts.feature, and the evergreen one in features/funds/evergreen/gp_screens.feature)
Then('no key concepts popup is open') do
  expect(page).to have_css("[id^='key_concepts_btn_']")
  expect(page).to have_no_css(".key-concepts.show")
end

When('I open the key concepts of {string}') do |deck|
  find("#key_concepts_btn_#{deck}").click
  expect(page).to have_css("#key_concepts_#{deck}.show")
end

# Slide by slide: its title, its ideas, and that every ⓘ on it opens with its own words. The last Next is Got it, which closes
Then('I can read these key concepts of {string} to the end:') do |deck, table|
  table.raw.each_with_index do |(title, ideas), i|
    last = i == table.raw.size - 1
    within("#key_concepts_#{deck} .carousel-item.active:not(.carousel-item-start)", text: title) do
      ideas.split(", ").each { |idea| expect(page).to have_text(idea) }
      tips = all("[data-bs-toggle='tooltip']", minimum: 1)
      unready = tips.reject { |tip| page.evaluate_script("!!bootstrap.Tooltip.getInstance(arguments[0])", tip) }
      expect(unready).to be_empty
    end
    first("#key_concepts_#{deck} .carousel-item.active [data-bs-toggle='tooltip']").tap do |tip|
      tip.hover
      expect(page).to have_css(".tooltip", text: tip["aria-label"])
      find("#key_concepts_#{deck}_label").hover
    end
    within("#key_concepts_#{deck}") { click_button(last ? "Got it" : "Next") }
  end
  expect(page).to have_no_css("#key_concepts_#{deck}", visible: :visible)
end

Then('the key concepts of {string} start at {string}') do |deck, title|
  expect(page).to have_css("#key_concepts_#{deck} .carousel-item.active h4", text: title)
  expect(page).to have_css("#key_concepts_#{deck} button[data-key-concepts-target='previous']:disabled")
end
