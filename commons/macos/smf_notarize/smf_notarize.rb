private_lane :smf_notarize do |options|

  should_notarize = options[:should_notarize]

  if should_notarize != true
    UI.message("Notarization is not enabled for this build variant, or the platform is not macOS")
    next
  end

  dmg_path = options[:dmg_path]
  bundle_id = options[:bundle_id]
  asc_provider = options[:asc_provider]
  custom_provider = options[:custom_provider]

  api_key = smf_app_store_connect_api_key

  notarize(
    package: dmg_path,
    bundle_id: bundle_id,
    api_key: api_key,
    asc_provider: custom_provider.nil? ? asc_provider : custom_provider
  )
end