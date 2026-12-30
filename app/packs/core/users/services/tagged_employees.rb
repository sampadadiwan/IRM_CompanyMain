# Who at a firm is told of something, chosen by tag: its active employees with exactly this tag or, when nobody has it,
# every active employee. Used by NewInterestNotifier and AdvisorProspectNotifier.
class TaggedEmployees
  def self.for(entity, tag)
    active = entity.employees.where(active: true)
    # with_tag is a LIKE, so "IO" also finds "Operations": keep only the exact tag
    tagged = active.with_tag(tag).select { |user| user.tag_list.split(",").any? { |own| own.strip.casecmp?(tag) } }
    tagged.presence || active.to_a
  end
end
