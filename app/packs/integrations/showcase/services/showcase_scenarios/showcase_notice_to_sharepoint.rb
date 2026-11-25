# Showcase scenario (document-storage-sync H11): an approved call notice lands in the firm's simulated SharePoint.
class ShowcaseNoticeToSharepoint < ShowcaseNoticeToStorage
  scenario key: "notice_to_sharepoint", title: "Call notice → SharePoint", milestone: "Documents",
           description: "Approve a call notice; it is copied into the fund's SharePoint library, then versioned when replaced.",
           vendor: "SharePoint"
  storage "sharepoint", "SharePoint"
end
