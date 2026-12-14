  -- CkycUpload indexes
  CREATE INDEX IF NOT EXISTS idx_ckyc_upload_status ON ckyc_upload(status);
  CREATE INDEX IF NOT EXISTS idx_ckyc_upload_customer_id ON ckyc_upload(customer_id);
  CREATE INDEX IF NOT EXISTS idx_ckyc_upload_batch_id ON ckyc_upload(batchuploadid);

  -- CkycDownload indexes
  CREATE INDEX IF NOT EXISTS idx_ckyc_download_status ON ckyc_download(status);
  CREATE INDEX IF NOT EXISTS idx_ckyc_download_customer_id ON ckyc_download(customer_id);
  CREATE INDEX IF NOT EXISTS idx_ckyc_download_batch_id ON ckyc_download(batchdownloadid);

  -- Batch upload/download indexes
  CREATE INDEX IF NOT EXISTS idx_ckyc_batch_upload_status ON ckyc_batch_upload(status);
  CREATE INDEX IF NOT EXISTS idx_ckyc_batch_download_status ON ckyc_batch_download(status);

  -- FaceMatch indexes (composite for status+retry_count queries)
  CREATE INDEX IF NOT EXISTS idx_face_match_status_retry ON face_match_registry(status, retry_count);
  CREATE INDEX  IF NOT EXISTS idx_face_match_upload_id ON face_match_registry(upload_id);

  -- Activity registries indexes
  CREATE INDEX  IF NOT EXISTS  idx_activity_registry_customer_id ON activity_registry(customer_id);

  -- Customer registries indexes
  CREATE INDEX  IF NOT EXISTS  idx_customer_registry_customer_id ON customer_registry(customer_id);
  CREATE INDEX  IF NOT EXISTS  idx_customer_registry_request_id ON customer_registry(request_id);

  CREATE INDEX IF NOT EXISTS  idx_customer_registry_ckyc_no ON customer_registry(ckyc_no);
  CREATE INDEX IF NOT EXISTS  idx_customer_registry_active_terminal_processed ON customer_registry(active, is_terminal_state, processed_at_ms);

  -- Request registries indexes
  CREATE INDEX IF NOT EXISTS  idx_rr_status_stateless_action ON request_registry(status, is_stateless_request, action_type);
  CREATE INDEX  IF NOT EXISTS  idx_request_registries_customer_id ON request_registry(customer_id, batch_id);




