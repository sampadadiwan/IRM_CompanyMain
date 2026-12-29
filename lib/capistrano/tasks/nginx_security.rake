# nginx security patching for the app servers (roles :app).
#
#   bundle exec cap staging_in nginx:security_audit     # read-only report
#   bundle exec cap staging_in nginx:security_upgrade   # audit, then patch nginx only
#
# Why a dedicated task instead of `apt upgrade` everywhere:
# - Fixes come from Ubuntu's -security pocket as a backport onto the distro
#   version (noble: 1.24.0-2ubuntu7.x), not as upstream 1.30.x. On a release
#   past standard support (focal and older) they arrive only via Ubuntu Pro
#   ESM (esm-infra), and nginx.org's focal repo stops at 1.28.0 — the audit
#   flags that case. Don't trust the Packer source-AMI filter for the OS; the
#   audit prints what the box actually runs.
# - A blanket upgrade would also move every other package (Ruby build deps,
#   pdftk, ...), and on the DB boxes MySQL/Redis/ES. This touches only the
#   installed nginx packages, on the app role only.
#
# Upgrading the binary needs a restart (a reload keeps the old binary running).
# nginx -t gates it, so a broken install never takes the running server down.
namespace :nginx do
  # Features each Nov-2026 nginx CVE needs (nginx.org advisories). Config lines
  # matching none of these mean only the minor, hard-to-reach issues apply.
  nginx_cve_exposure = {
    "listen ... http2 / http2 on (CVE-2026-123007, -123633)" => /^\s*(listen\s[^;]*\bhttp2\b|http2\s+on\b)/,
    "TLS listener (CVE-2026-118899)" => /^\s*listen\s[^;]*\bssl\b/,
    "HTTP/3 / QUIC (CVE-2026-121810)" => /^\s*(listen\s[^;]*\bquic\b|http3\s+on\b)/,
    "mail {} block (CVE-2026-113425)" => /^\s*mail\s*\{/,
    "stream {} block (CVE-2026-120967, -123640)" => /^\s*stream\s*\{/,
    "resolver (CVE-2026-123634)" => /^\s*resolver\s/,
    "alias (with try_files: CVE-2026-125283)" => /^\s*alias\s/,
    "proxy_protocol (CVE-2026-120993)" => /\bproxy_protocol\b/
  }.freeze

  nginx_packages_cmd = "dpkg-query -W -f='${Package} ${Status}\\n' 'nginx*' 'libnginx-mod-*' 2>/dev/null " \
                       "| awk '/install ok installed/{print $1}' | xargs"

  # Run via instance_exec inside `on roles(...)` so capture/info/warn hit the
  # SSHKit backend — a plain .call would bind them to main.
  nginx_audit = lambda do |host_label|
    version = capture(:sudo, "nginx -v 2>&1", raise_on_non_zero_exit: false).strip
    info "[#{host_label}] #{version}"
    info "[#{host_label}] OS: #{capture('lsb_release -ds 2>/dev/null || cat /etc/os-release | head -1').strip}"

    policy = capture("apt-cache policy nginx-core nginx 2>/dev/null | grep -E '^[a-z]|Installed|Candidate'",
                     raise_on_non_zero_exit: false)
    policy.each_line { |l| info "[#{host_label}]   #{l.rstrip}" }

    # ESM only matters on releases past standard support; on a supported LTS
    # nginx (main) gets fixes from <codename>-security with no subscription.
    codename = capture(". /etc/os-release && echo \"$VERSION_CODENAME\"", raise_on_non_zero_exit: false).strip
    needs_esm = %w[xenial bionic focal].include?(codename)
    pro = capture("sudo pro status 2>/dev/null | grep -E '^esm-infra' || true", raise_on_non_zero_exit: false).strip
    esm_on = pro.match?(/esm-infra\s+yes\s+enabled/)
    if !needs_esm
      info "[#{host_label}] #{codename} is in standard support — nginx fixes arrive via #{codename}-security, no ESM needed"
    elsif esm_on
      info "[#{host_label}] Ubuntu Pro: #{pro}"
    else
      warn "[#{host_label}] #{codename} is past standard support and Ubuntu Pro ESM is NOT enabled — apt cannot deliver nginx security fixes"
    end

    # Whole-system policy, not nginx's version table: an installed version that
    # came from -updates lists no -security line even when the pocket is fine.
    security_pocket = capture("apt-cache policy 2>/dev/null | grep -c -- '#{codename}-security/main' || true").strip.to_i.positive?
    warn "[#{host_label}] no #{codename}-security/main apt source configured — security fixes cannot arrive" unless security_pocket

    # nginx -T dumps the effective config (all includes); strip comments first.
    config = capture(:sudo, "nginx -T 2>/dev/null", raise_on_non_zero_exit: false)
             .lines.map { |l| l.sub(/#.*/, "") }.join
    hits = nginx_cve_exposure.select { |_, re| config.match?(re) }
    if hits.empty?
      info "[#{host_label}] Exposure: none of the CVE preconditions are in the running config"
    else
      hits.each_key { |label| warn "[#{host_label}] EXPOSED: #{label}" }
    end

    { version: version, needs_esm: needs_esm, esm: esm_on, codename: codename, exposed: hits.keys }
  end

  desc "Read-only: nginx version, apt candidate, Ubuntu Pro ESM status and CVE exposure on each app server"
  task :security_audit do
    on roles(:app) do |host|
      instance_exec(host.hostname, &nginx_audit)
    end
  end

  desc "Audit, then upgrade ONLY the installed nginx packages, nginx -t, restart and verify. One server at a time."
  task :security_upgrade do
    on roles(:app), in: :sequence, wait: 10 do |host|
      label = host.hostname
      before = instance_exec(label, &nginx_audit)

      packages = capture(nginx_packages_cmd).strip
      raise "[#{label}] no installed nginx packages found" if packages.empty?

      info "[#{label}] apt-get update (package lists only)"
      execute :sudo, "DEBIAN_FRONTEND=noninteractive apt-get update -qq"

      # Simulate first: if nothing would change, stop without restarting.
      sim = capture(:sudo, "apt-get -s install --only-upgrade #{packages}")
      if sim.match?(/^Inst /)
        sim.scan(/^Inst .*$/).each { |l| info "[#{label}]   #{l}" }
      else
        warn "[#{label}] No newer nginx package available from the configured repos — nothing upgraded."
        if before[:needs_esm] && !before[:esm]
          warn "[#{label}] Enable Ubuntu Pro ESM (sudo pro attach <token>; sudo pro enable esm-infra), then rerun."
        else
          warn "[#{label}] Ubuntu has not published a fixed #{before[:codename]} nginx yet — rerun once the USN is out."
        end
        next
      end

      # --only-upgrade: never installs anything new. Keep our config files
      # (sites-available/IRM_*) if the package ships a changed default.
      execute :sudo, "DEBIAN_FRONTEND=noninteractive apt-get install -y --only-upgrade " \
                     "-o Dpkg::Options::=--force-confold -o Dpkg::Options::=--force-confdef #{packages}"

      execute :sudo, "nginx -t"
      # Where irm-rs serves, nginx stays stopped: the patch is for the day it takes over again
      if test("[ -f /home/ubuntu/irm-rs/nginx_off ]")
        info "[#{label}] nginx is stopped (irm-rs serves): patched, not restarted"
      else
        execute :sudo, "systemctl restart nginx"
        execute :sudo, "systemctl is-active nginx"
      end

      # Any HTTP answer below 500 proves nginx → puma is serving (the default
      # server may 301/403/404 for Host: localhost; 000 or 5xx is a failure).
      code = capture("curl -s -o /dev/null -w '%{http_code}' --max-time 30 http://localhost/ || true").strip
      raise "[#{label}] nginx answered HTTP #{code} after the upgrade — investigate before the next server" if code == "000" || code.to_i >= 500

      after = capture(:sudo, "nginx -v 2>&1").strip
      info "[#{label}] upgraded: #{before[:version]} -> #{after} (HTTP #{code} on localhost)"
    end
  end
end
