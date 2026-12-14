class SecondarySaleDocGenerator
  include CurrencyHelper
  include DocumentGeneratorBase

  attr_accessor :working_dir

  def initialize(secondary_sale, template, _start_date, _end_date, user_id)
    @template_name = template.name
    template.file.download do |tempfile|
      template_path = tempfile.path

      create_working_dir(secondary_sale)
      generate(secondary_sale, template, template_path)
      generated_document_name = "#{template.name} #{secondary_sale.name}"
      upload(template, secondary_sale, nil, nil, nil, generated_document_name, user_id: user_id, name_pattern: false)
    ensure
      cleanup
    end
  end

  private

  def working_dir_path(secondary_sale)
    "tmp/secondary_sale_spa_generator/#{rand(1_000_000)}/#{secondary_sale.id}"
  end

  # template_path sample at "public/sample_uploads/Purchase-Agreement-1.odt"
  def generate(secondary_sale, template_document, template_path)
    template = Sablon.template(File.expand_path(template_path))

    context = {}
    context.store  :effective_date, Time.zone.today.strftime("%d %B %Y")
    context.store  :secondary_sale, TemplateDecorator.decorate(secondary_sale)
    context.store  :entity, secondary_sale.secondary_sale.entity

    context.store  :allocations, TemplateDecorator.decorate(secondary_sale.allocations)
    TemplateDecorator.decorate(context[:secondary_sale].custom_fields)

    current_date = Time.zone.now.strftime('%d/%m/%Y')
    context.store :current_date, current_date
    # This is only for dumping keys for debugging inside the template
    context.store :context, DocGenContext.new(context)

    file_name = generated_file_name(secondary_sale)
    convert(template, context, file_name, template_name: @template_name, doc_template: template_document)
  end

  def pivot_for_investors
    rows = []
    secondary_sale.interests.includes(:investor).short_listed.group_by { |i| i.investor.investor_name }.each do |investor_name, interests|
      row = OpenStruct.new
      ids = interests.map(&:id)
      row.investor_name = investor_name
      row.buy_quantity = interests.sum(&:quantity)
      row.interest_count = interests.count
      row.completed = interests.count { |interest| interest.completed == true }
      row.incomplete = interests.count { |interest| interest.completed != true }
      row.loi_generated = Interest.joins(:documents).where("interests.id in (?) and documents.approved=? and (name LIKE ? OR name LIKE ?)", ids, true, "%Letter of intent%", "%LOI%").count

      # row.spa_generated = interests.joins(allocations: :documents).where("documents.approved=? and (name LIKE ? OR name LIKE ?)", true, "%Purchase Agreement%", "%SPA%").count

      row.spa_generated = Interest.joins(allocations: :documents).where("interests.id in (?) and documents.approved=? and (name LIKE ? OR name LIKE ?)", ids, true, "%Purchase Agreement%", "%SPA%").count

      rows << row
    end
    rows
  end

  def pivot_for_rms; end
end
