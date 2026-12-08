  Given('I am at the approvals page') do
    visit(approvals_url)
  end

  When('I create a new approval {string}') do |arg1|
    @approval = FactoryBot.build(:approval)
    key_values(@approval, arg1)

    click_on("New Approval")
    fill_in('approval_title', with: @approval.title)
    fill_in('approval_due_date', with: @approval.due_date)
    find('trix-editor').click.set(@approval.agreements_reference.body.to_plain_text)
    click_on("Save")
  end

  When('I create a new approval {string} for the fund') do |arg1|
    @approval = FactoryBot.build(:approval)
    key_values(@approval, arg1)

    visit(fund_path(@fund))
    click_on("Actions")
    click_on("Fund Approval")
    fill_in('approval_title', with: @approval.title)
    fill_in('approval_due_date', with: @approval.due_date)
    find('trix-editor').click.set(@approval.agreements_reference.body.to_plain_text)
    click_on("Save")
  end

  Then('an approval should be created') do
    db_approval = Approval.last
    expect(db_approval.title).to eq(@approval.title)
    expect(db_approval.due_date).to eq(@approval.due_date)
    expect(db_approval.agreements_reference.body.to_plain_text).to eq(@approval.agreements_reference.body.to_plain_text)

    @approval = db_approval
  end

  Then('I should see the approval details on the details page') do
    # find(".show_details_link").click
    expect(page).to have_content(@approval.title)
    expect(page).to have_content(I18n.l(@approval.due_date))
    expect(page).to have_content(@approval.agreements_reference.body.to_plain_text)
    within("#approval_#{@approval.id}") do
        within(".approved_count") do
            expect(page).to have_content(@approval.approved_count)
        end
        within(".pending_count") do
            expect(page).to have_content(@approval.pending_count)
        end
        within(".rejected_count") do
            expect(page).to have_content(@approval.rejected_count)
        end
    end
  end

  Then('I should see the approval in all approvals page') do
    visit(approvals_url)
    expect(page).to have_content(@approval.title)
    expect(page).to have_content(I18n.l(@approval.due_date))
    # expect(page).to have_content(@approval.agreements_reference)
    within("#approval_#{@approval.id}") do
        within(".responses_count") do
          @approval&.response_status&.split(',')&.each do |status|
            expect(page).to have_content(status + " : " + @approval.approval_responses.where(status: status).count.to_s)
          end
        end
    end
  end


  When('I edit the approval {string}') do |arg1|
    key_values(@approval, arg1)
    @approval.due_date = @approval.due_date + 1.week
    visit(edit_approval_url(@approval))

    fill_in('approval_title', with: @approval.title)
    fill_in('approval_due_date', with: @approval.due_date)
    find('trix-editor').click.set(@approval.agreements_reference.body.to_plain_text)
    click_on("Save")
  end


  Given('there is an approval {string} for the entity') do |args|
    @approval = FactoryBot.create(:approval, entity: @user.entity)
    key_values(@approval, args)
    @approval.save
    puts "\n####Approval####\n"
    puts @approval.to_json
  end

  Given('the investors are added to the approval') do
    @user.entity.investors.each do |inv|
        ar = AccessRight.create!( owner: @approval, access_type: "Approval",
                                 access_to_investor_id: inv.id, entity: @user.entity)


        puts "\n####Granted Access####\n"
        puts ar.to_json
    end
  end

  When('I visit the approval details page') do
    visit(approval_url(@approval))
  end


  Then('the approval responses are generated with status {string}') do |string|
    # Was sleep(2): retry until the responses are there; fails only where the old check failed
    eventually do
      @approval.reload
      expect(@approval.approval_responses.pending.count).to be > 0
      expect(@approval.approval_responses.pending.count).to eq(@approval.pending_investors.count)
    end
  end

  When('the approval is approved') do
    visit(approval_url(@approval))
    click_on("Approve")
    click_on("Proceed")
    # Was sleep(1): retry the check until the approve request has committed
    eventually do
      @approval.reload
      expect(@approval.approved).to eq(true)
    end
  end


  When('the approval is approved internally') do
    @approval.approved = true
    expect(ApprovalApprove.wtf?(approval: @approval).success?).to eq(true)
  end

  Then('the investor gets the approval notification') do
    # No sleep(2): each address below waits for its own mail before opening it
    puts "\n#### Emails ###\n"
    puts @approval.pending_investors.collect(&:emails).flatten

    @approval.pending_investors.collect(&:emails).flatten.each do |email|
        # open_email returns nil when the mail has not arrived; a missing mail failed before too
        eventually { expect(emails_sent_to(email)).not_to be_empty }
        open_email(email)
        @custom_notification ||= nil
        if @custom_notification.present?
          puts "current_email = to: #{current_email.to}, subj: #{current_email.subject}, body: #{@custom_notification.body}"
          expect(current_email.subject).to have_content @custom_notification.subject
          expect(current_email.body).to have_content @custom_notification.body
        else
          puts "current_email = to: #{current_email.to}, subj: #{current_email.subject}"
          expect(current_email.subject).to have_content "Approval required: #{@approval.title}"
        end
    end

    clear_emails
  end

  Then('the investor gets the approval custom notification') do
    puts "\n#### Emails ###\n"
    puts @approval.pending_investors.collect(&:emails).flatten

    @approval.pending_investors.collect(&:emails).flatten.each do |email|
        open_email(email)

        @custom_notification.should_not be_nil
        puts "current_email = to: #{current_email.to}, subj: #{current_email.subject}, body: #{@custom_notification.body}"
        expect(current_email.subject).to have_content @custom_notification.subject
        expect(current_email.body).to have_content @custom_notification.body

        if @approval.response_enabled_email

          statuses = @approval.response_status.split(',') - ["Pending"]
          statuses.each do |status|
            expect(current_email.body).to have_content status
          end
        else
          expect(current_email.body).not_to have_content "You may respond by clicking on any one of the below links or login to view the detailed approval and respond thereafter"
        end

        if @approval.enable_approval_show_kycs
          expect(current_email.body).to have_content "KYCs in this approval"
        else
          expect(current_email.body).not_to have_content "KYCs in this approval"
        end
    end

    clear_emails
  end


  Then('I should see my approval response') do
    @approval.approval_responses.pending.each do |response|
      within("#approval_response_#{response.id}") do
        # expect(page).to have_content(response.investor.investor_name)
        expect(page).to have_content(response.status)
      end
    end

  end

  Then('when the approval response is accepted') do
    # An answer must be one of the approval's offered options (ApprovalResponse#status_is_offered_option)
    @approval.approval_responses.update(status: "Approved")
  end

  Then('the investor gets the accepted notification') do
    puts "\n#### Emails ###\n"

    @approval.approval_responses.each do |approval_response|
        investor = approval_response.investor
        investor.emails.each do |email|
          open_email(email)
          puts "current_email = to: #{current_email.to}, subj: #{current_email.subject}"
          expect(current_email.subject).to eq "#{approval_response.status} for #{approval_response.approval.title}"
        end
    end

    clear_emails
  end

  When('the Send Reminder button on approval is clicked') do
    visit(approval_url(@approval))
    click_on("Send Reminder")
    # No sleeps: click_on waits for the modal's Proceed, and the expect waits for the flash
    click_on("Proceed")
    expect(page).to have_content("Successfully sent reminder")
  end

  Then('the approval response is {string}') do |arg|
    # Was sleep(1): retry until the response's status has landed
    eventually do
      @approval.reload
      @approval_response = @approval.approval_responses.first
      expect(@approval_response.status).to eq(arg)
    end
  end


Then('the approval response user is correctly captured') do
  expect(@approval_response.response_user_id).to eq(@approval_response.investor.investor_accesses.approved.first.user_id)
end


  Then('the approved count of the approval is {string}') do |arg|
    expect(@approval.approved_count).to eq(arg.to_i)
  end

  Then('the rejected count of the approval is {string}') do |arg|
    expect(@approval.rejected_count).to eq(arg.to_i)
  end


When('I select {string} for the approval response') do |response|
  select(response, from: "approval_response_status")
  click_on("Submit")
end

Given('there is a custom notification in place for the approval with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(entity: @approval.entity, subject:, body: Faker::Lorem.paragraphs.join(". "), whatsapp: Faker::Lorem.sentences.join(". "), owner: @approval, email_method:)
end

# is_erb defaults to false, so this exercises CustomNotification#render_safe_body via ApprovalMailer::PLACEHOLDERS
Given('there is a custom notification with placeholders in place for the approval with subject {string} with email_method {string}') do |subject, email_method|
  @custom_notification = CustomNotification.create!(
    entity: @approval.entity,
    subject:,
    body: "Hello {{user_full_name}}, regarding {{approval_title}}. Unsupported placeholder: {{not_a_real_placeholder}}.",
    whatsapp: Faker::Lorem.sentences.join(". "),
    owner: @approval,
    email_method:
  )
end

Then('the investor gets the approval custom notification with placeholders substituted') do
  @custom_notification.should_not be_nil

  @approval.pending_investors.collect(&:emails).flatten.each do |email|
    open_email(email)

    # Known placeholder resolved to the real value, and the literal token is gone
    expect(current_email.body).to have_content(@approval.title)
    expect(current_email.body).not_to have_content("{{approval_title}}")

    # Unknown placeholder is left as-is rather than silently dropped or evaluated
    expect(current_email.body).to have_content("{{not_a_real_placeholder}}")
  end

  clear_emails
end

# The HTML Trix stores for a pasted image: the default file name + size caption, which recipients
# used to see under the image, next to an image whose caption the user typed
Given('there is a custom notification with pasted images in place for the approval with subject {string} with email_method {string}') do |subject, email_method|
  image = lambda do |caption|
    %(<figure data-trix-attachment="{}" data-trix-content-type="image/png" class="attachment attachment--preview attachment--png"><img src="https://example.com/logo.png" width="200" height="80">#{caption}</figure>)
  end
  @custom_notification = CustomNotification.create!(
    entity: @approval.entity,
    subject:,
    body: "<div>Our logo #{image.call('<figcaption class="attachment__caption"><span class="attachment__name">fund_logo.png</span> <span class="attachment__size">16.46 KB</span></figcaption>')}" \
          "#{image.call('<figcaption class="attachment__caption attachment__caption--edited">Our new office</figcaption>')}</div>",
    whatsapp: Faker::Lorem.sentences.join(". "),
    owner: @approval,
    email_method:
  )
end

Then('the investor gets the approval custom notification without the image file names') do
  @custom_notification.should_not be_nil

  @approval.pending_investors.collect(&:emails).flatten.each do |email|
    open_email(email)

    expect(current_email.body).to have_content("Our logo")
    expect(current_email.body).not_to have_content("fund_logo.png")
    expect(current_email.body).not_to have_content("16.46 KB")
    # A caption the user typed is theirs and is still sent
    expect(current_email.body).to have_content("Our new office")
  end

  clear_emails
end

# The HTML Trix stores for an image resized and aligned in the editor (notification_image_controller.js):
# width/height on the <img>, "align" in the attachment JSON. The second image was never aligned.
Given('there is a custom notification with an aligned image in place for the approval with subject {string} with email_method {string}') do |subject, email_method|
  image = lambda do |attachment|
    %(<figure data-trix-attachment="#{CGI.escapeHTML(attachment.to_json)}" data-trix-content-type="image/png" class="attachment attachment--preview attachment--png">) +
      %(<img src="https://example.com/#{attachment[:filename]}" width="#{attachment[:width]}" height="#{attachment[:height]}"></figure>)
  end
  @custom_notification = CustomNotification.create!(
    entity: @approval.entity,
    subject:,
    body: "<div>Our logo #{image.call(contentType: 'image/png', filename: 'logo.png', width: 300, height: 120, originalWidth: 600, originalHeight: 240, align: 'center')}" \
          "#{image.call(contentType: 'image/png', filename: 'office.png', width: 200, height: 80)}</div>",
    whatsapp: Faker::Lorem.sentences.join(". "),
    owner: @approval,
    email_method:
  )
end

Then('the investor gets the approval custom notification with the image centred') do
  @approval.pending_investors.collect(&:emails).flatten.each do |email|
    open_email(email)
    html = current_email.body

    # Each image is a plain block holding a borderless <img> at the size set in the editor - no <figure>,
    # which some clients (Yahoo) show inline, with the text after it alongside the image
    expect(html).not_to include("<figure")
    expect(html).to match(%r{<div align="center" style="margin: 8px 0; text-align: center;"><img src="[^"]*logo\.png" width="300" height="120" alt="" style="border: 0;[^"]*"></div>})
    # The image never aligned is a block too, without an alignment
    expect(html).to match(/<div style="margin: 8px 0;"><img src="[^"]*office\.png" width="200" height="80"/)
    expect(html.scan("align=").size).to eq(1)
  end

  clear_emails
end

When('I add an image to the body of the custom notification') do
  visit(edit_custom_notification_path(@custom_notification))
  click_on("Classic Form")
  # Stands in for a paste: the same attachment a pasted image becomes, without the upload
  page.execute_script(<<~JS)
    const element = document.querySelector("trix-editor.custom-notification-body")
    element.editor.setSelectedRange(element.editor.getDocument().getLength() - 1)
    element.editor.insertAttachment(new Trix.Attachment({
      contentType: "image/png", filename: "logo.png", filesize: 1024, width: 600, height: 240,
      url: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII="
    }))
  JS
end

# A real mouse drag of the handle on the selected image's bottom-right corner, by however far takes the
# image from its current width to the one given (or past the limit, for "as wide as it goes")
When('I select the image and drag its resize handle to make it {int}px wide') do |width|
  find("trix-editor.custom-notification-body figure.attachment--preview").click
  expect(page).to have_css("trix-editor.custom-notification-body .notification-image-resize--se")
  # The handle is placed once the image is laid out: wait for it to sit on the image's corner
  on_corner = <<~JS
    (() => {
      const editor = document.querySelector("trix-editor.custom-notification-body")
      const handle = editor.querySelector(".notification-image-resize--se").getBoundingClientRect()
      const image = editor.querySelector("figure.attachment--preview img").getBoundingClientRect()
      return Math.abs(handle.left + handle.width / 2 - image.right) < 2 && Math.abs(handle.top + handle.height / 2 - image.bottom) < 2
    })()
  JS
  Timeout.timeout(5) { sleep(0.1) until page.evaluate_script(on_corner) }
  page.driver.with_playwright_page do |pw|
    # The mouse only reaches what is on screen, and the image can run past the window's bottom
    pw.locator(".notification-image-resize--se").scroll_into_view_if_needed
    start = pw.locator(".notification-image-resize--se").bounding_box
    current = page.evaluate_script(%(document.querySelector("trix-editor.custom-notification-body figure.attachment--preview img").getBoundingClientRect().width))
    x = start["x"] + (start["width"] / 2)
    y = start["y"] + (start["height"] / 2)
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + ((width - current) / 2), y, steps: 3)
    pw.mouse.move(x + (width - current), y, steps: 3)
    pw.mouse.up
  end
end

When('I select the image and choose {string} in its toolbar') do |label|
  find("trix-editor.custom-notification-body figure.attachment--preview").click
  within("trix-editor.custom-notification-body .attachment__toolbar") { click_button(label) }
end

Then('the body to be saved has the image {int}px wide and aligned {string}') do |width, align|
  image = page.evaluate_script(<<~JS)
    (() => {
      const body = document.querySelector("trix-editor.custom-notification-body").inputElement.value
      const figure = new DOMParser().parseFromString(body, "text/html").querySelector("figure")
      const img = figure.querySelector("img")
      return { attachment: JSON.parse(figure.dataset.trixAttachment), width: img.getAttribute("width"), height: img.getAttribute("height") }
    })()
  JS

  expect(image["width"]).to eq(width.to_s)
  expect(image["height"]).to eq((width * 240 / 600).to_s) # aspect ratio of the 600 x 240 image kept
  expect(image["attachment"]["align"]).to eq(align == "none" ? nil : align)
end

Then('the image is shown centred in the editor') do
  offset = page.evaluate_script(<<~JS)
    (() => {
      const editor = document.querySelector("trix-editor.custom-notification-body")
      const figure = editor.querySelector("figure.attachment--preview").getBoundingClientRect()
      const box = editor.getBoundingClientRect()
      return Math.abs((figure.left + figure.right) / 2 - (box.left + box.right) / 2)
    })()
  JS

  expect(offset).to be < 5
end

Then('I should see the approval response details for each response') do
  @approval.approval_responses.each do |response|
    within("#approval_response_#{response.id}") do
      click_on("Show")
    end

    expect(page).to have_content(@approval.to_s)
    expect(page).to have_content(response.investor.investor_name)
    expect(page).to have_content(response.status)

    visit(approval_path(@approval))

  end
end

When('I select {string} in the approval notification email') do |status|
  investor = @approval.approval_responses.last.investor
  email = investor.emails.last
  open_email(email)
  puts "clicking #{status} in current_email = to: #{current_email.to}, subj: #{current_email.subject}"
  current_email.click_link status
  # The link only opens the confirm card; the answer is saved by its button
  click_on "Confirm #{status}"
  ap @approval.approval_responses.last
end

# A mail scanner: fetches the emailed link (GET) and never presses Confirm
When('the {string} link in the approval notification email is only opened') do |status|
  open_email(@approval.approval_responses.last.investor.emails.last)
  current_email.click_link status
end

# The emailed link, with its status swapped for one the approval does not offer
When('I open the approval notification email link with the status changed to {string}') do |status|
  open_email(@approval.approval_responses.last.investor.emails.last)
  link = current_email.all("a").map { |a| a[:href] }.find { |href| href.include?("email_response") }
  uri = URI.parse(link)
  query = Rack::Utils.parse_query(uri.query).merge("status" => status)
  visit "#{uri.path}?#{query.to_query}"
end

When('the approval due date passes') do
  @approval.update_column(:due_date, Time.zone.yesterday)
end

Then('the approval response page says {string}') do |text|
  expect(page).to have_content(text)
end

Then('the approval response is still {string}') do |status|
  expect(@approval.approval_responses.first.reload.status).to eq(status)
end

When('the approval reminder is sent internally') do
  expect(ApprovalReminder.wtf?(approval: @approval).success?).to eq(true)
end

When('the first investor approves and the second investor rejects') do
  investors = @approval.approval_responses.map(&:investor)
  @approval.approval_responses.where(investor: investors.first).update(status: "Approved")
  @approval.approval_responses.where(investor: investors.last).update(status: "Rejected")
end

Given('there is a locked approval {string} for the entity') do |args|
  @approval = FactoryBot.create(:approval, entity: @user.entity, locked: true)
  key_values(@approval, args)
  @approval.save!
end

Then('user {string} have {string} access to the approval') do |truefalse, accesses|
  accesses.split(",").each do |access|
    puts "Checking approval policy #{access}? for #{@user.email} — expected #{truefalse}"
    expect(Pundit.policy(@user, @approval).send("#{access}?").to_s).to eq(truefalse)
  end
end

Then('the approval should have the right access rights') do
  if @approval.owner_type == "Fund"
    expect(@approval.owner.access_rights.count).to eq(@approval.access_rights.count)
    @approval.owner.access_rights.each do |ar|
      puts "Checking Access Right: #{ar}"
      expect(@approval.access_rights.where(access_to_investor_id: ar.access_to_investor_id).count).to eq(1)
    end
  else
    puts "No owner access rights copied"
    expect(@approval.access_rights.count).to eq(0)
  end
end

Then('the approval should have the right approval responses created') do
  if @approval.owner
    @approval.approval_responses.each do |approval_response|
      # The approval response should be created for the right owner
      puts "Checking Approval Response Owner: #{approval_response.owner}"
      expect(@approval.owner.approval_for(approval_response.investor_id).include?(approval_response.owner)).to eq(true)
    end
  else
    @approval.approval_responses.each do |approval_response|
      expect(approval_response.owner).to eq(nil)
    end
  end
end
