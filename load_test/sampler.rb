# CPU and memory of each part of the server, read from /proc every 5 seconds while a test runs
class LoadTestSampler
  INTERVAL = 5
  TICKS = Etc.sysconf(Etc::SC_CLK_TCK).to_f

  # parts: name => root pid; a part's children are counted with it (puma workers, taskset's child)
  def initialize(parts, path)
    @parts = parts
    @path = path
    @running = true
  end

  def start
    File.write(@path, "seconds,part,cpu_cores,rss_mb\n")
    @thread = Thread.new { loop_samples }
    self
  end

  def stop
    @running = false
    @thread.join
  end

  private

  def loop_samples
    began = now
    before = ticks_by_part
    last = began
    while @running
      sleep INTERVAL
      current = ticks_by_part
      at = now
      rows = current.map do |part, (ticks, rss)|
        cores = (ticks - before.fetch(part, [ticks]).first) / TICKS / (at - last)
        "#{(at - began).round},#{part},#{[cores, 0].max.round(3)},#{rss.round}\n"
      end
      File.write(@path, rows.join, mode: "a")
      before = current
      last = at
    end
  end

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # part => [cpu ticks, resident MB], summed over the part's process tree
  def ticks_by_part
    stats = Dir.glob("/proc/[0-9]*/stat").filter_map { |file| read_stat(file) }
    children = stats.group_by { |s| s[:ppid] }
    by_pid = stats.index_by { |s| s[:pid] }
    @parts.transform_values do |root|
      tree = [by_pid[root]].compact
      # Grows while it is walked, so grandchildren are reached too
      tree.each { |s| tree.concat(children.fetch(s[:pid], [])) }
      [tree.sum { |s| s[:ticks] }, tree.sum { |s| s[:rss] } / 1024.0]
    end
  end

  # Fields after the ")" that closes the command name: state ppid ... utime(12) stime(13)
  def read_stat(file)
    pid = file.split("/")[2].to_i
    fields = File.read(file).rpartition(")").last.split
    status = File.read("/proc/#{pid}/status")
    { pid:, ppid: fields[1].to_i, ticks: fields[11].to_i + fields[12].to_i, rss: status[/^VmRSS:\s+(\d+)/, 1].to_i }
  rescue SystemCallError
    nil # the process ended between the listing and the read
  end
end
