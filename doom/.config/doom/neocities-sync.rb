#!/opt/homebrew/opt/ruby/bin/ruby
# neocities-sync.rb LOCAL_DIR REMOTE_DIR [--dry-run]
#
# Mirror LOCAL_DIR into REMOTE_DIR on your Neocities site: upload new and
# changed files, delete files under REMOTE_DIR that no longer exist locally.
# Nothing outside REMOTE_DIR is ever touched, and REMOTE_DIR can't be the site
# root, so the rest of the site is safe. Used by the blog's publish step.
#
# The API key comes from NEOCITIES_API_KEY or the neocities gem's saved config
# (run `neocities list /` once to save one).

require 'neocities'
require 'json'
require 'digest'

local, remote, *flags = ARGV
dry_run = flags.include?('--dry-run')
remote = remote.to_s.gsub(%r{\A/+|/+\z}, '')
abort 'usage: neocities-sync.rb LOCAL_DIR REMOTE_DIR [--dry-run]' if local.nil? || !File.directory?(local)
abort 'refusing to sync to the site root: give a folder such as "blog"' if remote.empty?

config = File.join(Dir.home, 'Library', 'Application Support', 'neocities', 'config.json')
key = ENV['NEOCITIES_API_KEY'] || (JSON.parse(File.read(config))['API_KEY'] rescue nil)
abort 'No Neocities API key. Run `neocities list /` once to save one.' if key.nil? || key.strip.empty?
client = Neocities::Client.new(api_key: key.strip)

# What's on the site now, under REMOTE_DIR
listing = client.list(remote)
abort "Neocities: #{listing[:message]}" unless listing[:result] == 'success'
on_site = {}
listing[:files].each do |f|
  next if f[:is_directory]
  next unless f[:path].start_with?("#{remote}/")
  on_site[f[:path]] = f[:sha1_hash]
end

# What should be there: every local file except dotfiles
wanted = {}
Dir.glob('**/*', base: local).sort.each do |rel|
  path = File.join(local, rel)
  next if File.directory?(path)
  next if rel.split('/').any? { |part| part.start_with?('.') }
  wanted["#{remote}/#{rel}"] = path
end

uploads = wanted.reject { |rpath, path| on_site[rpath] == Digest::SHA1.file(path).hexdigest }
deletes = on_site.keys - wanted.keys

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
