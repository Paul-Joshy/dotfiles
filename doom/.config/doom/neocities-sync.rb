#!/opt/homebrew/opt/ruby/bin/ruby
# neocities-sync.rb LOCAL_DIR (REMOTE_DIR | --root) [--dry-run] [--max-delete N] [--free-delete PREFIX] [--keep PATH or FOLDER/]
#
# Mirror LOCAL_DIR onto your Neocities site: upload new and changed files,
# delete files that no longer exist locally.
#   REMOTE_DIR   mirror into that folder only; nothing outside it is touched
#   --root       mirror the whole site (LOCAL_DIR is the complete site)
# As a guard against a broken build wiping the site, it refuses to delete more
# than --max-delete files (default 10) in one run. Files under a --free-delete
# PREFIX (e.g. a photo folder that follows an album) don't count towards it.
#
# The API key comes from NEOCITIES_API_KEY or the neocities gem's saved config
# (run `neocities list /` once to save one).

require 'neocities'
require 'json'
require 'digest'

$stdout.sync = true   # print progress as it happens, even into a pipe

args = ARGV.dup
dry_run = !args.delete('--dry-run').nil?
root = !args.delete('--root').nil?
max_delete = 10
if (i = args.index('--max-delete'))
  max_delete = Integer(args[i + 1])
  args.slice!(i, 2)
end
keep = []                                  # remote files that live only on the site (e.g. a photo posted from the phone)
while (i = args.index('--keep'))
  keep << args[i + 1].to_s.sub(%r{\A/+}, '')
  args.slice!(i, 2)
end
free_delete = []
while (i = args.index('--free-delete'))
  free_delete << args[i + 1].to_s.sub(%r{\A/+}, '')
  args.slice!(i, 2)
end
local, remote = args
remote = remote.to_s.gsub(%r{\A/+|/+\z}, '')
abort 'usage: neocities-sync.rb LOCAL_DIR (REMOTE_DIR | --root) [--dry-run] [--max-delete N]' if local.nil? || !File.directory?(local)
abort 'give a folder such as "posts", or --root for the whole site' if remote.empty? && !root
abort 'give either a folder or --root, not both' if root && !remote.empty?

config = File.join(Dir.home, 'Library', 'Application Support', 'neocities', 'config.json')
key = ENV['NEOCITIES_API_KEY'] || (JSON.parse(File.read(config))['API_KEY'] rescue nil)
abort 'No Neocities API key. Run `neocities list /` once to save one.' if key.nil? || key.strip.empty?
client = Neocities::Client.new(api_key: key.strip)

prefix = root ? '' : "#{remote}/"

# What's on the site now (in REMOTE_DIR, or everywhere)
listing = client.list(root ? nil : remote)
abort "Neocities: #{listing[:message]}" unless listing[:result] == 'success'
on_site = {}
listing[:files].each do |f|
  next if f[:is_directory]
  next unless f[:path].start_with?(prefix)
  on_site[f[:path]] = f[:sha1_hash]
end

# What should be there: every local file except dotfiles
wanted = {}
Dir.glob('**/*', base: local).sort.each do |rel|
  path = File.join(local, rel)
  next if File.directory?(path)
  next if rel.split('/').any? { |part| part.start_with?('.') }
  wanted["#{prefix}#{rel}"] = path
end

uploads = wanted.reject { |rpath, path| on_site[rpath] == Digest::SHA1.file(path).hexdigest }
# a --keep ending in / keeps everything under that folder (e.g. now/food/)
deletes = (on_site.keys - wanted.keys - keep).reject { |rpath| keep.any? { |k| k.end_with?('/') && rpath.start_with?(k) } }

counted = deletes.reject { |rpath| free_delete.any? { |pre| !pre.empty? && rpath.start_with?(pre) } }
if counted.size > max_delete
  counted.each { |rpath| warn "  would delete #{rpath}" }
  abort "Refusing to delete #{counted.size} files (limit #{max_delete}). If that's intended, run with --max-delete #{counted.size}."
end

puts "plan: #{uploads.size} uploads, #{deletes.size} deletions"
failed = false
uploads.each do |rpath, path|
  puts "#{dry_run ? 'would upload' : 'upload'}  #{rpath}"
  next if dry_run
  res = client.upload(path, rpath)
  next if res[:result] == 'success' || res[:error_type] == 'file_exists'
  warn "  failed: #{res[:message]}"
  failed = true
end

unless deletes.empty?
  deletes.each { |rpath| puts "#{dry_run ? 'would delete' : 'delete'}  #{rpath}" }
  unless dry_run
    res = client.delete(*deletes)
    unless res[:result] == 'success'
      warn "  delete failed: #{res[:message]}"
      failed = true
    end
  end
end

puts "#{uploads.size} uploaded, #{deletes.size} deleted, #{wanted.size - uploads.size} unchanged#{dry_run ? ' (dry run)' : ''}"
exit(failed ? 1 : 0)
