class DocSharesController < ApplicationController
  before_action :authenticate_user!, except: %i[view]
  before_action :set_doc_share, only: %i[show edit update destroy]
  after_action :verify_authorized, except: %i[index view]
  after_action :verify_policy_scoped, only: %i[index]

  def index
    @doc_shares = policy_scope(DocShare)
  end

  def show; end

  def view
    token = params[:token]
    doc_share_id = DocShareTokenService.new.verify_token(token)

    unless doc_share_id
      Rails.logger.warn("DocShare: Invalid or expired token received: #{token}")
      return render_link_not_valid
    end

    @doc_share = DocShare.find_by(id: doc_share_id)

    # The share, or the document it opens, has since been deleted: the link will never work again
    unless @doc_share&.document
      Rails.logger.warn("DocShare: DocShare record or its document not found for ID: #{doc_share_id}")
      return render_link_not_valid
    end

    ActiveRecord::Base.connected_to(role: :writing) do
      # Increment view count and update viewed_at
      @doc_share.increment!(:view_count)
      @doc_share.update(viewed_at: Time.current) if @doc_share.viewed_at.blank?
    end

    @document = @doc_share.document
    render '/documents/show', locals: { document: @doc_share.document }
  rescue StandardError => e
    Rails.logger.error("DocShare: Unhandled exception in view action: #{e.message}")
    Rails.logger.error(e.backtrace.join("\n"))
    # Our error, not a bad link: do not tell the reader the link has expired
    render_link_refused(heading: "This document could not be opened", what_to_do: "Please try the link again in a few minutes.",
                        hint: "If it still does not open, contact the person who shared it with you.",
                        icon: "ti-file-alert", status: :not_found)
  end
  # rubocop:enable Rails/SkipsModelValidations

  # The same page whether the link is expired, altered, or its share or document was deleted, so it does not reveal which
  def render_link_not_valid
    render_link_refused(what_to_do: "Please ask the person who shared it for a new link.", status: :not_found)
  end

  def new
    # Every link here passes document_id; without it the page raised NoMethodError on nil (500) - 400 instead
    params.require(:document_id)
    @doc_share = DocShare.new(document_id: params[:document_id])
    authorize @doc_share
  end

  def edit; end

  def create
    emails_input = params[:doc_share][:email].to_s
    emails = emails_input.split(',').map(&:strip).reject(&:empty?)

    common_params = doc_share_base_params
    successful_shares = []
    failed_shares = []

    emails.each do |email|
      doc_share_attributes = common_params.merge(email: email)
      @doc_share = DocShare.new(doc_share_attributes)
      authorize @doc_share

      if DocShareCreationService.wtf?(doc_share: @doc_share).success?
        successful_shares << @doc_share
      else
        failed_shares << @doc_share
      end
    end

    respond_to do |format|
      if failed_shares.empty? && !successful_shares.empty?
        format.html { redirect_to document_url(@doc_share.document_id), notice: "Doc shares were successfully created." }
        format.json { render json: { message: "Doc shares were successfully created.", successful_shares: successful_shares.map(&:id) }, status: :created }
      elsif successful_shares.empty? && !failed_shares.empty?
        # All failed
        @doc_share = failed_shares.first # Use the first failed share for error rendering
        format.html { render :new, status: :unprocessable_entity }
        format.json { render json: { message: "Failed to create doc shares.", errors: failed_shares.map { |ds| { email: ds.email, errors: ds.errors.full_messages } } }, status: :unprocessable_entity }
      else # Partial success
        format.html { redirect_to document_url(@doc_share.document_id), notice: "Some doc shares were created, but others failed." }
        format.json { render json: { message: "Some doc shares were created, but others failed.", successful_shares: successful_shares.map(&:id), failed_shares: failed_shares.map { |ds| { email: ds.email, errors: ds.errors.full_messages } } }, status: :multi_status }
      end
    end
  end

  def update
    respond_to do |format|
      if @doc_share.update(doc_share_params)
        format.html { redirect_to @doc_share, notice: "Doc share was successfully updated." }
        format.json { render :show, status: :ok, location: @doc_share }
      else
        format.html { render :edit, status: :unprocessable_entity }
        format.json { render json: @doc_share.errors, status: :unprocessable_entity }
      end
    end
  end

  def destroy
    @doc_share.destroy
    respond_to do |format|
      format.html { redirect_to document_url(@doc_share.document_id), notice: "Doc share was successfully destroyed." }
      format.json { head :no_content }
    end
  end

  private

  def set_doc_share
    @doc_share = DocShare.find(params[:id])
    authorize @doc_share
  end

  def doc_share_params
    # This method is now deprecated for `create` action, use doc_share_base_params instead
    params.require(:doc_share).permit(:email, :email_sent, :viewed_at, :view_count, :document_id)
  end

  def doc_share_base_params
    params.require(:doc_share).permit(:email_sent, :viewed_at, :view_count, :document_id)
  end
end
