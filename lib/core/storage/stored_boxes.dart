/// Boxes that only hold copies of server data, or preferences: losing one costs
/// a reload or a new sign-in. When the key that wrote them is gone they are
/// emptied (see `HiveVault`).
///
/// `sync_outbox` is not here: it holds work that exists nowhere else, so an
/// unreadable one is kept on disk and the queue goes on in another box.
const rebuildableBoxes = {
  'preferences',
  'cache',
  'lot_context',
  'auth',
  'vehicles',
  'categories',
  'tariffs',
  'monthly_passes',
  'notifications',
  'vehicle_history',
  'parking_settings',
  'logo_cache',
  'held_charges',
  'pending_photos',
};
