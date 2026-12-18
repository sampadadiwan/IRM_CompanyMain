# frozen_string_literal: true

# Steps of features/ai/jarvis/jarvis_chart_reveal.feature. The panel marks the chart card with data-jarvis-revealed = how many points are
# drawn. The sitting's lookup step is in jarvis_stage_panel_steps.rb; the typed question steps are the panel's own (jarvis_console_panel_steps.rb).

Given("the browser prefers reduced motion") { jarvis_playwright { |pw| pw.emulate_media(reducedMotion: "reduce") } }

Given("Speak answers is off") do
  find("#{JARVIS_PANEL} .ios-toggle__label", text: "Speak answers").click
  expect(find("#{JARVIS_PANEL} [data-jarvis-target='speak']", visible: :all)).not_to be_checked
end

Then("the chart shows {int} of {int} points") do |shown, total|
  expect(jarvis_panel).to have_css("[data-jarvis-chart][data-jarvis-revealed='#{shown}']", wait: 8)
  expect(JSON.parse(find("#{JARVIS_PANEL} [data-jarvis-chart]")["data-jarvis-reveal"]).size).to eq(total)
end

Then("the chart shows {int} of {int} points within {int} seconds") do |shown, _total, seconds|
  expect(jarvis_panel).to have_css("[data-jarvis-chart][data-jarvis-revealed='#{shown}']", wait: seconds + 3)
end
