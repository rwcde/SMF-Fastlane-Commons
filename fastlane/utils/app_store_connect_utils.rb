# Sign-in at App Store Connect. The lanes only support an API key: sessions of an
# Apple ID expire and need a second factor, which no build can provide.

$APP_STORE_CONNECT_API_KEY_ENV_KEYS = %w[
  APP_STORE_CONNECT_API_KEY_ID
  APP_STORE_CONNECT_API_KEY_ISSUER_ID
  APP_STORE_CONNECT_API_KEY_PATH
].freeze

# The names of the variables that are not set. Jenkins declares them as empty strings
# before the credentials are bound, so an empty value counts as missing.
def smf_missing_app_store_connect_api_key_variables
  $APP_STORE_CONNECT_API_KEY_ENV_KEYS.select { |key| ENV[key].to_s.strip.empty? }
end

# Returns the API key for fastlane actions, or stops the lane if it is not configured.
def smf_app_store_connect_api_key
  missing = smf_missing_app_store_connect_api_key_variables
  unless missing.empty?
    UI.user_error!(
      "The App Store Connect API key is not configured, missing: #{missing.join(', ')}. " \
      "On Jenkins the credentials APP_STORE_CONNECT_API_KEY_ID, APP_STORE_CONNECT_API_KEY_ISSUER_ID " \
      "and APP_STORE_CONNECT_API_KEY_FILE have to exist in the folder of the project."
    )
  end

  UI.message('Using App Store Connect API key for authentication')
  app_store_connect_api_key(
    key_id: ENV['APP_STORE_CONNECT_API_KEY_ID'],
    issuer_id: ENV['APP_STORE_CONNECT_API_KEY_ISSUER_ID'],
    key_filepath: ENV['APP_STORE_CONNECT_API_KEY_PATH'],
    duration: 1200
  )
end
