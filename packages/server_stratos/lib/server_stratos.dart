/// Stratos Media Server implementation over its native `/api/v1` contract.
///
/// Stratos answers are translated into the Jellyfin-shaped maps the rest of
/// Moonfin reads, so screens and view models stay server-agnostic.
library;

export 'src/stratos_artwork_auth.dart';
export 'src/stratos_media_server_client.dart';
export 'src/stratos_session.dart';
export 'src/stratos_session_interceptor.dart';
export 'src/api/stratos_auth_api.dart';
export 'src/api/stratos_image_api.dart';
export 'src/api/stratos_items_api.dart';
export 'src/api/stratos_live_tv_api.dart';
export 'src/api/stratos_misc_apis.dart';
export 'src/api/stratos_playback_api.dart';
export 'src/api/stratos_profiles_api.dart';
export 'src/api/stratos_system_api.dart';
export 'src/api/stratos_user_library_api.dart';
export 'src/api/stratos_user_views_api.dart';
export 'src/api/stratos_users_api.dart';
export 'src/mappers/stratos_item_mapper.dart';
export 'src/mappers/stratos_library_mapper.dart';
