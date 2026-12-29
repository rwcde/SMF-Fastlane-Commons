require 'net/http'
require 'json'
require 'uri'
require 'securerandom'
require 'tmpdir'
require 'fileutils'
require 'open3'

# Thin Tolgee REST client and sync logic used by the lane `smf_sync_with_tolgee`.
# Only the Ruby standard library plus the `unzip` command line tool are used.
module SmfTolgee
  APPLE_EXPORT_FORMAT = 'APPLE_STRINGS_STRINGSDICT'.freeze
  ANDROID_EXPORT_FORMAT = 'ANDROID_XML'.freeze

  # Minimal HTTP client for the Tolgee v2 API.
  class Client
    def initialize(base_url:, headers:)
      @base = URI(base_url.chomp('/'))
      @headers = headers
    end

    def get_json(path)
      JSON.parse(request(Net::HTTP::Get.new(uri(path))).body)
    end

    # Returns all key names of the project (with their original characters, e.g. dots).
    def key_names(project_id)
      names = []
      page = 0
      loop do
        data = get_json("/v2/projects/#{project_id}/keys?size=1000&page=#{page}")
        names.concat((data.dig('_embedded', 'keys') || []).map { |k| k['name'] })
        page += 1
        break if page >= data.dig('page', 'totalPages').to_i
      end
      names
    end

    # Imports files; existing translations are kept (forceMode KEEP), only new keys are created.
    def import_new_keys(project_id, files, language_tag, tag_new_keys = [])
      params = {
        forceMode: 'KEEP',
        createNewKeys: true,
        convertPlaceholdersToIcu: true,
        overrideKeyDescriptions: false,
        removeOtherKeys: false,
        tagNewKeys: tag_new_keys,
        fileMappings: files.map { |f| { fileName: File.basename(f), languageTag: language_tag } }
      }
      boundary = "----smf#{SecureRandom.hex(12)}"
      body = +''
      body << "--#{boundary}\r\nContent-Disposition: form-data; name=\"params\"\r\n"
      body << "Content-Type: application/json\r\n\r\n#{params.to_json}\r\n"
      files.each do |f|
        body << "--#{boundary}\r\nContent-Disposition: form-data; name=\"files\"; filename=\"#{File.basename(f)}\"\r\n"
        body << "Content-Type: application/octet-stream\r\n\r\n"
        body << File.binread(f).force_encoding('UTF-8') << "\r\n"
      end
      body << "--#{boundary}--\r\n"
      req = Net::HTTP::Post.new(uri("/v2/projects/#{project_id}/single-step-import"))
      req['Content-Type'] = "multipart/form-data; boundary=#{boundary}"
      req.body = body.b
      request(req)
    end

    # Downloads the export of one language as a zip and unpacks it into `target_dir`.
    def export_language(project_id, format, language_tag, target_dir)
      query = URI.encode_www_form(format: format, languages: language_tag, zip: true)
      res = request(Net::HTTP::Get.new(uri("/v2/projects/#{project_id}/export?#{query}")))
      zip = File.join(target_dir, 'export.zip')
      File.binwrite(zip, res.body)
      _out, err, status = Open3.capture3('unzip', '-o', '-q', zip, '-d', target_dir)
      raise "Unable to unpack the Tolgee export: #{err}" unless status.success?

      File.delete(zip)
    end

    private

    def uri(path)
      URI.join("#{@base}/", path.sub(%r{^/}, ''))
    end

    def request(req)
      @headers.each { |k, v| req[k] = v }
      res = Net::HTTP.start(@base.host, @base.port, use_ssl: @base.scheme == 'https',
                            open_timeout: 15, read_timeout: 120) { |http| http.request(req) }
      unless res.is_a?(Net::HTTPSuccess)
        raise "Tolgee #{req.method} #{req.path} failed: HTTP #{res.code} #{res.body.to_s[0, 300]}"
      end

      res
    end
  end

  # Tolgee's Android export replaces characters that are invalid in Android resource names
  # (e.g. dots used by moko-resources) with underscores. Map them back to the original names.
  def self.restore_android_names(xml, original_names)
    mapping = {}
    original_names.each do |name|
      sanitized = name.gsub(/[^A-Za-z0-9_]/, '_')
      mapping[sanitized] = name unless sanitized == name
    end
    return xml if mapping.empty?

    xml.gsub(/(<(?:string|plurals|string-array)\s+name=")([^"]+)(")/) do
      "#{Regexp.last_match(1)}#{mapping.fetch(Regexp.last_match(2), Regexp.last_match(2))}#{Regexp.last_match(3)}"
    end
  end

  # platform: :apple or :android
  # languages: local language key => Tolgee language tag
  # upload_dir: directory with the base language files to push
  # target_dir_for: lambda(local_language_key) => directory to write the language into
  def self.sync(client:, project_id:, platform:, languages:, base_key:, upload_dir:, target_dir_for:,
                push: true, unescape_quotes: false, log: ->(msg) { puts msg })
    base_tag = languages.fetch(base_key) { raise "No Tolgee language for the base '#{base_key}'" }

    if push
      pattern = platform == :apple ? '*.{strings,stringsdict}' : 'strings*.xml'
      files = Dir.glob(File.join(upload_dir, pattern)).sort
      raise "No files to upload in #{upload_dir}" if files.empty?

      log.call("Uploading new keys from #{files.map { |f| File.basename(f) }.join(', ')} (#{base_tag})")
      client.import_new_keys(project_id, files, base_tag)
    end

    names = platform == :android ? client.key_names(project_id) : []
    format = platform == :apple ? APPLE_EXPORT_FORMAT : ANDROID_EXPORT_FORMAT
    written = []
    languages.each do |local_key, tag|
      Dir.mktmpdir('tolgee') do |tmp|
        client.export_language(project_id, format, tag, tmp)
        exported = Dir.glob(File.join(tmp, '**', '*')).select { |f| File.file?(f) }
        if exported.empty?
          log.call("No translations exported for #{tag}, skipping")
          next
        end

        dir = target_dir_for.call(local_key)
        FileUtils.mkdir_p(dir)
        exported.each do |src|
          dest = File.join(dir, File.basename(src))
          content = File.read(src, encoding: 'UTF-8')
          content = restore_android_names(content, names) if platform == :android
          # moko-resources (KMP) shows Android's escaped quotes literally on iOS
          content = content.gsub('\\"', '"') if unescape_quotes
          File.write(dest, content)
          written << dest
        end
        log.call("Wrote #{exported.map { |f| File.basename(f) }.join(', ')} for #{local_key} (#{tag})")
      end
    end
    written
  end
end
