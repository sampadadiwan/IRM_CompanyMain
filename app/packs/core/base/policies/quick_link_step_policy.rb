class QuickLinkStepPolicy < ApplicationPolicy
  def index?
    true
  end

  # A step can outlive its quick link (orphaned rows exist): it then belongs to no one, so it is
  # neither shown nor editable - and must not raise, which broke the whole admin index.
  def show?
    return false if record.quick_link.nil?

    record.quick_link.entity.nil? || belongs_to_entity?(user, record.quick_link)
  end

  def create?
    return false if record.quick_link.nil?

    belongs_to_entity?(user, record.quick_link)
  end

  def new?
    create?
  end

  def update?
    create?
  end

  def edit?
    update?
  end

  def destroy?
    update?
  end
end
