# Tolgee Synchronisation

## Overview

The lane `smf_sync_with_tolgee` synchronises the localizable files with
[Tolgee](https://tolgee.io) (internal instance `https://tolgee.sosimple.de`, reachable from the
build nodes in the office network). It replaced the former Phrase lane `smf_sync_with_phrase` (removed,
RWCIT-2135) and took over its directory options.

1. **Upload:** all files of the base language (Android: `values/strings*.xml`, KMP:
   `base/strings*.xml`, Apple: `<base>.lproj/*.strings`) are imported with `forceMode: KEEP`.
   New keys are created, existing keys and translations in Tolgee are **never** overwritten.
   Placeholders are converted to ICU (`%1$s`/`%@` → `{0}`).
2. **Download:** every language of `languages` is exported (Android: `ANDROID_XML`, Apple:
   `APPLE_STRINGS_STRINGSDICT`) and written into its locale folder.
3. **Commit:** if anything changed, the resource directory is committed with
   `Updated strings from Tolgee`.

Only the Ruby standard library and the `unzip` command are used, no Tolgee CLI or gem.

## Parameters

| Parameter | Type | Required | Description |
|:--|:--|:--|:--|
| `project_id` | Integer | yes | Numeric Tolgee project id (Projects → URL `/projects/<id>`). |
| `languages` | Hash | yes | Local language key → Tolgee language tag, see examples. |
| `resource_dir` | String | Apple: yes, Android: no | Relative to the project root. Android defaults to `app/src/main/res`, KMP to `core/src/commonMain/resources/MR`. |
| `upload_resource_dir` | String | no | Folder with the base language files, if not the default. |
| `base` | String | Apple: yes | Base locale folder name without `.lproj` (e.g. `Base`, `en`). Must be a key of `languages`. |
| `is_kmpp` | Bool | no | Kotlin Multiplatform with moko-resources (`base`/`<lang>` folders instead of `values`/`values-<lang>`). Escaped quotes (`\"`) are unescaped after the download, as moko-resources shows them literally on iOS. |
| `push` | Bool | no | `false` skips the upload (download only). Default `true`. |
| `commit_message` | String | no | Default `Updated strings from Tolgee`. |
| `api_key_env` | String | no | Name of the environment variable with the API key. Default `TOLGEE_API_KEY`. |
| `api_url` | String | no | Default `ENV['TOLGEE_API_URL']`, then `https://tolgee.sosimple.de`. |

**Skipping the sync:** with `SKIP_TOLGEE=true` in the environment the lane does nothing. In
Jenkins this is the job parameter `skip_tolgee` of `androidApp`/`appleApp` (Jenkins-Pipeline-Commons),
e.g. when Tolgee is unreachable. Without it, an unreachable Tolgee or a wrong key fails the
build (the Phrase lane only printed such errors).

**One base file per project:** all base files are imported into one Tolgee project and exported
as a single file per language (`strings.xml` / `Localizable.strings`). Projects with several base
files (e.g. `strings.xml` and `strings_foo.xml`, or `InfoPlist.strings`) would get them merged;
use separate Tolgee projects or namespaces there.

The API key (project API key `tgpak_…` or personal access token `tgpat_…`) needs the scopes
`keys.view`, `keys.create`, `translations.view` and `translations.edit` (import) for the project.
In Jenkins it is bound as `TOLGEE_API_KEY`.

### Android example

The key `default` is the folder `values` (KMP: `base`) and is uploaded.

```ruby
smf_sync_with_tolgee(
  project_id: 7,
  languages: { 'default' => 'en', 'de' => 'de', 'tr' => 'tr' }
)
```

### KMP example (moko-resources)

```ruby
smf_sync_with_tolgee(
  project_id: 8,
  is_kmpp: true,
  resource_dir: 'shared/src/commonMain/moko-resources/MR',
  languages: { 'default' => 'en', 'de' => 'de' }
)
```

### Apple example

```ruby
smf_sync_with_tolgee(
  project_id: 6,
  base: 'Base',
  resource_dir: 'Resources',
  languages: { 'Base' => 'en', 'de' => 'de', 'pl' => 'pl' }
)
```

## Notes

- **Key names:** Tolgee's Android export replaces characters that are invalid in Android
  resource names (e.g. the dots used by moko-resources: `alert.dismiss`) with underscores. The
  lane maps them back to the names stored in Tolgee.
- **First sync:** the export is formatted by Tolgee (2-space indentation, positional
  placeholders `%1$s`, header). Expect one larger formatting-only commit, then only real
  changes.
- **Android quotes:** unescaped `"` in `strings.xml` are removed by Android's (and Tolgee's)
  parser. This only matters for new keys; escape quotes as `\"` in the source.
