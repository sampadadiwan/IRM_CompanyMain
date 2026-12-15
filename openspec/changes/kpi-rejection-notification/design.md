# KPI Rejection Notification — Design

> **Audience:** Engineering team.
> **Companion document:** [Proposal](proposal.md)

---

## Summary

Three capabilities in one change: (1) a client-side rejection tracker that accumulates rejected KPIs during an FM review session, (2) a summary panel where the FM writes one reason and sends one notification email to the portco, and (3) a "Reject All with reason" flow for portco-flow reports that combines reject + reopen into one action.

No new database tables. Rejection tracking uses `sessionStorage`. The backend receives the KPI list + reason from the frontend at notification time and sends the email.

---

## Architecture

### Boxes

| # | Box | Real parts | What it does | When it runs |
|---|-----|-----------|-------------|-------------|
| ① | Track rejection | Stimulus controller `kpi_rejection_tracker_controller.js` | Captures rejected KPI details (name, period, value) into `sessionStorage` | On every individual KPI reject (grid view X button, KPI show page Reject button) |
| ② | Tracker badge | ERB partial in grid view | Shows "N KPIs rejected" badge, opens summary panel | Renders on grid view load, updates after each reject |
| ③ | Summary panel | Modal or slide-out in grid view | Lists rejected KPIs, text box for reason, Notify portco button | FM clicks the tracker badge |
| ④ | Notify endpoint | `KpiReportsController#notify_rejection` | Receives KPI list + reason from frontend, sends email via notifier | FM clicks "Notify portco" in summary panel |
| ⑤ | Rejection email | `KpiReportsMailer#rejection_notification` + ERB template | Email to portco with rejected KPI list, reason, and magic link | Called by ④ |
| ⑥ | Reject All modal | Modified Reject All confirmation in grid view | Adds mandatory reason text box to Reject All confirmation | FM clicks "Reject All Staged" on portco-flow report |
| ⑦ | Reject All + reopen | Modified `KpisController#approve_all` (reject branch) | Requires reason, destroys KPIs, auto-reopens report, sends email | On Reject All confirm with reason (portco flow only) |

### Data flow — Partial reject with notification

```
FM rejects KPI on grid
        │
        ▼
① Stimulus controller captures {name, period, value}
   → saves to sessionStorage keyed by portfolio_company_id
        │
        ▼
② Badge updates: "3 KPIs rejected"
        │
   FM clicks badge
        │
        ▼
③ Summary panel opens
   - Shows list from sessionStorage
   - FM types reason
   - FM clicks "Notify portco"
        │
        ▼
④ POST /kpi_reports/:id/notify_rejection
   Body: { rejected_kpis: [{name, period, value}, ...], reason: "..." }
        │
        ▼
   Report reopened (status → Link Sent) so portco can re-upload
        │
        ▼
⑤ KpiReportsMailer#rejection_notification
   → Email to portco users with list + reason + magic link
        │
        ▼
   sessionStorage cleared for this portco
```

### Data flow — Reject All with reason (portco flow)

```
FM clicks "Reject All Staged" (portco flow)
        │
        ▼
⑥ Modal with mandatory reason text box
   FM types reason, clicks "Reject & notify portco"
        │
        ▼
⑦ PATCH /kpis/approve_all?reject=true&reason=...&reopen=true
   - Destroys all pending KPIs
   - Calls reopen_for_portco! (status → Link Sent, magic link re-sent)
   - Sends rejection_notification email with reason
        │
        ▼
   Status: Link Sent. Portco gets email with reason + fresh link.
```

---

## File changes

### New files

| File | Type | Pack | Purpose |
|------|------|------|---------|
| `app/javascript/controllers/kpi_rejection_tracker_controller.js` | Stimulus controller | — | Tracks rejected KPIs in `sessionStorage`, renders badge, opens summary panel |
| `app/packs/startups/kpis/mailers/kpi_report_rejection_notifier.rb` | Notifier | startups/kpis | Email-only notifier (WhatsApp/push disabled) for rejection notifications |
| `app/packs/startups/kpis/views/kpi_reports_mailer/rejection_notification.html.erb` | Email template | startups/kpis | Email body with rejected KPI list, reason, and magic link |

### Modified files

| File | Type | Pack | Change |
|------|------|------|--------|
| `app/packs/startups/kpis/views/kpi_reports/_grid_view.html.erb` | View | startups/kpis | Add rejection tracker badge + summary panel markup, wire Stimulus controller |
| `app/packs/startups/kpis/views/kpi_reports/_grid_view_table.html.erb` | View | startups/kpis | Add `data-rejection-*` attributes on reject button for Stimulus to read KPI details |
| `app/packs/startups/kpis/controllers/kpi_reports_controller.rb` | Controller | startups/kpis | New `notify_rejection` action (reopens report + sends email) |
| `app/packs/startups/kpis/controllers/kpis_controller.rb` | Controller | startups/kpis | Modify `approve_all` reject branch: accept `reason` param, auto-reopen for portco flow; remove flash notice from individual reject |
| `app/packs/startups/kpis/mailers/kpi_reports_mailer.rb` | Mailer | startups/kpis | New `rejection_notification` method |
| `app/packs/startups/kpis/policies/kpi_report_policy.rb` | Policy | startups/kpis | Add `alias notify_rejection? reopen?` for Pundit authorization |
| `config/routes/startup.rb` | Routes | — | Add `post "notify_rejection", on: :member` to kpi_reports |

---

## Detailed design

### ① Stimulus controller: `kpi_rejection_tracker_controller`

```javascript
// Targets: badge, badgeCount, panel, list, reasonInput, notifyBtn, panelCount
//
// Values: portfolioCompanyId (String), notifyUrl (String)
//
// IMPORTANT: notifyUrl must point to the portco report (enable_portco_upload: true), NOT
// last_kpi_report_id. When multiple reports share the same as_of date, last_kpi_report_id
// resolves to the highest id, which may be an FM-created Month/Year report. The controller
// uses a separate portco_report_id variable for the notify URL.
//
// Methods:
//   connect()         — adds submit listener on #confirm_submit form, calls updateBadge()
//   disconnect()      — removes the submit listener
//   handleConfirmSubmit() — checks if confirm form action is a /reject URL, finds original
//                           form, reads data-rejection-* from its button, saves to sessionStorage
//   openPanel()       — populates summary modal from sessionStorage, shows it
//   notify()          — POST JSON to notifyUrl with {rejected_kpis, reason}, clears on success
//   clearTracker()    — removes sessionStorage key, hides badge
//   updateBadge()     — shows/hides badge, updates count from sessionStorage
```

**sessionStorage key**: `kpi_rejections_${portfolioCompanyId}`

**Value**: JSON array of `{ name: "Revenue", period: "Sep 2026 (Quarter)", value: "₹12,50,000" }`

**How the reject button triggers tracking**: The app's `confirm_controller.js` intercepts all reject button clicks via `event.preventDefault()`, shows a confirmation modal, and submits its own `#confirm_submit` form (NOT the original form). This means a `data-action="submit->..."` on the original form never fires.

Instead, the Stimulus controller listens globally on `#confirm_submit`'s `submit` event:

```javascript
connect() {
  this.updateBadge()
  this.confirmSubmitHandler = this.handleConfirmSubmit.bind(this)
  const confirmForm = document.getElementById('confirm_submit')
  if (confirmForm) {
    confirmForm.addEventListener('submit', this.confirmSubmitHandler)
  }
}

handleConfirmSubmit() {
  const confirmForm = document.getElementById('confirm_submit')
  const action = confirmForm.getAttribute('action') || ''
  if (!action.includes('/reject')) return

  // Find original reject form by matching action URL
  const originalForms = this.element.querySelectorAll('form.rejectButton')
  for (const form of originalForms) {
    if (form.action === confirmForm.action || form.getAttribute('action') === action) {
      const btn = form.querySelector('button[data-rejection-name]')
      if (btn) {
        const list = this.rejectedKpis
        list.push({
          name: btn.dataset.rejectionName,
          period: btn.dataset.rejectionPeriod || '',
          value: btn.dataset.rejectionValue || ''
        })
        this.rejectedKpis = list
      }
      return
    }
  }
}
```

The reject button carries `data-rejection-name`, `data-rejection-period`, `data-rejection-value` attributes but no Stimulus `data-action`. The tracking controller reads those attributes from the original form after matching it to the confirm form's action URL.

### ② Tracker badge

Rendered as a full-width button on its own line below the header area and above the stat cards. The solid warning (orange/yellow) color is attention-grabbing without animation.

```erb
<% if has_portco_flow && investor %>
  <button class="btn btn-warning btn-sm d-none mb-3"
          data-kpi-rejection-tracker-target="badge"
          data-action="click->kpi-rejection-tracker#openPanel">
    <i class="ti ti-alert-triangle me-1"></i>
    <span data-kpi-rejection-tracker-target="badgeCount">0</span> KPIs rejected — review &amp; notify portco
  </button>
<% end %>
```

The badge is hidden (`d-none`) when the rejection count is 0. The Stimulus controller removes `d-none` and updates the count on each rejection. The `kpi-rejection-tracker` controller is wired on the outermost div of the grid view (alongside the existing `kpi-chart` controller) so reject buttons in child partials are within scope.

### ③ Summary panel

A Bootstrap modal within the grid view:

```erb
<div class="modal fade" data-kpi-rejection-tracker-target="panel" tabindex="-1">
  <div class="modal-dialog">
    <div class="modal-content">
      <div class="modal-header">
        <h5>Rejected KPIs (<span data-kpi-rejection-tracker-target="panelCount">0</span>)</h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
      </div>
      <div class="modal-body">
        <ul data-kpi-rejection-tracker-target="list" class="list-group mb-3">
          <!-- populated by Stimulus from sessionStorage -->
        </ul>
        <label for="rejection_reason" class="form-label">Reason for rejection</label>
        <textarea id="rejection_reason" class="form-control" rows="3"
                  data-kpi-rejection-tracker-target="reasonInput"
                  placeholder="Why were these KPIs rejected?"></textarea>
        <small class="text-muted">
          The portco will receive an email with this list and a link to re-upload.
          They can upload the entire excel — unchanged values will be preserved.
        </small>
      </div>
      <div class="modal-footer">
        <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
        <button type="button" class="btn btn-warning"
                data-kpi-rejection-tracker-target="notifyBtn"
                data-action="click->kpi-rejection-tracker#notify">
          Notify portco
        </button>
      </div>
    </div>
  </div>
</div>
```

### ④ Notify endpoint

**Route**: `POST /kpi_reports/:id/notify_rejection`

**Controller**: `KpiReportsController#notify_rejection`

The action reopens the portco report (so the portco can edit and re-submit) before sending the rejection email. It uses `journey_undo` directly instead of `reopen_for_portco!` to avoid triggering the standard reminder email — the rejection email already includes the magic link.

```ruby
def notify_rejection
  authorize @kpi_report, :reopen?
  rejected_kpis = params.require(:rejected_kpis)
  reason = params.require(:reason)

  # Reopen the report so the portco can edit and re-submit
  if @kpi_report.enable_portco_upload && @kpi_report.status.in?(%w[submitted reviewed])
    @kpi_report.journey_undo(note: "Reopened after KPI rejection", actor: current_user) do
      @kpi_report.update_columns(status: 'link_sent', submitted_at: nil, import_status: nil, fund_notified_at: nil)
    end
  end

  recipients = @kpi_report.portfolio_company.notification_users(@kpi_report, with_tag: 'Kpi')
  recipients.each do |user|
    KpiReportRejectionNotifier.with(
      record: @kpi_report, entity_id: @kpi_report.entity_id,
      rejected_kpis: rejected_kpis.map { |kpi| kpi.permit(:name, :period, :value).to_h },
      reason: reason
    ).deliver_later(user)
  end

  respond_to do |format|
    format.html { redirect_back_or_to kpi_report_url(@kpi_report), notice: "Report reopened and rejection notification sent to #{@kpi_report.for_name}." }
    format.json { head :ok }
  end
end
```

### ⑤ Email template

**Mailer method**: `KpiReportsMailer#rejection_notification`

```ruby
def rejection_notification
  @kpi_report = KpiReport.find params[:kpi_report_id]
  @portfolio_company = @kpi_report.portfolio_company
  @rejected_kpis = params[:rejected_kpis] # [{name:, period:, value:}, ...]
  @reason = params[:reason]
  subject = "KPIs rejected: #{@kpi_report.for_name} for #{I18n.l(@kpi_report.as_of)}"
  send_mail(subject:)
end
```

**Template** (`rejection_notification.html.erb`):

```erb
<p>Dear <%= @user.name %>,</p>

<p><strong><%= @entity.name %></strong> has reviewed the KPIs submitted for
<strong><%= @kpi_report.for_name %></strong> for the period ending
<strong><%= l @kpi_report.as_of %></strong> and rejected the following values:</p>

<ul>
  <% @rejected_kpis.each do |kpi| %>
    <li><strong><%= kpi[:name] %></strong> — <%= kpi[:period] %> — <%= kpi[:value] %></li>
  <% end %>
</ul>

<p><strong>Reason:</strong> <%= @reason %></p>

<p>You can re-upload your KPI data using the link below. You can upload the entire
excel file — the platform will identify new and changed values, and values that
have not changed will remain as they are.</p>

<p class="btn btn-outline-primary">
  <%= link_to 'Upload KPIs',
      edit_kpi_report_url(id: :shared,
        signed_id: KpiReport.signed_id_for_user(@kpi_report, @user),
        host: @entity.sub_domain + '.' + ENV.fetch('DOMAIN', 'localhost')) %>
</p>

<p>If you have questions, please contact the fund team directly.</p>

<p>Thank you,<br><%= @entity.name %> Team</p>
```

### ⑥ Reject All modal (portco flow)

The existing "Reject All Staged" button in `_grid_view.html.erb` currently shows a simple confirm popup. For portco-flow reports, we replace it with a modal that includes a reason text box:

```erb
<% if enable_portco_upload %>
  <!-- Reject All with reason modal (portco flow) -->
  <button type="button" class="dropdown-item text-danger ti ti-x"
          data-bs-toggle="modal" data-bs-target="#rejectAllModal-<%= investor.id %>">
    Reject All Staged
  </button>
<% else %>
  <!-- Reject All without reason (FM flow — same as today) -->
  <%= button_to approve_all_kpis_path(portfolio_company_id: investor.id, reject: true),
      method: :patch, class: "dropdown-item text-danger ti ti-x", form_class: "rejectButton",
      data: { action: "click->confirm#popup", turbo: false, method: :patch,
              notification: "no", msg: reject_all_msg } do %>
    Reject All Staged
  <% end %>
<% end %>
```

The modal:

```erb
<div class="modal fade" id="rejectAllModal-<%= investor.id %>" tabindex="-1">
  <div class="modal-dialog">
    <%= form_with url: approve_all_kpis_path(portfolio_company_id: investor.id, reject: true, reopen: true),
                  method: :patch, local: true do |f| %>
      <div class="modal-content">
        <div class="modal-header">
          <h5>Reject all pending KPIs for <%= investor.investor_name %>?</h5>
          <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
        </div>
        <div class="modal-body">
          <p>This will reject all pending KPIs, reopen the report, and notify the portco to re-upload.</p>
          <label for="reject_reason_<%= investor.id %>" class="form-label">Reason (required)</label>
          <textarea id="reject_reason_<%= investor.id %>" name="reason" class="form-control" rows="3"
                    required placeholder="Why are these KPIs being rejected?"></textarea>
        </div>
        <div class="modal-footer">
          <button type="button" class="btn btn-secondary" data-bs-dismiss="modal">Cancel</button>
          <%= f.submit "Reject & notify portco", class: "btn btn-danger" %>
        </div>
      </div>
    <% end %>
  </div>
</div>
```

### ⑦ Reject All + reopen (controller)

Modified `KpisController#approve_all` reject branch.

**Critical ordering**: The portco report must be found and reopened BEFORE destroying KPIs, because `auto_delete_empty_reports` deletes reports with zero remaining KPIs. If we destroy first, the report is gone by the time we try to reopen it.

```ruby
if params[:reject] == 'true'
  # Portco flow: grab and reopen the report BEFORE destroying KPIs —
  # auto_delete_empty_reports will delete it if no approved KPIs remain.
  portco_report = nil
  if params[:reopen] == 'true' && params[:reason].present?
    portco_report = KpiReport.where(entity_id: entity_id, portfolio_company_id: portfolio_company_id,
                                    enable_portco_upload: true)
                             .where(status: %i[submitted reviewed]).first
    portco_report&.reopen_for_portco!(entity_id, actor: current_user)
  end

  unapproved_kpis.find_each do |kpi|
    authorize kpi, :reject?
    kpi.destroy
  end
  auto_delete_empty_reports(entity_id, portfolio_company_id)
  KpiReport.journey_progress_for_portco(entity_id, portfolio_company_id, actor: current_user)

  # Portco flow: send rejection notification
  if portco_report
    recipients = portco_report.portfolio_company.notification_users(portco_report, with_tag: 'Kpi')
    recipients.each do |user|
      KpiReportRejectionNotifier.with(
        record: portco_report, entity_id: entity_id,
        rejected_kpis: [{ name: 'All submitted KPIs', period: portco_report.as_of&.to_s, value: '' }],
        reason: params[:reason]
      ).deliver_later(user)
    end
    notice = "All pending KPIs rejected. Report reopened and portco notified."
  else
    notice = "All pending KPIs were successfully rejected."
  end
```

---

## sessionStorage structure

```json
// Key: "kpi_rejections_892" (portfolio_company_id = 892)
// Value:
[
  { "name": "Revenue", "period": "Sep 2026 (Quarter)", "value": "₹12,50,000" },
  { "name": "EBITDA", "period": "Sep 2026 (Quarter)", "value": "₹3,20,000" },
  { "name": "Net Income", "period": "YTD 2026", "value": "₹8,00,000" }
]
```

**Read/write pattern** (inside Stimulus controller):

```javascript
get storageKey() {
  return `kpi_rejections_${this.portfolioCompanyIdValue}`
}

get rejectedKpis() {
  try {
    return JSON.parse(sessionStorage.getItem(this.storageKey) || '[]')
  } catch { return [] }
}

set rejectedKpis(list) {
  try {
    sessionStorage.setItem(this.storageKey, JSON.stringify(list))
  } catch { /* storage full or blocked — degrade gracefully */ }
}
```

---

## Edge cases

| Scenario | Behavior |
|----------|----------|
| FM rejects KPIs, closes tab without notifying | KPIs destroyed (same as today), `sessionStorage` cleared by browser, no email sent |
| FM rejects KPIs, hard-reloads page | `sessionStorage` survives — badge shows count, FM can still notify |
| FM rejects KPIs for Portco A, switches to Portco B grid | Each portco has its own `sessionStorage` key — Portco A's list preserved |
| FM rejects same KPI name twice (different periods) | Both entries kept — the list is append-only within a session |
| `sessionStorage` is blocked (private browsing, security policy) | Stimulus controller catches the error — badge never shows, reject still works (same as today, no notification) |
| FM clicks "Notify portco" with empty reason | Notify button is disabled until reason is non-empty (frontend validation) |
| FM clicks "Reject All" on FM-flow report | Same as today — no reason required, no reopen, no modal. The portco flow modal only renders when `enable_portco_upload` is true |

---

## Notifier class

New file: `app/packs/startups/kpis/mailers/kpi_report_rejection_notifier.rb`

Follows the same pattern as `KpiReportNotifier`:

```ruby
class KpiReportRejectionNotifier < BaseNotifier
  required_param :entity_id

  # Email-only: skip WhatsApp and push — no template exists for these channels.
  deliver_by :whats_app, class: "DeliveryMethods::WhatsApp" do |config|
    config.if = -> { false }
  end
  deliver_by :push, class: "DeliveryMethods::ExpoPush" do |config|
    config.if = -> { false }
  end

  def mailer_name(_notification = nil)
    KpiReportsMailer
  end

  def email_method(_notification = nil)
    :rejection_notification
  end

  def email_data(notification)
    {
      notification_id: notification.id,
      user_id: notification.recipient_id,
      kpi_report_id: record.id,
      entity_id: params[:entity_id],
      investor_id: record.portfolio_company_id,
      rejected_kpis: params[:rejected_kpis],
      reason: params[:reason]
    }
  end

  notification_methods do
    def message
      "KPIs rejected for #{record.for_name}"
    end

    def url
      kpi_report_path(id: record.id, sub_domain: record.entity.sub_domain)
    end
  end
end
```

---

## Route addition

In `config/routes/startup.rb`, inside `resources :kpi_reports do`:

```ruby
post "notify_rejection", on: :member  # send rejection notification email to portco
```

---

## Implementation order

| Phase | What | Depends on |
|-------|------|-----------|
| 1 | Mailer + notifier + email template + route + controller endpoint | Nothing — backend only |
| 2 | Stimulus controller (`sessionStorage` tracking + badge + panel) | Phase 1 (needs endpoint URL) |
| 3 | Wire reject buttons to Stimulus controller (grid view + KPI show page) | Phase 2 |
| 4 | Reject All modal with reason (portco flow) | Phase 1 (reopen + email sending) |
| 5 | Modify `approve_all` reject branch for auto-reopen | Phase 1 |

---

## Testing plan

| Test | Type | What it verifies |
|------|------|-----------------|
| `notify_rejection` sends email with correct content | RSpec request spec | Endpoint receives list + reason, sends email to portco users |
| Rejection email contains all rejected KPIs and reason | Mailer spec | Email body matches template with correct data |
| Reject All with reason reopens report (portco flow) | RSpec request spec | Status → Link Sent, email sent with reason |
| Reject All without reason (FM flow) unchanged | RSpec request spec | No reopen, no email, same as today |
| Stimulus controller tracks rejections in sessionStorage | Cucumber / Playwright | Reject KPI → badge count increments, panel shows KPI |
| Notify clears sessionStorage | Cucumber / Playwright | After notify → badge hidden, sessionStorage empty |
| sessionStorage blocked gracefully | Unit test (JS) | No errors, reject still works, badge stays hidden |
