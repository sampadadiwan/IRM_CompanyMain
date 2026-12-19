# Post-deploy steps — chrome-for-pdfs

PDFs made from a page (Jarvis brief and reviews, fund dashboard, commitment, financial statements, Support Assistant
transcript) are printed by headless Chrome. No server had it, so every one of these downloads failed with a 500. Servers
built from a new packer image, or set up with `cap <env> IRM:setup`, get Chrome by themselves; the running ones need it once.

## production

### install-chrome — Install Chrome on the app servers
```
bundle exec cap <env> chrome:install
bundle exec cap <env> chrome:status
```
It installs only where Chrome is missing and prints a test page. No restart. Done when `chrome:status` shows a version for every app server.

### check-pdf — Download one PDF
Open a fund's dashboard and download its PDF. Done when the file opens.

## staging_in

### check-pdf-staging — Download the Jarvis brief
Chrome was installed on Dec 19, 2026. Ask Jarvis to brief you, then press Download PDF. Done when the file opens.
