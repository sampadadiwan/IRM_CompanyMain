# Spec Delta

## Purpose

File upload fields across CapHive show the uploaded filename, file size, and upload status after a successful upload, and support removing or replacing the attached file without page reload.

## ADDED Requirements

### Requirement: Upload confirmation display
After a file is successfully uploaded via the shared file upload component, the system SHALL display the filename and human-readable file size below the Choose file button.

#### Scenario: Filename and size shown after upload
- **WHEN** user selects a file and the upload completes successfully
- **THEN** a file info bar appears showing the filename, file size (e.g. "245.3 KB"), and a green ✓ Complete badge

#### Scenario: Image file shows filename only
- **WHEN** user uploads a JPG or PNG image file
- **THEN** the file info bar shows the filename and size — no raw image thumbnail is displayed

#### Scenario: Non-image file shows filename
- **WHEN** user uploads a PDF, Word, or other non-image file
- **THEN** the file info bar shows the filename and size, identical to image file display

### Requirement: File removal
The system SHALL provide a Remove button next to every uploaded file. Clicking it SHALL clear the uploaded file and return the field to its empty state.

#### Scenario: Remove a just-uploaded file
- **WHEN** user clicks the Remove button on a file that was just uploaded (not yet saved)
- **THEN** the file info bar disappears
- **THEN** the field returns to the empty "Choose file" state
- **THEN** no file data is submitted with the form

#### Scenario: Remove restores required validation
- **WHEN** user removes a file from a required file upload field
- **THEN** the required validation is restored on the field
- **THEN** the form cannot be submitted without uploading a new file

#### Scenario: Remove a previously saved file on edit form
- **WHEN** user opens an edit form with a previously uploaded file and clicks Remove
- **THEN** the file info bar disappears
- **THEN** the file is marked for deletion (via Rails `_destroy` nested attribute)
- **THEN** the file is deleted from the record when the form is submitted

### Requirement: File replacement on re-upload
The system SHALL allow users to upload a new file to replace the current one without requiring a Remove step first.

#### Scenario: Re-upload replaces the previous file
- **WHEN** user clicks Choose file on a field that already has an uploaded file
- **WHEN** user selects a new file
- **THEN** the new file replaces the old one
- **THEN** the file info bar updates to show the new filename and size
- **THEN** only the new file data is submitted with the form

#### Scenario: No duplicate files in Uppy state
- **WHEN** user uploads a second file without removing the first
- **THEN** the Uppy instance holds only the most recent file — no duplicates

### Requirement: Existing file display on edit forms
When a record is opened for editing and a file was previously uploaded, the system SHALL display the existing file's information with a clickable link.

#### Scenario: Edit form shows existing file with clickable link
- **WHEN** user opens an edit form for a record that has a previously uploaded file
- **THEN** the file info bar shows the filename as a clickable link
- **THEN** clicking the link opens the file in a new browser tab
- **THEN** the file size is displayed next to the filename
- **THEN** a Remove button is available

#### Scenario: Edit form with no existing file
- **WHEN** user opens an edit form for a record that has no file for a given upload field
- **THEN** the field shows the standard empty "Choose file" state — no file info bar

### Requirement: Independent field operation
Each file upload field on a form SHALL operate independently — uploading, removing, or replacing a file on one field MUST NOT affect any other file upload field on the same form.

#### Scenario: Multiple file fields operate independently
- **WHEN** a form has three file upload fields (e.g. Tax ID, Address Proof, PAN of Nominee)
- **WHEN** user uploads a file on the first field and removes a file on the second field
- **THEN** the first field shows its uploaded file info
- **THEN** the second field shows the empty Choose file state
- **THEN** the third field is unaffected

### Requirement: Global applicability
The file upload feedback behavior SHALL apply to every form across CapHive that uses the shared file upload component, including but not limited to KYC forms, secondaries offers and interests, and KPI report uploads.

#### Scenario: KYC form file uploads show feedback
- **WHEN** user uploads a file on a KYC form (new or edit)
- **THEN** the upload confirmation display, removal, and replacement behavior applies

#### Scenario: Secondaries form file uploads show feedback
- **WHEN** user uploads a file on a secondaries offer or interest form
- **THEN** the upload confirmation display, removal, and replacement behavior applies
