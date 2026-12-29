import { visit, open, visitAll, think } from '../lib/session.js';

export function admin(wait) {
  open(visit('/tasks', 'tasks').doc, 'tasks', wait);
  visitAll(['users', 'approvals', 'reports', 'notes', 'events', 'custom_notifications', 'import_uploads',
    'form_types', 'workflow_templates'], wait);
}
