Given('a decorated address of {string}') do |value|
  @address_source = OpenStruct.new(address: value)
  @address_decorator = TemplateDecorator.decorate(@address_source)
end

Then('its address_format_address is {string}') do |expected|
  expect(@address_decorator.address_format_address).to eq(expected)
end

Then('the stored address is still {string}') do |expected|
  expect(@address_source.address).to eq(expected)
end
