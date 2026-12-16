# A write-only secret that is pasted as a PEM (a fund's CKYC signing key). Same rules as WriteOnlySecretField,
# with a textarea on the form: a password input drops the line breaks a PEM needs.
class WriteOnlyPemField < WriteOnlySecretField
end
