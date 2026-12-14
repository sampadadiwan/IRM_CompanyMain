### **Step 1: Generate a Private Key**
```bash
openssl genrsa -out private.key 2048
```
- This generates a 2048-bit RSA private key saved in `private.key`.

---

### **Step 2: Create a Certificate Signing Request (CSR)**
```bash
openssl req -new -key private.key -out request.csr
```
- You will be prompted to enter certificate details like:
    - **Country Name (C):**
    - **State or Province Name (ST):**
    - **Locality Name (L):**
    - **Organization Name (O):**
    - **Organizational Unit Name (OU):**
    - **Common Name (CN):** (e.g., domain name or hostname)
    - **Email Address:**

---

### **Step 3: Generate a Self-Signed Certificate (.cer)**
```bash
openssl x509 -req -days 365 -in request.csr -signkey private.key -out public_certificate.cer
```
- This command generates a `.cer` file named `public_certificate.cer` valid for 365 days.

---

### **Step 4: Convert Private Key and Certificate to PKCS#12 (.p12) Format**
Java KeyStore requires the PKCS#12 format to import keys and certificates.
```bash
openssl pkcs12 -export -inkey private.key -in public_certificate.cer -out keystore.p12 -name myalias -passout pass:yourpassword
```
- Replace `yourpassword` with your desired password.
- `myalias` is the alias for the key entry in the keystore.

---

### **Step 5: Convert PKCS#12 (.p12) to JKS**
Use Java’s `keytool` to convert the `.p12` file into a JKS file:
```bash
keytool -importkeystore -srckeystore keystore.p12 -srcstoretype PKCS12 \
-destkeystore keystore.jks -deststoretype JKS -srcalias myalias \
-destalias myalias -deststorepass yourpassword -srcstorepass yourpassword
```
- Replace `yourpassword` with the password used in Step 4.

---

### **Step 6: Verify the JKS**
To check the contents of the JKS file:
```bash
keytool -list -keystore keystore.jks -storepass yourpassword
```

---

### Summary of Generated Files:
1. **`private.key`** - RSA private key.
2. **`request.csr`** - Certificate Signing Request.
3. **`public_certificate.cer`** - Self-signed certificate.
4. **`keystore.p12`** - PKCS#12 keystore with the private key and certificate.
5. **`keystore.jks`** - Java KeyStore.

public_certificate.cer needs to be uploaded at CKYC Portal.
keystore.jks has to be mentioned in ckyc-properties.yml, along with the password, alias