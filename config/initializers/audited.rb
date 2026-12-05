Audited.current_user_method = :current_user_or_support_user

# Every audit row records the client that owns the changed record (audits.entity_id), which is what the
# Audit Trail filters on (openspec/changes/fix-audit-trail-client-scope; tests H1, E2). to_prepare so the
# module, which lives in an autoloaded pack, is included again after each code reload in development.
Rails.application.config.to_prepare do
  Audited::Audit.include(AuditOwnerStamp)
end
