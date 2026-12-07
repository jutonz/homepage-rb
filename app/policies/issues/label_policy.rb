# typed: strict

module Issues
  class LabelPolicy < UserOwnedPolicy
    Record = type_member { {fixed: Issues::Label} }
  end
end
