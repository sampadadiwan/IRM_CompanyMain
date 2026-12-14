# Controller for editing and toggling AI report sections.
class AiReportSectionsController < ApplicationController
  # C3-6 - every action loads its report through the policy scope (see set_report_and_section)
  before_action :set_report_and_section

  # Update section content and mark reviewed.
  #
  # @return [void]
  def update
    authorize @section

    # Handle content from contenteditable
    if params[:ai_report_section][:content].present?
      # Save to the appropriate column based on which version is currently displayed
      if @section.show_web_search_version?
        @section.content_html_with_web = params[:ai_report_section][:content]
        @section.updated_at_web_included = Time.current
      else
        @section.content_html = params[:ai_report_section][:content]
        @section.updated_at_document_only = Time.current
      end
    end

    @section.reviewed = true

    if @section.save
      redirect_to ai_portfolio_report_path(@report, section_id: @section.id), success: 'Section saved and marked as reviewed.'
    else
      redirect_to ai_portfolio_report_path(@report, section_id: @section.id), alert: 'Failed to save section.'
    end
  end

  # Toggle web search content for a section.
  #
  # @return [void]
  def toggle_web_search
    authorize @section

    # Get the desired state from params (if provided) or toggle
    desired_state = if params[:enable_web_search].present?
                      [true, 'true'].include?(params[:enable_web_search])
                    else
                      !@section.web_search_enabled
                    end

    # Only update flag if state is changing
    if @section.web_search_enabled != desired_state
      @section.web_search_enabled = desired_state

      # Only update timestamps when switching to a version that has content
      # This prevents the checkbox from appearing checked when no web content exists
      if @section.web_search_enabled && @section.content_html_with_web.present?
        @section.updated_at_web_included = Time.current
      elsif !@section.web_search_enabled && @section.content_html.present?
        @section.updated_at_document_only = Time.current
      end

      @section.save!
    end

    # Get content from cache or DB based on desired state
    session_id = session.id.to_s

    content_to_return = if desired_state
                          SectionContentCache.get_web_content(@section.id, session_id) ||
                            @section.content_html_with_web
                        else
                          SectionContentCache.get_document_content(@section.id, session_id) ||
                            @section.content_html
                        end

    render json: {
      success: true,
      web_search_enabled: @section.web_search_enabled,
      # C3-7 - the cached copy never went through before_save, so sanitize on the way out
      content: AiReportHtml.sanitize(content_to_return),
      has_web_content: @section.content_html_with_web.present?,
      message: @section.web_search_enabled ? 'Web search enabled' : 'Web search disabled'
    }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :internal_server_error
  end

  # Append content to a section with attribution.
  #
  # @return [void]
  def add_content
    authorize @section

    content_to_add = params[:content]

    # Add attribution with HTML formatting
    attributed_content = "#{content_to_add}<p><em>-- Added from AI at #{Time.current.strftime('%H:%M')} --</em></p>"

    # Append to section content (preserve HTML)
    current_content = @section.content_html || ""
    @section.content_html = current_content + attributed_content

    @section.save!

    # C3-7 - already sanitized by before_save; sanitized again as every JSON content response is
    render json: { success: true, content: AiReportHtml.sanitize(@section.content_html) }
  end

  # Toggle reviewed flag for a section.
  #
  # @return [void]
  def toggle_reviewed
    authorize @section

    @section.reviewed = !@section.reviewed
    @section.save!

    render json: {
      success: true,
      reviewed: @section.reviewed,
      message: @section.reviewed ? 'Section included in report' : 'Section excluded from report'
    }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # Generate a chart preview from a prompt.
  #
  # @return [void]
  def generate_chart_preview
    authorize @section
    user_prompt = params[:prompt]

    # Only this report's own documents, in a private directory removed when the block ends
    chart_config = AiReportDocuments.with_local_copy(@report) do |documents_dir|
      # Use ChartSectionGenerator which has document context
      generator = ChartSectionGenerator.new(report: @report, section: @section, documents_dir: documents_dir)

      # Get document paths and convert them to context
      document_paths = generator.find_csv_documents
      temp_csv_paths = generator.get_or_create_converted_files(document_paths)

      # Now pass documents to the chart service (inside the block, while the files still exist)
      chart_service = PortfolioChartAgentService.new(csv_paths: temp_csv_paths, skip_cleanup: true)
      chart_service.generate_chart!(prompt: user_prompt)
    end

    render json: { success: true, chart_config: chart_config }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # Insert a generated chart into a section.
  #
  # @return [void]
  def insert_chart
    authorize @section

    chart_config = params[:chart_config]
    user_prompt = params[:prompt]

    Rails.logger.info "Chart title: #{chart_config['title'] || 'N/A'}"
    # Create AgentChart record
    # The chart belongs to the portfolio company's firm, not to whichever firm the analyst is in
    chart = AgentChart.create!(
      entity_id: @report.portfolio_company.entity_id,
      owner: @report,
      prompt: user_prompt,
      spec: chart_config,
      status: 'ready',
      title: chart_config['title'] || chart_config[:title] || "Chart #{(@section.agent_chart_ids&.size || 0) + 1}: #{ChartSectionGenerator.new(report: @report, section: @section).extract_title(user_prompt)}"
    )

    # Add chart to section
    @section.add_chart(chart)

    render json: { success: true, chart_id: chart.id, title: chart.title, prompt: chart.prompt }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # Remove a chart from a section.
  #
  # @return [void]
  def remove_chart
    authorize @section
    chart_id = params[:chart_id].to_i

    # Remove from section's agent_chart_ids
    if @section.agent_chart_ids&.include?(chart_id)
      @section.agent_chart_ids.delete(chart_id)

      # Also remove the chart HTML from content using Nokogiri
      if @section.content_html.present?
        doc = Nokogiri::HTML.fragment(@section.content_html)
        doc.css("[data-chart-id='#{chart_id}']").remove
        @section.content_html = doc.to_html
      end

      # Also remove from content_html_with_web if it exists
      if @section.content_html_with_web.present?
        doc = Nokogiri::HTML.fragment(@section.content_html_with_web)
        doc.css("[data-chart-id='#{chart_id}']").remove
        @section.content_html_with_web = doc.to_html
      end

      @section.save!
    end

    render json: { success: true }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # Regenerate a section's content using the agent.
  #
  # @return [void]
  def regenerate
    authorize @section

    user_prompt = params[:prompt]
    current_content = params[:current_content]
    section_type = params[:section_type]
    web_search_enabled = [true, 'true'].include?(params[:web_search_enabled])

    Rails.logger.info "=== Regenerate Request ==="
    Rails.logger.info "Section: #{section_type}"
    Rails.logger.info "Web search: #{web_search_enabled}"

    begin
      # Every branch below reads documents: give it a private copy of this report's own folder
      # (never a shared folder another firm's job may have filled), removed when the block ends
      generation_failed = false
      refined_content = AiReportDocuments.with_local_copy(@report) do |documents_dir|
        if section_type == "Custom Charts"
          # Charts logic (unchanged)
          generator = ChartSectionGenerator.new(report: @report, section: @section, documents_dir: documents_dir)

          if user_prompt.present?
            new_chart_html = generator.add_chart_from_prompt(user_prompt: user_prompt)
            refined_content = current_content + new_chart_html
          else
            @section.update(agent_chart_ids: [])
            refined_content = generator.generate_charts_html
          end

          @section.update(content_html: refined_content)

        else
          # Text sections - the agent of the portfolio company's firm, not of the analyst's firm
          agent = SupportAgent.find_or_create_by!(
            agent_type: 'PortfolioReportAgent',
            entity_id: @report.portfolio_company.entity_id
          ) do |a|
            a.name = 'Portfolio Report Generator'
            a.enabled = true
          end

          action = user_prompt.present? ? 'refine' : 'generate'

          result = PortfolioReportAgent.call(
            support_agent_id: agent.id,
            target: @section,
            action: action,
            document_folder_path: documents_dir,
            current_content: current_content,
            user_prompt: user_prompt,
            web_search_enabled: web_search_enabled
          )

          if result.success?
            refined_content = result[:generated_content]
            # NOTE: Saving is handled by PortfolioReportAgent.save_section step
            # Reload section to get updated timestamps
            @section.reload

            # Cache the content for quick toggling within session
            session_id = session.id.to_s
            if web_search_enabled
              SectionContentCache.store(@section.id, session_id, web_content: refined_content)
            else
              SectionContentCache.store(@section.id, session_id, document_content: refined_content)
            end

            Rails.logger.info "? Generated #{section_type} (web_search: #{web_search_enabled})"
          else
            Rails.logger.error "? Failed #{section_type}"
            # Leave the block without content; the error is rendered once the copy is cleaned up
            generation_failed = true
            next
          end
        end

        # The block's value is the content to return
        refined_content
      end

      # The agent could not generate this section: same response as before
      if generation_failed
        render json: { success: false, error: "Generation failed" }, status: :unprocessable_entity
        return
      end

      # C3-7 - AI / chart output and the client's current_content are sanitized before returning
      render json: {
        success: true,
        content: AiReportHtml.sanitize(refined_content)
      }
    rescue StandardError => e
      Rails.logger.error "Error: #{e.message}"
      render json: { success: false, error: e.message }, status: :unprocessable_entity
    end
  end
  # rubocop:enable Metrics/MethodLength

  private

  # The report and section every action works on.
  #
  # @return [void]
  def set_report_and_section
    # C3-6 - only reports of the user's firms are found; another tenant's id is RecordNotFound (denied)
    @report = policy_scope(AiPortfolioReport).find(params[:ai_portfolio_report_id])
    # The section must belong to that report
    @section = @report.ai_report_sections.find(params[:id])
  end
end
