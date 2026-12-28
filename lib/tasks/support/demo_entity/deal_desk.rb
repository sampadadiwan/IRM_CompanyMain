class DemoEntity
  # Two deals with every part of the deal investor panel filled in: details, steps, tasks, notes, documents and contacts.
  #   Meridian co-investment — closed, every step complete (Fund II owns the company, see DemoEntity#open_fund_two)
  #   Project Monsoon        — open, five investors at different stages, one of them silent and one declined
  #
  # What is INPUT and what is WORKED OUT:
  #   input — amounts, which steps are done, notes, documents, dates
  #   app   — each investor's own steps, the tasks of every step it reaches, the step it is on, its board card, health score,
  #           next task, and the last interaction date (from the notes and finished tasks)
  class DealDesk
    # Step, days allowed after the step before, tasks the app creates when an investor reaches it (no commas in a title)
    STEPS = [
      ["Teaser Sent", 5, ["Send the teaser", "Confirm the right contact"]],
      ["NDA Signed", 10, ["Send the NDA", "Chase the signed NDA"]],
      ["Management Meeting", 15, ["Fix a date with the founders", "Share the management presentation"]],
      ["Term Sheet", 15, ["Send the draft term sheet", "Agree the board seat and vetoes"]],
      ["Due Diligence", 25, ["Open the data room", "Answer the diligence questions"]],
      ["Investment Committee Approval", 10, ["Send the final investment note", "Get the approval in writing"]],
      ["Transaction Documents", 15, ["Circulate the shareholders' agreement", "Collect the signature pages"]],
      ["Closing", 10, ["Confirm the money has arrived", "Send the share certificates"]]
    ].freeze

    # Files that exist in public/sample_uploads: [document name, file, tag]
    NDA = ["Signed NDA", "Mutual-Confidentiality-Agreement.docx", "NDA"].freeze
    TERM_SHEET = ["Term Sheet", "SPA.docx", "Term Sheet"].freeze
    QUESTIONS = ["Diligence Questions and Answers", "CRISIL Report.xlsx", "Diligence"].freeze
    AGREEMENT = ["Signed Share Purchase Agreement", "SignedDoc.pdf", "Agreement"].freeze
    DATA_ROOM = [["Information Memorandum", "Offer_1_SPA.pdf", "IM"], ["Financial Model", "CashFlow.xlsx", "Model"],
                 ["NDA Template", "Mutual-Confidentiality-Agreement.docx", "NDA"]].freeze

    # crores: primary, secondary. done: steps completed. late: days its steps run behind the deal's plan (it joined later).
    # next_due: when the next task falls due, in days from today. notes: days ago => what was said
    MONSOON = {
      "Bharat Pension Trust" => {
        status: "Active", crores: [15, 2], done: 4, late: 0, next_due: 6, tier: "Lead", source: "Existing LP", tags: "anchor",
        advisors: ["Peepal Advisory", "Deodar Legal"], documents: [NDA, TERM_SHEET, QUESTIONS],
        remarks: "Leading the round. Wants a board seat and quarterly reports.",
        notes: { 48 => "Intro call. They like cold chain and know two of the customers.", 21 => "Met the founders at the Bhiwandi site. Asked for unit costs per pallet.",
                 3 => "Term sheet agreed. Diligence has started, about 40 questions so far." }
      },
      "Silverline Fund of Funds" => {
        status: "Pending", crores: [10, 0], done: 2, late: 34, next_due: 2, tier: "Co-investor", source: "Warm introduction", tags: "co-invest",
        advisors: ["Peepal Advisory", "In-house legal"], documents: [NDA],
        remarks: "Will follow a lead investor. Cannot commit before its own annual meeting.",
        notes: { 16 => "First call. Sent the teaser and the NDA.", 5 => "NDA signed. Wants to meet the founders this week." }
      },
      "Ganga Endowment Fund" => {
        status: "Active", crores: [6, 0], done: 1, late: 25, next_due: -20, tier: "Co-investor", source: "Conference", tags: "at-risk", quiet_days: 24,
        advisors: ["Peepal Advisory", "None appointed"], documents: [["Teaser", "Offer_1_SPA.pdf", "Teaser"]],
        remarks: "Keen at first, then silent. Two emails not answered.",
        notes: { 38 => "Met at the food logistics summit. Asked for the teaser.", 24 => "Sent the NDA. They said a week for their lawyers." }
      },
      "Iyer Family Office" => {
        status: "Active", crores: [5, 1], done: 6, late: 0, next_due: 4, tier: "Co-investor", source: "Existing LP", tags: "fast-mover",
        advisors: ["Peepal Advisory", "Tamarind Law"], documents: [NDA, TERM_SHEET, QUESTIONS, ["Investment Committee Approval", "SignedDoc.pdf", "Approval"]],
        remarks: "Quick to decide. Ready to sign with the lead investor.",
        notes: { 45 => "Call with the family's investment head. Happy with the valuation.", 12 => "Diligence finished, no open points.",
                 2 => "Their committee approved. Lawyers are marking up the shareholders' agreement." }
      },
      "Vridhi Insurance Co Ltd" => {
        status: "Declined", crores: [8, 0], done: 3, late: 0, tier: "Co-investor", source: "Existing LP", tags: "revisit",
        advisors: ["Peepal Advisory", "In-house legal"], documents: [NDA],
        decline: ["Valuation too high", "Would look again at a pre-money about a fifth lower. Worth a call in the next round."],
        remarks: "Liked the company, not the price.",
        notes: { 40 => "Call with the alternatives team. Interested.", 9 => "They passed: the price is above what their committee allows." }
      }
    }.freeze

    # notes here: days before the closing => what was said
    MERIDIAN = {
      "Bharat Pension Trust" => {
        status: "Complete", crores: [2, 0], done: STEPS.size, tier: "Lead", source: "Existing LP", tags: "co-invest",
        advisors: ["None appointed", "Deodar Legal"], documents: [NDA, TERM_SHEET, QUESTIONS, AGREEMENT], remarks: "Invested next to Fund II on the same terms.",
        notes: { 70 => "Offered the co-investment. They asked for the technical review.", 0 => "Money received and share certificates sent." }
      },
      "Iyer Family Office" => {
        status: "Complete", crores: [1.5, 0], done: STEPS.size, tier: "Co-investor", source: "Existing LP", tags: "co-invest",
        advisors: ["None appointed", "Tamarind Law"], documents: [NDA, TERM_SHEET, AGREEMENT], remarks: "First direct investment with us.",
        notes: { 60 => "Walked them through the product demo.", 0 => "Money received. Asked to see the next deal early." }
      }
    }.freeze

    # plan: Setup's :deals — amounts, and for each investor only what differs from the stories above (nil: this investor is not on the deal)
    # investors: the builder's lookup, Indian name => Investor. meridian_bought_on: the day Fund II bought the company
    def initialize(entity:, market:, investors:, maker:, lead:, meridian_bought_on:, today:, say:, plan: Setup::STANDARD[:deals])
      @entity = entity
      @market = market
      @investors = investors
      @maker = maker
      @lead = lead
      @meridian_bought_on = meridian_bought_on
      @today = today
      @say = say
      @plan = plan
      @monsoon_stories = MONSOON.merge(plan[:monsoon]) { |_, story, changes| changes && story.merge(changes) }.compact
      @meridian_stories = MERIDIAN.merge(plan[:meridian]) { |_, story, changes| changes && story.merge(changes) }.compact
    end

    def run
      # The closed deal first: the app makes the newest deal the firm's active one
      length = STEPS.sum { |_, days, _| days }
      @meridian = open_deal("#{@market.local('Meridian Robotics Pvt Ltd')} — co-investment with Fund II", crores: @plan[:meridian_crores], start: @meridian_bought_on - length.days,
                                                                                                          finish: @meridian_bought_on, tags: "deep tech, co-invest")
      fill(@meridian, @meridian_stories, story_end: @meridian_bought_on, pre_money: 60)
      @meridian.update!(status: "Closed")

      @monsoon = open_deal("Project Monsoon — cold chain platform", crores: @plan[:monsoon_crores], start: @today - 60.days, finish: @today + 45.days, tags: "logistics, growth")
      fill(@monsoon, @monsoon_stories, story_end: @today, pre_money: @plan[:monsoon_pre_money])
      @say.call("  2 deals, #{deal_investors.count} deal investors with steps, tasks, notes and documents")
      self
    end

    # [what, ok?], read back from the records
    def checks
      rows = deal_investors.includes(:deal, :investor, :deal_activities).to_a
      next_tasks = DealInvestorNextTasks.new(rows)
      silent = who { |story| story[:quiet_days] }
      # Somebody who declined has no next task, whatever date the usual story gave them
      soon = who { |story| story[:next_due]&.between?(0, 7) && story[:status] != "Declined" }
      declined = who { |story| story[:decline] }
      [["every deal investor has all its details", rows.all? { |row| details_filled?(row) }],
       ["every deal investor has steps, tasks, notes, documents and a contact", rows.all? { |row| panel_filled?(row) }],
       ["every deal investor is on the step its story says", rows.all? { |row| on_step?(row) }],
       ["the last interaction is the last note", rows.all? { |row| row.last_interaction_date == row.inv_notes.maximum(:on) }],
       ["#{soon.size} with a task due in the next days", soon.all? { |row| next_tasks.for(row)&.due_date&.between?(@today, @today + 7.days) }],
       ["#{silent.size} gone silent with an overdue task", silent.all? { |row| row.stagnant? && next_tasks.for(row)&.overdue_days.to_i.positive? }],
       ["#{declined.size} declined, with a reason", declined.all? { |row| row.declined? && row.decline_reason.present? && row.decline_comment.present? }],
       ["the closed deal is fully raised and complete", raised(@meridian) == @meridian.amount_cents && @meridian.deal_investors.all? { |row| row.health_score == 100 }]]
    end

    def deals = [@meridian, @monsoon]

    private

    def deal_investors = DealInvestor.where(deal: deals)
    def crores(number) = (number * @market.unit_cents).round
    def raised(deal) = deal.deal_investors.sum(:primary_amount_cents)
    def on_monsoon(name) = @monsoon.deal_investors.find_by!(investor: @investors.fetch(@market.local(name)))

    # Monsoon's investors whose story fits
    def who = @monsoon_stories.select { |_, story| yield(story) }.keys.map { |name| on_monsoon(name) }

    def open_deal(name, crores:, start:, finish:, tags:)
      # "Complete" is not in the standard list of investor statuses. The step templates below replace the standard ones
      deal = Deal.new(entity: @entity, name:, amount_cents: crores(crores), currency: @market.currency, units: @market.entity_units, status: "Open", start_date: start,
                      end_date: finish, tags:, deal_investor_status: [*DealInvestor::STATUS, "Complete"], skip_templates: true)
      result = CreateDeal.call(deal:, current_user: @maker)
      raise "Deal #{name}: #{deal.errors.full_messages.to_sentence.presence || result[:errors]}" unless result.success?

      STEPS.each.with_index(1) do |(title, days, tasks), sequence|
        DealActivity.create!(deal:, entity: @entity, status: "Template", title:, days:, sequence:, tasks_csv: tasks.join(", "))
      end
      # The board has one column per step
      deal.kanban_board.sync_columns_from_deal_activities
      DATA_ROOM.each { |document| attach(deal, document, folder: deal.deal_documents_folder) }
      deal
    end

    def fill(deal, stories, story_end:, pre_money:)
      stories.each { |name, story| add_investor(deal, @investors.fetch(@market.local(name)), story, story_end:, pre_money:) }
    end

    def add_investor(deal, investor, story, story_end:, pre_money:)
      primary, secondary = story[:crores].map { |number| crores(number) }
      company_advisor, investor_advisor = story[:advisors].map { |name| @market.local(name) }
      row = DealInvestor.new(entity: @entity, deal:, investor:, status: "Pending", primary_amount_cents: primary, secondary_investment_cents: secondary,
                             fee_cents: (primary * 0.01).round, pre_money_valuation_cents: crores(pre_money), tier: story[:tier], source: story[:source],
                             tags: story[:tags], deal_lead: @lead.full_name, company_advisor:, investor_advisor:, notes: @market.local(story[:remarks]),
                             created_by_user_id: @maker.id)
      save!(DealInvestorCreate, row)

      # The app has made its steps by now. One that joined later runs behind the deal's plan
      row.deal_activities.reload.each { |step| step.update_columns(by_date: step.by_date + story[:late].to_i.days) }
      complete_steps(row, story[:done])
      write_notes(row, story[:notes], story_end)
      story[:documents].each { |document| attach(row, document) }
      settle_tasks(row.reload, story)
      close_story(row, story)
    end

    # As the "Complete" choice on a step does: the investor moves on and the next step's tasks are created
    def complete_steps(row, count)
      row.deal_activities.reload.first(count).each do |step|
        result = CompleteDealActivity.call(deal_activity: DealActivity.find(step.id), params: { status: "Complete" }, user_id: @maker.id)
        raise "#{row.investor_name}, #{step.title}: #{step.errors.full_messages.to_sentence}" unless result.success?
      end
    end

    def write_notes(row, notes, story_end)
      contact = row.investor.investor_accesses.first
      notes.each do |days_ago, text|
        Note.create!(entity: @entity, user: @lead, owner: row, details: @market.local(text), on: story_end - days_ago.days, touch_point: contact, tags: "demo")
      end
    end

    # Tasks of finished steps are done, on the step's date or the last contact if that was earlier. The rest fall due as the story says
    def settle_tasks(row, story)
      last_contact = row.inv_notes.maximum(:on)
      finished = row.deal_activities.select(&:Complete?).flat_map { |step| step.tasks_csv.split(", ").map { |title| [title, [step.by_date, last_contact].min] } }.to_h
      due = story[:next_due]
      row.tasks.order(:id).each do |task|
        done_on = finished[task.display_details]
        # Nothing is left to chase once an investor has declined
        done_on ||= last_contact if story[:status] == DealInvestor::DECLINED
        if done_on
          task.update!(completed: true, due_date: done_on, category: "IR", send_notification_flag: false)
          # The app stamps today; the work was done then
          task.update_columns(completed_on: done_on)
        else
          task.update!(due_date: @today + due.days, assigned_to: @lead, category: "IR", send_notification_flag: false)
          due += 5
        end
      end
    end

    # The final status, then the dates: every edit above counted as an interaction today
    def close_story(row, story)
      reason, comment = story[:decline]
      row.assign_attributes(status: story[:status], decline_reason: reason, decline_comment: comment && @market.local(comment))
      save!(DealInvestorUpdate, row)
      row.recompute_last_interaction_date!
      row.update_columns(updated_at: story[:quiet_days].days.ago) if story[:quiet_days]
    end

    def attach(owner, (name, file, tag), folder: nil)
      Document.create!(entity: @entity, owner:, user: @maker, name:, tag_list: tag, orignal: true, send_email: false, folder: folder || owner.document_folder,
                       file: Rails.public_path.join('sample_uploads', file).open)
    end

    def save!(service, row)
      result = service.call(deal_investor: row)
      raise "Deal investor #{row.investor_name}: #{result[:errors].presence || row.errors.full_messages.to_sentence}" unless result.success?
    end

    # ---------- Reading back ----------

    def story_of(row)
      stories = row.deal_id == @monsoon.id ? @monsoon_stories : @meridian_stories
      stories.find { |name, _| @market.local(name) == row.investor_name }.last
    end

    def details_filled?(row)
      %i[tier deal_lead source tags company_advisor investor_advisor notes].all? { |field| row.public_send(field).present? } &&
        [row.primary_amount_cents, row.fee_cents, row.pre_money_valuation_cents].all?(&:positive?)
    end

    def panel_filled?(row)
      row.deal_activities.size == STEPS.size && row.tasks.exists? && row.inv_notes.exists? && row.documents.exists? && row.investor.investor_accesses.exists?
    end

    # The app's own pointer: the first step not finished, or the last one when all are
    def on_step?(row)
      done = story_of(row)[:done]
      row.deal_activities.count(&:Complete?) == done && row.deal_activity&.title == STEPS[[done, STEPS.size - 1].min].first
    end
  end
end
