# Google Chrome on the app servers. Every PDF made from a page (FerrumPdf: Jarvis brief and reviews, fund dashboard, commitment,
# financial statements, Support Assistant transcript) is printed by headless Chrome, and no server had it: each download
# ended in a 500, Ferrum::BinaryNotFoundError (staging, Dec 19, 2026).
#
#   bundle exec cap staging_in chrome:status    # read-only: which version each app server has
#   bundle exec cap staging_in chrome:install   # installs it where it is missing; safe to run again
#
# New servers get it from the packer image (appserver.ami.pkr.hcl) and from IRM:setup, which runs chrome:install.
# Google's own package, not Ubuntu's `chromium`: that one is a snap, which is unreliable under a systemd service.
# The package adds Google's apt source, so IRM:apt_update keeps it up to date. No restart is needed: the app looks for it at each PDF.
namespace :chrome do
  desc "Show the Chrome version on each app server (read-only)"
  task :status do
    on roles(:app) do |host|
      info "#{host}: #{test('command -v google-chrome') ? capture('google-chrome --version') : 'Chrome is NOT installed: PDF downloads fail'}"
    end
  end

  desc "Install Google Chrome on the app servers that do not have it"
  task :install do
    on roles(:app) do |host|
      if test("command -v google-chrome")
        info "#{host}: already has #{capture('google-chrome --version')}"
        next
      end

      deb = "/tmp/google-chrome-stable.deb"
      execute :wget, "-q", "-O", deb, "https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb"
      # Refresh the package index first. A server built from an image copied to another region uses that region's
      # Ubuntu mirror but carries the old region's index, so apt finds none of Chrome's dependencies
      # (US DR drill, Dec 24, 2026: "libvulkan1 is not installable")
      execute :sudo, "apt-get -o DPkg::Lock::Timeout=600 update -qq"
      # Waits for the dpkg lock: a freshly booted server's unattended upgrades hold it for some minutes
      execute :sudo, "DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get -o DPkg::Lock::Timeout=600 install -y #{deb}"
      execute :rm, "-f", deb
      # Prints a real page, so a missing library shows up here and not at a user's download
      pdf = "/tmp/chrome_check.pdf"
      execute "google-chrome", "--headless=new", "--disable-gpu", "--print-to-pdf=#{pdf}", "'data:text/html,<p>Chrome check</p>'"
      execute :test, "-s", pdf
      execute :rm, "-f", pdf
      info "#{host}: installed #{capture('google-chrome --version')}"
    end
  end
end
