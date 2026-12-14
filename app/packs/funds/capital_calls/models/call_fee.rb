class CallFee < ApplicationRecord
  belongs_to :entity
  belongs_to :fund
  attr_readonly :fund_id # never moves to another fund (funds_api_security_policy_plan.md, B)
  belongs_to :capital_call
  attr_readonly :capital_call_id # never moves to another call (funds_api_security_policy_plan.md, B)
  # M13 (OWASP 2026-11) K8 — a fee line decides which account entries become fees, so changing, adding or deleting one
  # is a figure change of the call (design card ②). notes holds the formula when formula is set (C-FEE in design
  # "Changed during the build").
  include ApprovalFigureWatch

  APPROVAL_FIGURES = %w[name start_date end_date fee_type formula notes].freeze
  watches_approval_figures APPROVAL_FIGURES, parent: :capital_call
  validates :name, :start_date, :end_date, :fee_type, presence: true
  validates :name, length: { maximum: 50 }
  validates :fee_type, length: { maximum: 20 }

  # `notes` holds a Ruby fee formula that is eval-ed in #calculate_formula. Reject any
  # code-execution constructs at write time (execution-time is guarded again via safe_eval!).
  validate :notes_kosher?
  def notes_kosher?
    errors.add(:notes, "You cannot do CRUD or system operations in a fee formula") if notes.present? && notes.downcase.match?(SAFE_EVAL_REGEX)
  end

  # C2 — the allowlist check on save, in log (warning) / enforce (error) mode only; off adds nothing.
  # Parsed with the locals calculate_formula's binding carries.
  FORMULA_LOCALS = %i[capital_call capital_commitment capital_remittance e].freeze
  validate :notes_sandboxed, if: -> { formula && notes.present? }
  # SB1 — a new or edited fee formula must pass the allowlist in every mode (FormulaSandbox.validate_new_or_edited);
  # an edit is refused only for what it adds, so a stored fee keeps saving. Turning formula on for stored notes counts
  # as an edit with nothing grandfathered.
  validate :notes_sandboxed_when_new_or_edited,
           if: -> { formula && notes.present? && (new_record? || will_save_change_to_notes? || will_save_change_to_formula?) }
  def notes_sandboxed_when_new_or_edited
    FormulaSandbox.validate_new_or_edited(
      self, :notes, profile: "call_fee", locals: FORMULA_LOCALS,
                    stored_violations: lambda {
                      next [] if new_record? || !formula_in_database || notes_in_database.blank?

                      FormulaSandbox.safe_violations(notes_in_database, profile: "call_fee", locals: FORMULA_LOCALS)
                    }
    )
  end

  def notes_sandboxed
    FormulaSandbox.validate_attribute(self, :notes, profile: "call_fee", locals: FORMULA_LOCALS)
  end

  NESTED_ATTRIBUTES = %i[id name start_date end_date fee_type notes _destroy].freeze
  NESTED_ATTRIBUTES_WITH_FORMULA = %i[id name start_date end_date fee_type notes _destroy formula].freeze

  before_validation :setup_entity

  scope :formulas, -> { where(formula: true) }

  def setup_entity
    self.entity_id = capital_call.entity_id
    self.fund_id = capital_call.fund_id
  end

  # Raised when a fee formula blows up while being evaluated for a remittance. Wraps the
  # original error (kept as #cause) with the fee and folio, so whoever runs the call knows
  # which record to fix, e.g. a commitment with no unit type hitting fund_unit_setting.setup_fee.
  class FormulaError < StandardError; end

  # This is used to calculate the fee based on the formula in the notes
  # Should return the amount in cents
  def calculate_formula(capital_remittance)
    capital_call = self.capital_call
    capital_commitment = capital_remittance.capital_commitment
    # Guard at the eval boundary so bypasses of the notes_kosher? validation (update_column,
    # imports, seeds) still cannot execute arbitrary code: safe_eval! in every mode, and the
    # call_fee sandbox profile in log / enforce mode (C2)
    FormulaSandbox.evaluate(notes, binding, profile: "call_fee", context: "CallFee##{id} notes")
  rescue ApplicationRecord::UnsafeEvalError
    # A blocked formula is a security refusal, not a data problem - let it through unchanged.
    # FormulaSandbox::Rejected is a kind of UnsafeEvalError, so a sandbox refusal is not wrapped either.
    raise
  rescue StandardError, SyntaxError => e
    # SyntaxError is not a StandardError, so list it explicitly to cover a mistyped formula.
    # Re-raising inside rescue sets the original error as #cause, keeping the eval backtrace.
    raise FormulaError, "Fee formula '#{name}' (CallFee##{id}) failed for commitment " \
                        "#{capital_commitment&.id} (#{capital_commitment&.investor_name}, folio " \
                        "#{capital_commitment&.folio_id}): #{e.class}: #{e.message}"
  end

  def label
    "#{name} (#{fee_type}): #{start_date} to #{end_date}"
  end
end
