# Steps for the document viewer's review comments, personal watermark and reading stats
# (openspec/changes/pdf-viewer-enhancements, business-rules.md). Server behaviour is driven with direct
# requests through a Rack::Test session; who is signed in is set with Warden's login_as.

# Direct requests as a given user (nil = not signed in), with JSON in and out
module PdfViewerRequests
  def viewer_request(method, path, user: nil, params: {}, json: true)
    Warden.test_mode!
    session = Rack::Test::Session.new(Rack::MockSession.new(Rails.application, "www.example.com"))
    login_as(user, scope: :user) if user
    env = { "HTTP_ACCEPT" => json ? "application/json" : "text/html" }
    if json && %i[post patch].include?(method)
      env["CONTENT_TYPE"] = "application/json"
      params = params.to_json
    end
    session.custom_request(method.to_s.upcase, path, params, env)
    Warden.test_reset!
    @viewer_response = session.last_response
  end

  # A minimal XFDF of one annotation, as the viewer's exportAnnotations sends it
  def viewer_xfdf(annotation_id, text: "Should be 2%", page: 4, element: "text", title: "u0", in_reply_to: nil, extra: "")
    reply = in_reply_to ? %( inreplyto="#{in_reply_to}") : ""
    %(<?xml version="1.0" encoding="UTF-8" ?><xfdf xmlns="http://ns.adobe.com/xfdf/" xml:space="preserve"><annots>) +
      %(<#{element} page="#{page - 1}" rect="100,100,120,120" name="#{annotation_id}" title="#{title}"#{reply}>) +
      %(<contents>#{ERB::Util.html_escape(text)}</contents>#{extra}</#{element}></annots></xfdf>)
  end

  def viewer_user(name)
    @viewer_users.fetch(name)
  end

  def comments_path_for(document = @lpa)
    "/documents/#{document.id}/document_comments"
  end

  # Saves a comment the way the viewer does
  def post_comment(user_name, annotation_id, **xfdf_opts)
    viewer_request(:post, comments_path_for, user: viewer_user(user_name),
                                             params: { annotation_id:, xfdf: viewer_xfdf(annotation_id, **xfdf_opts) })
  end

  # Reading update the way the reading timer sends it
  def post_reads(reads, user: nil, token: nil, document: @lpa, page_count: 12)
    params = { page_count:, reads: reads.transform_keys(&:to_s) }
    token ? params[:reading_token] = token : params[:document_id] = document.id
    viewer_request(:post, "/document_page_reads", user:, params:, json: false)
  end

  def reading_token_for(share, expires_in: 12.hours)
    DocShareTokenService.new(purpose: "doc_share_reading").generate_token(share.id, expires_in:)
  end
end
World(PdfViewerRequests)

# ---- Shared setup (business-rules.md › Shared setup) -----------------------------------------------

Given("Golden Capital has the 12-page LPA uploaded by Meera, with Arjun and Ravi on staff") do
  @golden = FactoryBot.create(:entity, name: "Golden Capital", entity_type: "Investment Fund", enable_documents: true)
  folder = @golden.root_folder || FactoryBot.create(:folder, entity: @golden, name: "Documents")
  @viewer_users = {}
  { "Meera" => %w[Iyer meera@goldencap.in], "Arjun" => %w[Mehta arjun@goldencap.in], "Ravi" => %w[Kumar ravi@goldencap.in] }.each do |first, (last, email)|
    user = FactoryBot.create(:user, entity: @golden, first_name: first, last_name: last, email:)
    user.add_role(:company_admin)
    @viewer_users[first] = user
  end
  @lpa = FactoryBot.create(:document, name: "LPA – Ledger Showcase Fund", entity: @golden, user: viewer_user("Meera"),
                                      folder:, file: File.new("public/sample_uploads/SignedDoc.pdf"),
                                      download: true, printing: true, orignal: false)
end

Given("Banyan Capital has an employee Kavya") do
  banyan = FactoryBot.create(:entity, name: "Banyan Capital", entity_type: "Investment Fund", enable_documents: true)
  @viewer_users["Kavya"] = FactoryBot.create(:user, entity: banyan, first_name: "Kavya", last_name: "Rao", email: "kavya@banyan.in")
end

Given("Sunrise Family Office has an investor user Priya") do
  sunrise = FactoryBot.create(:entity, name: "Sunrise Family Office", entity_type: "Investor", enable_documents: true)
  @viewer_users["Priya"] = FactoryBot.create(:user, entity: sunrise, first_name: "Priya", last_name: "Shah", email: "priya@sunrise.in")
end

# Anyone signed in can then open it - an outside reader who can see the document
Given("the LPA is public") do
  @lpa.update_columns(public_visibility: true)
end

Given("the LPA was emailed to {string} as a view-only link") do |email|
  @share = DocShare.create!(document: @lpa, email:, email_sent: true)
end

Given("Ravi has moved to Banyan Capital") do
  viewer_user("Ravi").update_columns(entity_id: Entity.find_by!(name: "Banyan Capital").id)
end

Given("the LPA already has {int} comments") do |count|
  rows = Array.new(count) do |i|
    { entity_id: @golden.id, document_id: @lpa.id, user_id: viewer_user("Meera").id, annotation_id: "bulk#{i}",
      page_number: 1, xfdf: viewer_xfdf("bulk#{i}", title: "u#{viewer_user('Meera').id}"), created_at: Time.current, updated_at: Time.current }
  end
  DocumentComment.insert_all(rows)
end

# ---- Review comments -------------------------------------------------------------------------------

When("{word} saves the note {string} on page {int} as annotation {string}") do |name, text, page, annotation_id|
  post_comment(name, annotation_id, text:, page:)
end

When("{word} replies {string} to annotation {string} as annotation {string}") do |name, text, parent, annotation_id|
  post_comment(name, annotation_id, text:, in_reply_to: parent)
end

When("{word} saves a note of {int} characters as annotation {string}") do |name, length, annotation_id|
  post_comment(name, annotation_id, text: "x" * length)
end

When("{word} changes annotation {string} to {string}") do |name, annotation_id, text|
  viewer_request(:patch, "#{comments_path_for}/#{annotation_id}", user: viewer_user(name),
                                                                  params: { xfdf: viewer_xfdf(annotation_id, text:) })
end

When("{word} deletes annotation {string}") do |name, annotation_id|
  viewer_request(:delete, "#{comments_path_for}/#{annotation_id}", user: viewer_user(name))
end

When("{word} loads the LPA's comments") do |name|
  viewer_request(:get, "#{comments_path_for}.json", user: viewer_user(name))
end

When("someone not signed in loads the LPA's comments") do
  viewer_request(:get, "#{comments_path_for}.json")
end

When("{word} sends annotation {string} as the XFDF:") do |name, annotation_id, xfdf|
  viewer_request(:post, comments_path_for, user: viewer_user(name), params: { annotation_id:, xfdf: })
end

When("{word} sends annotation {string} as a {word} element") do |name, annotation_id, element|
  post_comment(name, annotation_id, element:)
end

When("{word} sends annotation {string} claiming to be written by {word}") do |name, annotation_id, other|
  post_comment(name, annotation_id, title: "u#{viewer_user(other).id}")
end

When("{word} sends annotation {string} of {int} KB") do |name, annotation_id, kb|
  post_comment(name, annotation_id, text: "ok", extra: "<trn-custom-data bytes=\"#{'a' * kb.kilobytes}\"/>")
end

When("the comment alerts are sent") do
  DocumentComment.order(:id).each { |comment| DocumentCommentNotificationJob.perform_now(comment.id) }
end

When("annotation {string} is deleted before its alert is sent") do |annotation_id|
  comment = @lpa.document_comments.find_by!(annotation_id:)
  @deleted_comment_id = comment.id
  comment.destroy!
  DocumentCommentNotificationJob.perform_now(@deleted_comment_id)
end

Then("the request is answered with status {int}") do |status|
  expect(@viewer_response.status).to eq(status), "got #{@viewer_response.status}: #{@viewer_response.body.first(300)}"
end

Then("the viewer's answer says {string}") do |message|
  expect(@viewer_response.body).to include(message)
end

Then("the LPA has {int} comment(s)") do |count|
  expect(@lpa.document_comments.count).to eq(count)
end

Then("annotation {string} is stored on page {int} as written by {word}") do |annotation_id, page, name|
  comment = @lpa.document_comments.find_by!(annotation_id:)
  expect(comment.page_number).to eq(page)
  expect(comment.user_id).to eq(viewer_user(name).id)
  expect(comment.xfdf).to include(%(title="u#{viewer_user(name).id}"))
end

Then("annotation {string} says {string}") do |annotation_id, text|
  expect(@lpa.document_comments.find_by!(annotation_id:).xfdf).to include("<contents>#{text}</contents>")
end

Then("annotation {string} is a reply to {string}") do |annotation_id, parent|
  expect(@lpa.document_comments.find_by!(annotation_id:).in_reply_to).to eq(parent)
end

Then("the stored annotation {string} has no rich text") do |annotation_id|
  xfdf = @lpa.document_comments.find_by!(annotation_id:).xfdf
  expect(xfdf).not_to include("contents-richtext")
  expect(xfdf).to include("&lt;img src=x onerror=alert(1)&gt;")
end

Then("the comments answer has annotation {string} by {string}") do |annotation_id, author_name|
  json = JSON.parse(@viewer_response.body)
  comment = json["comments"].find { |c| c["annotation_id"] == annotation_id }
  expect(comment).to be_present
  author_key = comment["xfdf"][/title="(u\d+)"/, 1]
  expect(json["authors"][author_key]).to eq(author_name)
end

Then("{word} has {int} comment alert(s)") do |name, count|
  alerts = Noticed::Notification.where(recipient: viewer_user(name), event: Noticed::Event.where(type: "DocumentCommentNotifier"))
  expect(alerts.count).to eq(count)
end

Then("{word}'s comment alert says {string}") do |name, message|
  alert = Noticed::Notification.where(recipient: viewer_user(name), event: Noticed::Event.where(type: "DocumentCommentNotifier")).last
  expect(alert.message).to eq(message)
  expect(alert.url).to eq("/documents/#{@lpa.id}")
end

Then("no comment alert email is sent") do
  expect(ActionMailer::Base.deliveries.map(&:subject).grep(/comment/i)).to be_empty
end

# ---- Viewer page (what the server renders for the viewer) ------------------------------------------

When("{word} opens the LPA page") do |name|
  log_in(viewer_user(name))
  visit document_path(@lpa)
end

When("the link reader opens the LPA") do
  visit view_doc_shares_path(token: DocShareTokenService.new.generate_token(@share.id))
end

When("{word} opens the LPA through the link") do |name|
  log_in(viewer_user(name))
  visit view_doc_shares_path(token: DocShareTokenService.new.generate_token(@share.id))
end

Then("the viewer is set up as fund-side for {word}") do |name|
  viewer = find("#pdf_viewer")
  expect(viewer["data-pdf-fund-side-value"]).to eq("true")
  expect(viewer["data-pdf-comments-url-value"]).to eq(comments_path_for)
  expect(viewer["data-pdf-author-key-value"]).to eq("u#{viewer_user(name).id}")
end

Then("the viewer is set up as an outside reader") do
  viewer = find("#pdf_viewer")
  expect(viewer["data-pdf-fund-side-value"]).to eq("false")
  expect(viewer["data-pdf-comments-url-value"]).to be_nil
end

Then("the watermark names {string}") do |identity|
  expect(find("#viewer_watermark", visible: false).value).to eq(identity)
end

Then("the reading notice says {string}") do |text|
  expect(find("#viewer_reading_notice")).to have_text(text)
end

Then("there is no reading notice") do
  expect(page).to have_no_css("#viewer_reading_notice")
end

Then("the viewer sends reading time with a reading token") do
  viewer = find("#pdf_viewer")
  token = viewer["data-pdf-reading-token-value"]
  expect(DocShareTokenService.new(purpose: "doc_share_reading").verify_token(token)).to eq(@share.id)
  expect(viewer["data-pdf-reading-document-id-value"]).to be_nil
end

Then("the page has no Viewed By tab") do
  expect(page).to have_no_css("a[href='#viewed-by-tab']")
end

# ---- Reading stats -------------------------------------------------------------------------------

When("{word} reads for {string}") do |name, reads|
  post_reads(parse_reads(reads), user: viewer_user(name))
end

When("{word} reads for {string} with a page count of {int}") do |name, reads, page_count|
  post_reads(parse_reads(reads), user: viewer_user(name), page_count:)
end

When("the link reader reads for {string}") do |reads|
  post_reads(parse_reads(reads), token: reading_token_for(@share))
end

When("{word} sends a reading update with a link token for the LPA and the document id of {string}") do |_name, _other|
  @factsheet = FactoryBot.create(:document, name: "Fund Factsheet", entity: @golden, user: viewer_user("Meera"),
                                            folder: @lpa.folder, file: File.new("public/sample_uploads/SignedDoc.pdf"))
  post_reads({ "1" => 30 }, token: reading_token_for(@share), document: @factsheet)
end

When("the link reader reads for {string} with a token issued {int} hours ago") do |reads, hours|
  token = travel_to(hours.hours.ago) { reading_token_for(@share) }
  post_reads(parse_reads(reads), token:)
end

When("someone sends a reading update with the token {string}") do |token|
  post_reads({ "1" => 30 }, token:)
end

Given("{word} has read the LPA for {string}") do |name, reads|
  parse_reads(reads).each do |page, seconds|
    DocumentPageRead.create!(document: @lpa, entity: @golden, reader_key: "u#{viewer_user(name).id}", user_id: viewer_user(name).id,
                             page_number: page.to_i, seconds:, page_count: 12, last_read_at: Time.zone.parse("29/11/2026 16:24"))
  end
end

Given("the link reader has read the LPA for {string}") do |reads|
  parse_reads(reads).each do |page, seconds|
    DocumentPageRead.create!(document: @lpa, entity: @golden, reader_key: "s#{@share.id}", doc_share_id: @share.id,
                             page_number: page.to_i, seconds:, page_count: 12, last_read_at: Time.zone.parse("29/11/2026 17:43"))
  end
end

# Opens as documents#show counts them (the existing viewed_bies record)
Given("{word} has opened the LPA {int} times") do |name, count|
  ViewedBy.create!(owner: @lpa, user: viewer_user(name), entity_id: @golden.id, count:)
end

Given("the link reader has opened the LPA {int} times") do |count|
  @share.update_columns(view_count: count, viewed_at: Time.zone.parse("29/11/2026 17:00"))
end

Given("{int} other readers have read page 1 of the LPA") do |count|
  count.times do |i|
    reader = FactoryBot.create(:user, entity: @golden, first_name: "Reader#{i}", last_name: "Test")
    DocumentPageRead.create!(document: @lpa, entity: @golden, reader_key: "u#{reader.id}", user_id: reader.id,
                             page_number: 1, seconds: 30, page_count: 12, last_read_at: Time.zone.parse("28/11/2026 10:00") + i.minutes)
  end
end

Then("{word}'s reading of page {int} totals {int} seconds") do |name, page, seconds|
  key = "u#{viewer_user(name).id}"
  row = DocumentPageRead.find_by(document_id: @lpa.id, reader_key: key, page_number: page)
  expect(row&.seconds).to eq(seconds)
end

Then("{word} has no reading of page(s) {string}") do |name, pages|
  key = "u#{viewer_user(name).id}"
  rows = DocumentPageRead.where(document_id: @lpa.id, reader_key: key, page_number: pages.split(",").map(&:to_i))
  expect(rows).to be_empty
end

Then("the LPA has no reading records") do
  expect(DocumentPageRead.where(document_id: @lpa.id)).to be_empty
end

Then("the link reader's reading of page {int} totals {int} seconds") do |page, seconds|
  expect(DocumentPageRead.find_by(document_id: @lpa.id, reader_key: "s#{@share.id}", page_number: page)&.seconds).to eq(seconds)
end

Then("the Fund Factsheet has no reading records") do
  expect(DocumentPageRead.where(document_id: @factsheet.id)).to be_empty
end

When("{word} opens the LPA's reading activity") do |name|
  viewer_request(:get, "/document_page_reads?document_id=#{@lpa.id}", user: viewer_user(name), json: false)
  @activity = Nokogiri::HTML(@viewer_response.body)
end

When("{word} opens the reading activity page {int}") do |name, page_number|
  viewer_request(:get, "/document_page_reads?document_id=#{@lpa.id}&page=#{page_number}", user: viewer_user(name), json: false)
  @activity = Nokogiri::HTML(@viewer_response.body)
end

When("{word} opens {word}'s pages") do |name, reader|
  viewer_request(:get, "/document_page_reads/pages?document_id=#{@lpa.id}&reader_key=u#{viewer_user(reader).id}", user: viewer_user(name), json: false)
  @pages = Nokogiri::HTML(@viewer_response.body)
end

Then("the reading activity row for {string} shows {string}") do |reader, cells|
  row = @activity.css("#reading_activity_table tbody tr").find { |tr| tr.css("td").first&.text&.strip == reader }
  expect(row).to be_present, "no row for #{reader}: #{@activity.css('#reading_activity_table').text.squish}"
  text = row.css("td").map { |td| td.text.squish }.join(" | ")
  cells.split(" | ").each { |cell| expect(text).to include(cell) }
end

Then("the reading activity lists {int} readers, the first read on {string}") do |count, first_time|
  rows = @activity.css("#reading_activity_table tbody tr[id^='reading_']:not([id$='_pages'])")
  expect(rows.size).to eq(count)
  expect(rows.first.text).to include(first_time)
end

Then("the pages list shows {string}") do |entries|
  text = @pages.text.squish
  entries.split(" | ").each { |entry| expect(text).to include(entry) }
end

Then("the reading activity says {string}") do |message|
  expect(@activity.text).to include(message)
end

When("the LPA is deleted") do
  @lpa_id = @lpa.id
  @lpa.destroy!
end

Then("the deleted LPA has no reading records or comments") do
  expect(DocumentPageRead.where(document_id: @lpa_id)).to be_empty
  expect(DocumentComment.where(document_id: @lpa_id)).to be_empty
end

When("the link is deleted") do
  @share.destroy!
end

# "6=60,7=10" → { "6" => 60, "7" => 10 }; values may be any text the browser could send
def parse_reads(text)
  text.split(",").to_h { |pair| pair.split("=", 2).map(&:strip) }
end
