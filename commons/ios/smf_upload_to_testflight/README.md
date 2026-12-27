# smf_upload_to_testflight

This lane uploads the build to Testflight using Pilot's lane *upload_to_testflight*.

## Authentication

This lane needs an App Store Connect API key. The following environment variables have to be set, otherwise the lane stops with an error:

- `APP_STORE_CONNECT_API_KEY_ID`
- `APP_STORE_CONNECT_API_KEY_ISSUER_ID`
- `APP_STORE_CONNECT_API_KEY_PATH`

### Example
Upload the build to Testflight.
```
smf_upload_to_testflight(
    build_variant: "alpha",                     # The currently building build variant
    itc_team_id: '',                            # ID of your App Store Connect team
    itc_apple_id: '',                           # Apple ID property in the App Information section in App Store Connect
    skip_waiting_for_build_processing: false    # Optional, by default it is false.,
    slack_channel: "ci_error_log",              # Channel name to log errors and warnings to
    app_identifier: "",                         # The apps idnetifier
    upload_itc: true                            # should the app be uploaded to itunes
)
``` 