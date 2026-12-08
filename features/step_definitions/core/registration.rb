

Then('the user should have the roles {string}') do |roles|
  
  puts "\n####User roles####\n"
  puts @user.roles.collect(&:name)
  roles.split(",").each do |role|
    expect(@user.has_cached_role?(role.to_sym)).to eq(true)
  end
end
