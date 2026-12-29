# Synchronises the localizable files with Tolgee: new keys of the base language are uploaded
# (existing translations in Tolgee are never overwritten), then all languages are downloaded
# and committed. Replaced the former Phrase lane (smf_sync_with_phrase), see README.md.

TOLGEE_DEFAULT_API_URL = 'https://tolgee.sosimple.de'.freeze
TOLGEE_API_KEY_ENV = 'TOLGEE_API_KEY'.freeze
TOLGEE_API_URL_ENV = 'TOLGEE_API_URL'.freeze
TOLGEE_ANDROID_RESOURCE_DIR = 'app/src/main/res'.freeze
TOLGEE_ANDROID_RESOURCE_DIR_KMPP = 'core/src/commonMain/resources/MR'.freeze
TOLGEE_ANDROID_DEFAULT_KEY = 'default'.freeze

private_lane :smf_sync_with_tolgee do |options|
  # Jenkins job parameter skip_tolgee (Jenkins-Pipeline-Commons sets SKIP_TOLGEE)
  if ENV['SKIP_TOLGEE'].to_s.downcase == 'true'
    UI.important('Tolgee sync skipped (SKIP_TOLGEE=true)')
    next
  end

  project_id = options[:project_id]
  raise 'Unable to sync with Tolgee, missing project_id' unless project_id

  languages = options[:languages]
  raise 'Unable to sync with Tolgee, missing languages' if languages.nil? || languages.empty?

  api_key = ENV[options[:api_key_env] || TOLGEE_API_KEY_ENV]
  raise "Tolgee API key is missing! ENV key #{options[:api_key_env] || TOLGEE_API_KEY_ENV}" unless api_key

  client = SmfTolgee::Client.new(
    base_url: options[:api_url] || ENV[TOLGEE_API_URL_ENV] || TOLGEE_DEFAULT_API_URL,
    headers: { 'X-API-Key' => api_key }
  )

  is_apple = [:ios, :macos, :apple].include?(@platform)
  is_kmpp = options[:is_kmpp]

  if is_apple
    base = options[:base]
    raise 'Base is missing for Apple project' unless base
    raise 'Error, missing resource directory. For Apple projects you have to pass a resource directory.' unless options[:resource_dir]

    resource_dir = File.join(smf_workspace_dir, options[:resource_dir])
    upload_dir = File.join(resource_dir, "#{base}.lproj")
    target_dir_for = ->(key) { File.join(resource_dir, "#{key}.lproj") }
    base_key = base
  else
    default_dir = is_kmpp ? TOLGEE_ANDROID_RESOURCE_DIR_KMPP : TOLGEE_ANDROID_RESOURCE_DIR
    resource_dir = File.join(smf_workspace_dir, options[:resource_dir] || default_dir)
    base_dir_name = is_kmpp ? 'base' : 'values'
    upload_dir = File.join(resource_dir, base_dir_name)
    target_dir_for = lambda do |key|
      next File.join(resource_dir, base_dir_name) if key == TOLGEE_ANDROID_DEFAULT_KEY

      File.join(resource_dir, is_kmpp ? key : "values-#{key}")
    end
    base_key = TOLGEE_ANDROID_DEFAULT_KEY
  end
  upload_dir = File.join(smf_workspace_dir, options[:upload_resource_dir]) if options[:upload_resource_dir]

  SmfTolgee.sync(
    client: client,
    project_id: project_id,
    platform: is_apple ? :apple : :android,
    languages: languages,
    base_key: base_key,
    upload_dir: upload_dir,
    target_dir_for: target_dir_for,
    push: options.fetch(:push, true),
    unescape_quotes: is_kmpp ? true : false,
    log: ->(msg) { UI.message(msg) }
  )

  if `git status --porcelain #{resource_dir}`.empty?
    UI.message('Strings are up to date, nothing to commit')
  else
    git_add(path: resource_dir)
    git_commit(path: resource_dir, message: options[:commit_message] || 'Updated strings from Tolgee')
  end
end
