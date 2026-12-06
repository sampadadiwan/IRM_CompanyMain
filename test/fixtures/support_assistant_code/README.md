# Support Assistant code-copy fixture

A tiny stand-in for the application tree, used by features/ai/support_assistant/*.feature: the steps build a
copy from it with SupportAssistantCodeCopy.build!(rev, source: this folder). It holds one file of each kind
the copy keeps or leaves out (policy, sign-in initializer, security-named service). Never put a real or
realistic secret here: the secret-scan scenario writes its own into a temporary copy.
