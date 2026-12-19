# frozen_string_literal: true

# The firm's settings for a review pack (JarvisReviewSettings): included into each pack so a cut-off reads `setting(:due_soon_days)`
# instead of a constant. The pack's kind is its class name (JarvisReviewPack::CapitalCall → "capital_call"), the same word the catalogue
# and start_review use. Needs @user.
module JarvisReviewPack::Configurable # rubocop:disable Style/ClassAndModuleChildren
  def setting(key) = review_settings[key]

  def review_settings
    @review_settings ||= JarvisReviewSettings.for(@user.entity, self.class.name.demodulize.underscore)
  end

  # Investors, companies or calls named in one line before the rest are counted (the firm's names_per_line)
  def named_limit = setting(:names_per_line)
end
