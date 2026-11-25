# Showcase scenario (document-storage-sync H11): an approved call notice lands in the firm's simulated Box.
class ShowcaseNoticeToBox < ShowcaseNoticeToStorage
  scenario key: "notice_to_box", title: "Call notice → Box", milestone: "Documents",
           description: "Approve a call notice; it is copied into the fund's Box folder, then versioned when replaced.", vendor: "Box"
  storage "box", "Box"
end
