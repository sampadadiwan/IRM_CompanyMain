#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/.ckyc-deploy-config.json"
OUTPUT_DIR="$SCRIPT_DIR/deployment-output"

# Colors
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

# Check dependencies
for cmd in jq keytool openssl zip; do
    if ! command -v "$cmd" > /dev/null 2>&1; then
        printf "${RED}Error: '%s' is required but not found.${NC}\n" "$cmd"
        [ "$cmd" = "jq" ] && echo "  Install with: brew install jq"
        [ "$cmd" = "keytool" ] && echo "  Install JDK: brew install openjdk"
        exit 1
    fi
done

# Load saved config or initialize empty
if [ -f "$CONFIG_FILE" ]; then
    SAVED=$(cat "$CONFIG_FILE")
    printf "${GREEN}Loaded saved config from %s${NC}\n" "$CONFIG_FILE"
    printf "${YELLOW}Press Enter to keep the [default] value shown in brackets.${NC}\n\n"
else
    SAVED="{}"
    printf "${YELLOW}No saved config found. Starting fresh.${NC}\n\n"
fi

# ── Read saved value for a key from config file ──
get_saved() {
    local key="$1"
    if [ -f "$CONFIG_FILE" ]; then
        jq -r ".$key // empty" "$CONFIG_FILE" 2>/dev/null
    fi
}

# ── Save a key-value pair to config JSON incrementally ──
save_val() {
    local key="$1" value="$2"
    local current="{}"
    [ -f "$CONFIG_FILE" ] && current=$(cat "$CONFIG_FILE")
    echo "$current" | jq --arg k "$key" --arg v "$value" '.[$k] = $v' > "$CONFIG_FILE"
}

# ── Prompt with default from saved config, save immediately ──
prompt_val() {
    local key="$1" label="$2" fallback="$3"
    local saved_val result input
    saved_val=$(get_saved "$key")
    local default="${saved_val:-$fallback}"
    if [ -n "$default" ]; then
        printf "  ${CYAN}%s${NC} [%s]: " "$label" "$default" >&2
        read -r input
        result="${input:-$default}"
    else
        printf "  ${CYAN}%s${NC}: " "$label" >&2
        read -r input
        result="$input"
    fi
    save_val "$key" "$result"
    echo "$result"
}

# ── Prompt for sensitive values (masked saved value), save immediately ──
prompt_secret() {
    local key="$1" label="$2" fallback="$3"
    local saved_val result input
    saved_val=$(get_saved "$key")
    local default="${saved_val:-$fallback}"
    if [ -n "$default" ]; then
        local masked="${default:0:4}****${default: -4}"
        printf "  ${CYAN}%s${NC} [%s]: " "$label" "$masked" >&2
        read -r input
        result="${input:-$default}"
    else
        printf "  ${CYAN}%s${NC}: " "$label" >&2
        read -r input
        result="$input"
    fi
    save_val "$key" "$result"
    echo "$result"
}

# ── Yes/no prompt ──
prompt_yn() {
    local label="$1" default="$2"
    local yn_hint="y/n"
    [ "$default" = "y" ] && yn_hint="Y/n"
    [ "$default" = "n" ] && yn_hint="y/N"
    printf "  ${CYAN}%s${NC} [%s]: " "$label" "$yn_hint" >&2
    read -r input
    input="${input:-$default}"
    case "$input" in
        [Yy]*) echo "y" ;;
        *) echo "n" ;;
    esac
}

printf "${BOLD}============================================${NC}\n"
printf "${BOLD}   DigiCKYC 2.0 Deployment ZIP Generator   ${NC}\n"
printf "${BOLD}============================================${NC}\n\n"

# ── Docker Images ──
printf "${BOLD}--- Docker Images ---${NC}\n"
printf "  ${YELLOW}Enter a full image reference (repository:tag). If you enter only a tag,${NC}\n"
printf "  ${YELLOW}the default Digio repository is assumed.${NC}\n"
BACKEND_IMAGE=$(prompt_val "backend_image" "Backend image (repo:tag)" "digiotech/digio-ckyc:digio_ckyc_v4.1.3.004")
UI_IMAGE=$(prompt_val "ui_image" "UI image (repo:tag)" "digiotech/digio-ckyc-ui:amd_v1.1.3")

# Normalize: a bare tag (no "/" => no registry/repository) can't be pulled from Docker Hub.
# If only a tag was entered, prepend the known Digio repository so docker can resolve it.
if [ -n "$BACKEND_IMAGE" ] && ! printf '%s' "$BACKEND_IMAGE" | grep -q '/'; then
    printf "  ${YELLOW}Backend image had no repository; using 'digiotech/digio-ckyc:%s'${NC}\n" "$BACKEND_IMAGE"
    BACKEND_IMAGE="digiotech/digio-ckyc:$BACKEND_IMAGE"
    save_val "backend_image" "$BACKEND_IMAGE"
fi
if [ -n "$UI_IMAGE" ] && ! printf '%s' "$UI_IMAGE" | grep -q '/'; then
    printf "  ${YELLOW}UI image had no repository; using 'digiotech/digio-ckyc-ui:%s'${NC}\n" "$UI_IMAGE"
    UI_IMAGE="digiotech/digio-ckyc-ui:$UI_IMAGE"
    save_val "ui_image" "$UI_IMAGE"
fi

# ── Environment ──
printf "\n${BOLD}--- Environment ---${NC}\n"
DIGIO_ENV=$(prompt_val "digio_env" "Environment (UAT/PROD)" "UAT")

# ── CKYC Config ──
printf "\n${BOLD}--- CKYC Configuration ---${NC}\n"
FI_CODE=$(prompt_val "fi_code" "FI Code" "")
BRANCH_CODE=$(prompt_val "branch_code" "Branch Code" "")
REGION_CODE=$(prompt_val "region_code" "Region Code" "")
USER_ID=$(prompt_val "user_id" "User ID (Maker)" "")
CHECKER_ID=$(prompt_val "checker_id" "Checker ID" "")
ENABLED_FEATURES="ckyc_search, ckyc_download, ckyc_upload"

# ── Database ──
printf "\n${BOLD}--- PostgreSQL Database ---${NC}\n"
DB_HOST=$(prompt_val "db_host" "DB Host (hostname or IP)" "")
DB_PORT=$(prompt_val "db_port" "DB Port" "5432")
DB_NAME=$(prompt_val "db_name" "DB Name" "axon")
DB_USERNAME=$(prompt_val "db_username" "DB Username" "ckyc_user")
DB_PASSWORD=$(prompt_secret "db_password" "DB Password" "")

# ── Storage ──
printf "\n${BOLD}--- Storage ---${NC}\n"
printf "  Available modes: ${BOLD}1) S3${NC}  ${BOLD}2) AZURE_BLOB${NC}\n"
STORAGE_MODE=$(prompt_val "storage_mode" "Storage Mode (S3 / AZURE_BLOB)" "S3")
if [ "$STORAGE_MODE" = "AZURE_BLOB" ] || [ "$STORAGE_MODE" = "2" ]; then
    STORAGE_MODE="AZURE_BLOB"
    save_val "storage_mode" "AZURE_BLOB"
    AZURE_BLOB_CONN_STRING=$(prompt_secret "azure_blob_conn_string" "Azure Blob Connection String" "")
    AZURE_BLOB_CONTAINER=$(prompt_val "azure_blob_container" "Azure Blob Container Name" "")
else
    STORAGE_MODE="S3"
    save_val "storage_mode" "S3"
    S3_CRED_ID=$(prompt_secret "s3_cred_id" "S3 Access Key (blank for IAM role)" "")
    S3_SECRET_KEY=$(prompt_secret "s3_secret_key" "S3 Secret Key (blank for IAM role)" "")
    S3_REGION=$(prompt_val "s3_region" "S3 Region" "ap-south-1")
    S3_BUCKET=$(prompt_val "s3_bucket" "S3 Bucket Name" "")
fi

# ── Webhook ──
printf "\n${BOLD}--- Webhook ---${NC}\n"
printf "  Available modes: ${BOLD}1) SQS${NC}  ${BOLD}2) AZURE_SERVICE_BUS${NC}\n"
WEBHOOK_MODE=$(prompt_val "webhook_mode" "Webhook Mode (SQS / AZURE_SERVICE_BUS)" "SQS")
if [ "$WEBHOOK_MODE" = "AZURE_SERVICE_BUS" ] || [ "$WEBHOOK_MODE" = "2" ]; then
    WEBHOOK_MODE="AZURE_SERVICE_BUS"
    save_val "webhook_mode" "AZURE_SERVICE_BUS"
    AZURE_SB_CONN_STRING=$(prompt_secret "azure_sb_conn_string" "Azure Service Bus Connection String" "")
    AZURE_SB_QUEUE_NAME=$(prompt_val "azure_sb_queue_name" "Azure Service Bus Queue Name" "")
else
    WEBHOOK_MODE="SQS"
    save_val "webhook_mode" "SQS"
    SQS_ACCESS_KEY=$(prompt_secret "sqs_access_key" "SQS Access Key" "")
    SQS_SECRET_KEY=$(prompt_secret "sqs_secret_key" "SQS Secret Key" "")
    SQS_QUEUE_URL=$(prompt_val "sqs_queue_url" "SQS Queue URL" "")
    SQS_REGION=$(prompt_val "sqs_region" "SQS Region" "ap-south-1")
fi

# ── Auth ──
printf "\n${BOLD}--- Authentication ---${NC}\n"
AUTH_KEY=$(prompt_secret "auth_key" "API Auth Key (Basic ...)" "")

# ── Server / Paths / CORS ──
printf "\n${BOLD}--- Server & Deployment ---${NC}\n"
API_SERVER_IP=$(prompt_val "api_server_ip" "API Server Public IP or DNS" "")
HOST_BASE_PATH=$(prompt_val "host_base_path" "Host base path" "/home/ubuntu/digio-ckyc")
HOST_LOG_PATH=$(prompt_val "host_log_path" "Host log path" "/var/logs/digio-ckyc")
printf "\n  ${YELLOW}Enter allowed origins (comma-separated). API server will be auto-added.${NC}\n" >&2
EXTRA_CORS_ORIGINS=$(prompt_val "extra_cors_origins" "Additional CORS origins (e.g. https://app.example.com)" "")


# ── Scheduler ──
printf "\n${BOLD}--- Scheduler ---${NC}\n"
UPLOAD_BATCH=$(prompt_val "upload_batch" "Upload Batch Size" "10")
DOWNLOAD_BATCH=$(prompt_val "download_batch" "Download Batch Size" "10")
if [ "$DIGIO_ENV" = "PROD" ]; then
    INTERVAL_DEFAULT="3600"
else
    INTERVAL_DEFAULT="30"
fi
UPLOAD_INTERVAL=$(prompt_val "upload_interval" "Upload Interval (seconds)" "$INTERVAL_DEFAULT")
DOWNLOAD_INTERVAL=$(prompt_val "download_interval" "Download Interval (seconds)" "$INTERVAL_DEFAULT")



# ═══════════════════════════════════════════
# Key Generation
# ═══════════════════════════════════════════
printf "\n${BOLD}--- Key Generation ---${NC}\n"

KEYS_DIR="$OUTPUT_DIR/.keys-tmp"
mkdir -p "$KEYS_DIR"

# ── CKYC Keys (RSA Keystore .jks + .cer) ──
CKYC_KEY_MODE=$(prompt_val "ckyc_key_mode" "CKYC keys: 'generate' new or 'path' to existing" "generate")
if [ "$CKYC_KEY_MODE" = "path" ]; then
    CKYC_JKS_PATH=$(prompt_val "ckyc_jks_path" "Path to private_key.jks" "")
    KEYSTORE_PASSWORD=$(prompt_secret "keystore_password" "Keystore Password" "")

    # Validate JKS path
    if [ ! -f "$CKYC_JKS_PATH" ]; then
        printf "  ${RED}Error: File not found: %s${NC}\n" "$CKYC_JKS_PATH"
        exit 1
    fi

    # Auto-extract alias from JKS
    DETECTED_ALIAS=$(keytool -list -keystore "$CKYC_JKS_PATH" -storepass "$KEYSTORE_PASSWORD" -storetype JKS 2>/dev/null \
        | grep "PrivateKeyEntry" | head -1 | cut -d',' -f1 | xargs)
    if [ -n "$DETECTED_ALIAS" ]; then
        printf "  ${GREEN}Detected key alias from JKS: ${BOLD}%s${NC}\n" "$DETECTED_ALIAS"
        KEY_ALIAS=$(prompt_val "key_alias" "Key Alias" "$DETECTED_ALIAS")
    else
        printf "  ${YELLOW}Could not auto-detect alias (wrong password or empty keystore?)${NC}\n"
        KEY_ALIAS=$(prompt_val "key_alias" "Key Alias" "")
    fi

    CKYC_CER_PATH=$(prompt_val "ckyc_cer_path" "Path to public_key.cer (blank to export from JKS)" "")

    if [ -n "$CKYC_CER_PATH" ]; then
        if [ ! -f "$CKYC_CER_PATH" ]; then
            printf "  ${RED}Error: File not found: %s${NC}\n" "$CKYC_CER_PATH"
            exit 1
        fi
        cp "$CKYC_CER_PATH" "$KEYS_DIR/public_key.cer"
    else
        # Export .cer from the provided JKS
        printf "  ${YELLOW}Exporting public_key.cer from JKS...${NC}\n"
        keytool -exportcert \
            -alias "$KEY_ALIAS" \
            -keystore "$CKYC_JKS_PATH" \
            -storepass "$KEYSTORE_PASSWORD" \
            -file "$KEYS_DIR/public_key.cer" \
            -rfc 2>/dev/null
        printf "  ${GREEN}Exported public_key.cer from keystore.${NC}\n"
    fi

    cp "$CKYC_JKS_PATH" "$KEYS_DIR/private_key.jks"
    printf "  ${GREEN}Copied existing CKYC keys.${NC}\n"
    GENERATE_CKYC_KEYS="path"
elif [ "$CKYC_KEY_MODE" = "generate" ]; then
    KEYSTORE_PASSWORD=$(prompt_secret "keystore_password" "Keystore Password" "")
    KEY_ALIAS=$(prompt_val "key_alias" "Key Alias" "")
    CKYC_KEY_SIZE=$(prompt_val "ckyc_key_size" "RSA Key Size" "2048")
    CKYC_KEY_VALIDITY=$(prompt_val "ckyc_key_validity" "Key Validity (days)" "1825")
    CKYC_KEY_CN=$(prompt_val "ckyc_key_cn" "Common Name (CN) for certificate" "$ORG_NAME")

    printf "\n  ${YELLOW}Generating CKYC RSA keystore...${NC}\n"

    # Generate JKS keystore with RSA keypair
    keytool -genkeypair \
        -alias "$KEY_ALIAS" \
        -keyalg RSA \
        -keysize "$CKYC_KEY_SIZE" \
        -validity "$CKYC_KEY_VALIDITY" \
        -keystore "$KEYS_DIR/private_key.jks" \
        -storepass "$KEYSTORE_PASSWORD" \
        -keypass "$KEYSTORE_PASSWORD" \
        -dname "CN=$CKYC_KEY_CN, OU=CKYC, O=$ORG_NAME, L=India, ST=India, C=IN" \
        -storetype JKS 2>/dev/null

    # Export public key as .cer (X.509 certificate)
    keytool -exportcert \
        -alias "$KEY_ALIAS" \
        -keystore "$KEYS_DIR/private_key.jks" \
        -storepass "$KEYSTORE_PASSWORD" \
        -file "$KEYS_DIR/public_key.cer" \
        -rfc 2>/dev/null

    printf "  ${GREEN}CKYC keys generated successfully.${NC}\n"
    GENERATE_CKYC_KEYS="generate"
else
    KEYSTORE_PASSWORD=$(prompt_secret "keystore_password" "Keystore Password (for config)" "")
    KEY_ALIAS=$(prompt_val "key_alias" "Key Alias (for config)" "")
    printf "  ${YELLOW}Skipping CKYC keys. Place your own keys in ckyc-keys/ directory.${NC}\n"
    GENERATE_CKYC_KEYS="skip"
fi

# ── JWT Keys (EC P-256 for ES256) ──
JWT_KEY_MODE=$(prompt_val "jwt_key_mode" "JWT keys: 'generate' new or 'path' to existing" "generate")
if [ "$JWT_KEY_MODE" = "path" ]; then
    JWT_PRIVATE_PATH=$(prompt_val "jwt_private_path" "Path to JWT private.pem" "")
    JWT_PUBLIC_PATH=$(prompt_val "jwt_public_path" "Path to JWT public.pem" "")

    if [ ! -f "$JWT_PRIVATE_PATH" ]; then
        printf "  ${RED}Error: File not found: %s${NC}\n" "$JWT_PRIVATE_PATH"
        exit 1
    fi
    if [ ! -f "$JWT_PUBLIC_PATH" ]; then
        printf "  ${RED}Error: File not found: %s${NC}\n" "$JWT_PUBLIC_PATH"
        exit 1
    fi

    cp "$JWT_PRIVATE_PATH" "$KEYS_DIR/jwt-private.pem"
    cp "$JWT_PUBLIC_PATH" "$KEYS_DIR/jwt-public.pem"
    printf "  ${GREEN}Copied existing JWT keys.${NC}\n"
    GENERATE_JWT_KEYS="path"
elif [ "$JWT_KEY_MODE" = "generate" ]; then
    printf "\n  ${YELLOW}Generating JWT EC P-256 key pair...${NC}\n"

    # Generate EC private key in PKCS8 PEM format
    openssl ecparam -genkey -name prime256v1 -noout 2>/dev/null | \
        openssl pkcs8 -topk8 -nocrypt -out "$KEYS_DIR/jwt-private.pem" 2>/dev/null

    # Extract public key
    openssl ec -in "$KEYS_DIR/jwt-private.pem" -pubout -out "$KEYS_DIR/jwt-public.pem" 2>/dev/null

    printf "  ${GREEN}JWT keys generated successfully.${NC}\n"
    GENERATE_JWT_KEYS="generate"
else
    printf "  ${YELLOW}Skipping JWT keys. Place your own keys in jwt-keys/ directory.${NC}\n"
    GENERATE_JWT_KEYS="skip"
fi

# ═══════════════════════════════════════════
# Generate deployment files
# ═══════════════════════════════════════════
rm -rf "$OUTPUT_DIR/api-server" "$OUTPUT_DIR/sftp-server"
rm -f "$OUTPUT_DIR/digio-ckyc-api-server.zip" "$OUTPUT_DIR/digio-ckyc-sftp-server.zip"
mkdir -p "$OUTPUT_DIR/api-server/ckyc-keys"
mkdir -p "$OUTPUT_DIR/api-server/jwt-keys"
mkdir -p "$OUTPUT_DIR/sftp-server/ckyc-keys"
mkdir -p "$OUTPUT_DIR/sftp-server/jwt-keys"

# The backend requires ckyc-config.upload-config.storage-path (/app/postgresql/file-storage)
# to be an EXISTING directory when the ckyc_upload feature is enabled, otherwise it fails at
# startup with a (misleading) "storage-path is not configured" error. /app is $HOST_BASE_PATH
# on the host, so ship the directory inside the ZIP -> it exists after unzip.
mkdir -p "$OUTPUT_DIR/api-server/postgresql/file-storage"
mkdir -p "$OUTPUT_DIR/sftp-server/postgresql/file-storage"
: > "$OUTPUT_DIR/api-server/postgresql/file-storage/.keep"
: > "$OUTPUT_DIR/sftp-server/postgresql/file-storage/.keep"

# --- Helper: generate ckyc-properties.yml ---
generate_properties() {
    local server_type="$1"
    local use_api="false"
    local use_sftp="false"
    [ "$server_type" = "api" ] && use_api="true"
    [ "$server_type" = "sftp" ] && use_sftp="true"

    cat <<YAMLEOF
ckyc-config:
  fi-code: $FI_CODE
  enabled-feature: $ENABLED_FEATURES
  ckyc-public-key: /app/ckyc-keys/public_key.cer
  digio-env: $DIGIO_ENV
  branch-code: $BRANCH_CODE
  region-code: $REGION_CODE
  user-id: $USER_ID
  checker-id: $CHECKER_ID
  use-sftp-service: $use_sftp
  use-api-service: $use_api
  keystore:
    keystore-configuration:
      key-alias: $KEY_ALIAS
      keystore-password: $KEYSTORE_PASSWORD
      keystore-path: /app/ckyc-keys/private_key.jks
      signature-method: http://www.w3.org/2000/09/xmldsig#rsa-sha1
  upload-config:
    storage-path: /app/postgresql/file-storage

app:
  database-config:
    url: jdbc:postgresql://$DB_HOST:$DB_PORT/$DB_NAME
    username: $DB_USERNAME
    password: $DB_PASSWORD

encryption:
  enabled: false
  secretKey: "1234567890123456"
  mode: AES

jwt:
  public-key: /app/jwt-keys/public.pem
  private-key: /app/jwt-keys/private.pem
  secure: true
  expiration-ms: 3600000

YAMLEOF

    # Storage section
    if [ "$STORAGE_MODE" = "AZURE_BLOB" ]; then
        cat <<YAMLEOF
storage:
  mode: AZURE_BLOB
  azure-blob:
    connection-string: $AZURE_BLOB_CONN_STRING
    container-name: $AZURE_BLOB_CONTAINER
YAMLEOF
    else
        cat <<YAMLEOF
storage:
  mode: S3
  s3:
    cred-id: $S3_CRED_ID
    secret-key: $S3_SECRET_KEY
    region: $S3_REGION
    bucket-name: $S3_BUCKET
YAMLEOF
    fi

    # Webhook section
    if [ "$WEBHOOK_MODE" = "AZURE_SERVICE_BUS" ]; then
        cat <<YAMLEOF

webhook:
  mode: AZURE_SERVICE_BUS
  azure-service-bus:
    connection-string: $AZURE_SB_CONN_STRING
    queue-name: $AZURE_SB_QUEUE_NAME
YAMLEOF
    else
        cat <<YAMLEOF

webhook:
  mode: SQS
  sqs:
    access-key: $SQS_ACCESS_KEY
    secret-key: $SQS_SECRET_KEY
    queue-url: $SQS_QUEUE_URL
    region: $SQS_REGION
YAMLEOF
    fi

    cat <<YAMLEOF

activity:
  uploadInputBatchSize: $UPLOAD_BATCH
  downloadInputBatchSize: $DOWNLOAD_BATCH
  scheduler:
    upload:
      request-time-interval: $UPLOAD_INTERVAL
    download:
      request-time-interval: $DOWNLOAD_INTERVAL

bulk:
  upload-processor-batch-size: 5
  download-processor-batch-size: 5
  max-csv-entries: 5000

user:
  auth-key: $AUTH_KEY

YAMLEOF

    # CORS section - build origins list
    printf "cors:\n"
    printf "  allowed-origins:\n"
    if is_ip_or_localhost "$API_SERVER_IP"; then
        printf "    - http://%s:4200\n" "$API_SERVER_IP"
        printf "    - https://%s:4200\n" "$API_SERVER_IP"
    else
        printf "    - http://%s\n" "$API_SERVER_IP"
        printf "    - https://%s\n" "$API_SERVER_IP"
    fi
    if [ -n "$EXTRA_CORS_ORIGINS" ]; then
        echo "$EXTRA_CORS_ORIGINS" | tr ',' '\n' | while read -r origin; do
            origin=$(echo "$origin" | xargs)
            [ -n "$origin" ] && printf "    - %s\n" "$origin"
        done
    fi
}

# --- Helper: check if value is an IP or localhost (needs port) ---
is_ip_or_localhost() {
    case "$1" in
        localhost) return 0 ;;
        *[!0-9.]*) return 1 ;;  # contains non-numeric chars — DNS
        *) return 0 ;;           # pure digits and dots — IP
    esac
}

# --- Helper: build API_URL (add port only for IPs/localhost, not DNS) ---
build_api_url() {
    if is_ip_or_localhost "$API_SERVER_IP"; then
        echo "http://$API_SERVER_IP:1423/digio-ckyc"
    else
        echo "http://$API_SERVER_IP/digio-ckyc"
    fi
}

# --- Generate docker-compose for API server ---
generate_api_compose() {
    local api_url
    api_url=$(build_api_url)
    cat <<COMPEOF
services:
  axon-ckyc:
    image: $BACKEND_IMAGE
    ports:
      - "1423:1423"
    environment:
      - TZ=Asia/Kolkata
    volumes:
      - $HOST_BASE_PATH:/app/
      - $HOST_LOG_PATH:/var/logs/
    restart: unless-stopped
    networks:
      - monitoring

  digi-ckyc-ui:
    image: $UI_IMAGE
    ports:
      # UI container serves via nginx on port 80; expose it on host 4200.
      - "4200:80"
    environment:
      - API_URL=$api_url
    restart: unless-stopped
    networks:
      - monitoring

networks:
  monitoring:
    driver: bridge
COMPEOF
}

# --- Generate docker-compose for SFTP server ---
generate_sftp_compose() {
    cat <<COMPEOF
services:
  axon-ckyc:
    image: $BACKEND_IMAGE
    ports:
      - "1423:1423"
    environment:
      - TZ=Asia/Kolkata
    volumes:
      - $HOST_BASE_PATH:/app/
      - $HOST_LOG_PATH:/var/logs/
    restart: unless-stopped
    networks:
      - monitoring

networks:
  monitoring:
    driver: bridge
COMPEOF
}

# --- Generate post-deploy init script ---
generate_init_script() {
    cat <<'INITEOF'
#!/bin/bash
set -e

HOST="${1:-localhost}"
PORT=1423
BASE_URL="http://$HOST:$PORT/digio-ckyc"

echo "============================================"
echo "  DigiCKYC 2.0 — Post-Deployment Init"
echo "============================================"
echo ""
echo "Target: $BASE_URL"
echo ""

echo "Waiting for server to be healthy..."
until curl -sf "$BASE_URL/actuator/health" > /dev/null 2>&1; do
    echo "  ...waiting"
    sleep 5
done
echo "Server is up!"
echo ""

echo "--- Organization Setup ---"
printf "  Organization Name: "; read -r ORG_NAME
printf "  Organization Code: "; read -r ORG_CODE
echo ""

echo "--- Admin User Setup ---"
printf "  Admin Email: "; read -r ADMIN_EMAIL
printf "  Admin Password: "; read -r ADMIN_PASSWORD
printf "  Admin Full Name: "; read -r ADMIN_FULL_NAME
printf "  Admin Phone: "; read -r ADMIN_PHONE
echo ""

echo "Step 1: Initialize Organization..."
curl -sf -X POST "$BASE_URL/org-units/init-org" \
  -H 'Content-Type: application/json' \
  -d "{\"type\":\"INSTITUTION\",\"name\":\"$ORG_NAME\",\"code\":\"$ORG_CODE\"}"
echo ""

echo "Step 2: Initialize Admin User..."
curl -sf -X POST "$BASE_URL/users/init-admin" \
  -H 'Content-Type: application/json' \
  -d "{
    \"username\": \"$ADMIN_EMAIL\",
    \"password\": \"$ADMIN_PASSWORD\",
    \"role_name\": \"ROLE_INSTITUTIONAL_ADMIN\",
    \"org_code\": \"$ORG_CODE\",
    \"full_name\": \"$ADMIN_FULL_NAME\",
    \"email\": \"$ADMIN_EMAIL\",
    \"phone\": \"$ADMIN_PHONE\",
    \"address\": \"India\"
  }"
echo ""

echo ""
echo "Init complete! Login at: http://$HOST:4200"
echo "Use the UI to create Region and Branch org-units."
INITEOF
}

# ═══════════════════════════════════════════
# Write all files
# ═══════════════════════════════════════════

# API Server
generate_properties "api" > "$OUTPUT_DIR/api-server/ckyc-properties.yml"
generate_api_compose > "$OUTPUT_DIR/api-server/docker-compose.yml"
generate_init_script > "$OUTPUT_DIR/api-server/init-setup.sh"
chmod +x "$OUTPUT_DIR/api-server/init-setup.sh"

# SFTP Server
generate_properties "sftp" > "$OUTPUT_DIR/sftp-server/ckyc-properties.yml"
generate_sftp_compose > "$OUTPUT_DIR/sftp-server/docker-compose.yml"

# ── Copy keys into both server directories ──
for server_dir in api-server sftp-server; do
    if [ -f "$KEYS_DIR/private_key.jks" ]; then
        cp "$KEYS_DIR/private_key.jks" "$OUTPUT_DIR/$server_dir/ckyc-keys/"
        cp "$KEYS_DIR/public_key.cer" "$OUTPUT_DIR/$server_dir/ckyc-keys/"
    fi
    if [ -f "$KEYS_DIR/jwt-private.pem" ]; then
        cp "$KEYS_DIR/jwt-private.pem" "$OUTPUT_DIR/$server_dir/jwt-keys/private.pem"
        cp "$KEYS_DIR/jwt-public.pem" "$OUTPUT_DIR/$server_dir/jwt-keys/public.pem"
    fi
done

# ═══════════════════════════════════════════
# Create ZIPs
# ═══════════════════════════════════════════
printf "\n${GREEN}Creating ZIP files...${NC}\n"

cd "$OUTPUT_DIR"
zip -rq "digio-ckyc-api-server.zip" "api-server/"
zip -rq "digio-ckyc-sftp-server.zip" "sftp-server/"

# Clean up temp keys
rm -rf "$KEYS_DIR"

# ═══════════════════════════════════════════
# Print summary
# ═══════════════════════════════════════════
printf "\n${BOLD}============================================${NC}\n"
printf "${GREEN}  Deployment ZIPs created successfully!${NC}\n"
printf "${BOLD}============================================${NC}\n\n"

printf "${BOLD}ZIP Files:${NC}\n"
printf "  ${CYAN}%s/digio-ckyc-api-server.zip${NC}\n" "$OUTPUT_DIR"
printf "  ${CYAN}%s/digio-ckyc-sftp-server.zip${NC}\n" "$OUTPUT_DIR"

printf "\n${BOLD}Config saved to:${NC}\n"
printf "  ${CYAN}%s${NC}\n" "$CONFIG_FILE"
printf "  ${YELLOW}(Saved incrementally — safe even if script was interrupted)${NC}\n"

printf "\n${BOLD}Key Files (included in both ZIPs):${NC}\n"
if [ "$GENERATE_CKYC_KEYS" != "skip" ]; then
    printf "\n"
    if [ "$GENERATE_CKYC_KEYS" = "generate" ]; then
        printf "  ${BOLD}CKYC Keys (newly generated):${NC}\n"
    else
        printf "  ${BOLD}CKYC Keys (copied from provided paths):${NC}\n"
    fi
    printf "    Private Keystore : ${CYAN}<zip>/ckyc-keys/private_key.jks${NC}\n"
    printf "    ${GREEN}${BOLD}Public Key (.cer) : <zip>/ckyc-keys/public_key.cer${NC}\n"
    printf "\n"
    printf "  ${YELLOW}${BOLD}>>> Upload this public key to CKYC India portal <<<${NC}\n"
    printf "  ${YELLOW}    On server: %s/ckyc-keys/public_key.cer${NC}\n" "$HOST_BASE_PATH"
else
    printf "  ${YELLOW}CKYC keys: Not included (place your own in ckyc-keys/)${NC}\n"
fi

if [ "$GENERATE_JWT_KEYS" != "skip" ]; then
    printf "\n"
    if [ "$GENERATE_JWT_KEYS" = "generate" ]; then
        printf "  ${BOLD}JWT Keys (newly generated, EC P-256 / ES256):${NC}\n"
    else
        printf "  ${BOLD}JWT Keys (copied from provided paths):${NC}\n"
    fi
    printf "    Private Key : ${CYAN}<zip>/jwt-keys/private.pem${NC}\n"
    printf "    Public Key  : ${CYAN}<zip>/jwt-keys/public.pem${NC}\n"
else
    printf "  ${YELLOW}JWT keys: Not included (place your own in jwt-keys/)${NC}\n"
fi

printf "\n${BOLD}============================================${NC}\n"
printf "${BOLD}Next Steps:${NC}\n"
printf "  1. Unzip the appropriate ZIP on each server at %s/\n" "$HOST_BASE_PATH"
printf "  2. Upload ${BOLD}public_key.cer${NC} to CKYC India portal\n"
printf "  3. Whitelist both server IPs on CKYC India portal\n"
printf "  4. Run: ${CYAN}docker compose up -d${NC}\n"
printf "  5. Run: ${CYAN}./init-setup.sh${NC} (first time only)\n"
printf "${BOLD}============================================${NC}\n"
printf "\n${YELLOW}Notes:${NC}\n"
printf "  ${YELLOW}- DB Host: the backend runs in a container. If PostgreSQL runs on the${NC}\n"
printf "  ${YELLOW}  SAME host (not in the compose network), the app cannot reach it via${NC}\n"
printf "  ${YELLOW}  'localhost'. On Docker Desktop (Mac/Windows) use 'host.docker.internal';${NC}\n"
printf "  ${YELLOW}  on Linux use the host IP or add the DB as a compose service.${NC}\n"
printf "  ${YELLOW}- UI is exposed on host port 4200 (container nginx :80) -> http://<host>:4200${NC}\n"
printf "  ${YELLOW}- The upload storage dir (postgresql/file-storage) is created inside the ZIP.${NC}\n"