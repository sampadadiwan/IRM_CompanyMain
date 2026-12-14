# Post-deploy steps — document-storage-sync

SharePoint / OneDrive, Google Drive and Box show "Not set up in this region" (with a simulated connection offered)
until the region has its own app registration for each, and nothing is copied until a company admin connects, picks a
folder on the Storage tab and (for existing documents) clicks **Copy all now**. Design:
`openspec/changes/document-storage-sync/design.md`. Never copy credentials between regions; never commit them.

## production

### sharepoint-entra-app — Register the region's Microsoft Entra app (when SharePoint / OneDrive is offered here)
Microsoft Entra admin centre › App registrations › New registration: name "CapHive documents (<region>)", **Accounts
in any organizational directory (multitenant)**, platform Web, redirect URI
`https://<region host>/integrations/oauth/sharepoint/callback`. API permissions › Microsoft Graph › **Delegated**:
`offline_access`, `openid`, `profile`, `User.Read`, `Files.ReadWrite.All`, `Sites.ReadWrite.All` (the last two need
each firm's tenant admin to consent once; tell CS). Certificates & secrets › New client secret; note its expiry in the
ops calendar. Put the Application (client) ID and the secret in this region's credentials as
`integrations.sharepoint.client_id` and `integrations.sharepoint.client_secret`. If the Dynamics 365 app is already
registered you may add these permissions and redirect URI to it instead, but then use the same id and secret under
both keys. Done when Settings › Integrations shows SharePoint / OneDrive with a Connect button for a firm with
Integrations on. Skip with a reason until SharePoint is offered in this region.

### google-drive-oauth-client — Create the region's Google Cloud OAuth client (when Google Drive is offered here)
Google Cloud console, the region's project: APIs & Services › Library › enable **Google Drive API**. OAuth consent
screen: External, app name "CapHive", support email, authorised domain of the region host; scopes `openid`, `email`,
`https://www.googleapis.com/auth/drive`. The drive scope is **restricted**: the app must pass Google's verification
(including the security assessment) before firms outside your own Workspace can connect — start this early; until
then only test users listed on the consent screen can sign in. Credentials › Create OAuth client ID › Web
application, authorised redirect URI `https://<region host>/integrations/oauth/google_drive/callback`. Put the client
ID and secret in this region's credentials as `integrations.google_drive.client_id` and
`integrations.google_drive.client_secret`. Done when Settings › Integrations shows Google Drive with a Connect button.
Skip with a reason until Google Drive is offered in this region.

### box-oauth-app — Create the region's Box OAuth 2.0 app (when Box is offered here)
Box Developer Console › Create New App › Custom App › **User Authentication (OAuth 2.0)**, name "CapHive (<region>)".
Configuration: redirect URI `https://<region host>/integrations/oauth/box/callback`; Application Scopes **Read all
files and folders stored in Box** and **Write all files and folders stored in Box**; CORS none. Firms whose Box admin
restricts third-party apps must enable "CapHive" in their Admin Console › Apps. Put the Client ID and Client Secret in
this region's credentials as `integrations.box.client_id` and `integrations.box.client_secret`. Done when Settings ›
Integrations shows Box with a Connect button. Skip with a reason until Box is offered in this region.

### storage-setup-guides — Give CS the firm setup guides
Share `docs/modules/integrations/sharepoint_setup.md`, `google_drive_setup.md` and `box_setup.md` with Customer
Success (folder to create, who must consent, what lands where). Done when CS confirm they have them.

### restart-workers — Restart web and Sidekiq after deploy
This release adds pack folders (`app/packs/integrations/document_storage`, `sharepoint`, `google_drive`, `box`).
Capistrano's normal restart covers it; confirm Sidekiq restarted so the delivery job can load the new connectors.
Done when an Activity entry of a simulated storage connection shows Delivered.

## staging_in

### qa-checklist — Run the QA checklist
Run `openspec/changes/document-storage-sync/qa-checklist.md` on the staging build (simulated connections, or the
staging apps above) and record the sign-off.
