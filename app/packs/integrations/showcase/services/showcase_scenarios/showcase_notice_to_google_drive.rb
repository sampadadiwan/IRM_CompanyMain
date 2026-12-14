# Showcase scenario (document-storage-sync H11): an approved call notice lands in the firm's simulated shared drive.
class ShowcaseNoticeToGoogleDrive < ShowcaseNoticeToStorage
  scenario key: "notice_to_google_drive", title: "Call notice → Google Drive", milestone: "Documents",
           description: "Approve a call notice; it is copied into the fund's shared drive, then versioned when replaced.",
           vendor: "Google Drive"
  storage "google_drive", "Google Drive"
end
