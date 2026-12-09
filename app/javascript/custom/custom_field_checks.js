// Checks the custom fields a person can see against their rules (format, pattern, range, length), for screens that
// move on or save without a submit event - the KYC wizard's Next, and its Save, which calls form.submit() directly
// (so form_custom_fields_controller's Save check never runs).
// "Required" is left out: fund users save partial KYCs, and the server and the investor's Submit enforce it.
// Each failing field gets its red message through the "invalid" event (form_custom_fields_controller), and the first
// is scrolled to. Returns true when every visible custom field under root is fine.
// KYC-X1 (Next), KYC-X2 (Save) - features/kyc/kyc_custom_field_rules.feature
export function checkVisibleCustomFields(root) {
  const failing = Array.from(root.querySelectorAll(".custom_field")).filter((el) =>
    el.offsetParent !== null && el.type !== "file" && el.willValidate &&
    !el.validity.valid && !el.validity.valueMissing
  );
  // checkValidity() fires "invalid", which shows the message
  failing.forEach((el) => el.checkValidity());
  if (failing.length > 0) {
    failing[0].scrollIntoView({ behavior: "smooth", block: "center" });
    failing[0].focus({ preventScroll: true });
  }
  return failing.length === 0;
}
