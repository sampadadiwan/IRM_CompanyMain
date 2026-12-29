# Bootsnap's load-path index, reset on every deploy.
#
# shared/tmp/cache is linked into every release, and Bootsnap never removes old entries from its index
# (tmp/cache/bootsnap/load-path-cache). Each release is a new folder, so each deploy adds ~1,200 folders to it, and
# Bootsnap rewrites the WHOLE file about once per new folder. On staging (2026-12-12) the file held 83 releases and
# was 47 MB: the first boot of the new release, assets:precompile, wrote 48 GB in 6 minutes and looked stuck.
# Starting each deploy without the file keeps it small.
#
# Only the index goes. The compiled-code caches beside it (compile-cache-iseq, compile-cache-yaml) stay: they are
# one small file per source file, so they do not slow a deploy down, and they make the gems load faster.
namespace :bootsnap do
  desc "Delete Bootsnap's load-path index so it does not grow with every release (safe while the app is running)"
  task :clear_load_path_cache do
    on roles(:app) do
      dir = "#{shared_path}/tmp/cache/bootsnap"

      # The pattern also takes the temp copies left behind by a killed deploy. It is quoted so that find matches it,
      # not the shell: the servers run zsh, which cancels a whole command when a glob matches nothing, so
      # `rm -f index index.*.tmp` deleted nothing at all. Running processes hold the index in memory, and Bootsnap
      # rebuilds a missing one, so the live app does not notice.
      execute :find, dir, "-maxdepth", "1", "-name", "'load-path-cache*'", "-delete"
    rescue SSHKit::Command::Failed => e
      # A slow deploy is better than a failed one
      warn "bootsnap: load-path index not cleared on #{host}, continuing — this deploy may be slow. (#{e.message})"
    end
  end
end

# deploy:updated is followed by assets:precompile and migrate, the first boots of the new release
before 'deploy:updated', 'bootsnap:clear_load_path_cache'
