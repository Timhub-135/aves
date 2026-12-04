import 'package:sqflite/sqflite.dart';

class SqfliteLocalMediaDbSchema {
  static const entryTable = 'entry';
  static const dateTakenTable = 'dateTaken';
  static const metadataTable = 'metadata';
  static const addressTable = 'address';
  static const favouriteTable = 'favourites';
  static const coverTable = 'covers';
  static const dynamicAlbumTable = 'dynamicAlbums';
  static const vaultTable = 'vaults';
  static const trashTable = 'trash';
  static const videoPlaybackTable = 'videoPlayback';
  static const debugTable = 'debug';
  static const aiLabelTable = 'aiLabel';
  static const tagOverrideTable = 'tagOverride';
  static const aiJobTable = 'aiJob';
  static const aiJobItemTable = 'aiJobItem';

  static const allTables = [
    entryTable,
    dateTakenTable,
    metadataTable,
    addressTable,
    favouriteTable,
    coverTable,
    dynamicAlbumTable,
    vaultTable,
    trashTable,
    videoPlaybackTable,
    debugTable,
    aiLabelTable,
    tagOverrideTable,
    aiJobTable,
    aiJobItemTable,
  ];

  static Future<void> createLatestVersion(Database db) async {
    await Future.forEach(allTables, (table) => createTable(db, table));
  }

  static Future<void> createTable(Database db, String table) {
    switch (table) {
      case entryTable:
        return db.execute(
          'CREATE TABLE $entryTable('
          'id INTEGER PRIMARY KEY'
          ', contentId INTEGER'
          ', uri TEXT'
          ', path TEXT'
          ', mimeType TEXT'
          ', width INTEGER'
          ', height INTEGER'
          ', rotationDegrees INTEGER'
          ', sizeBytes INTEGER'
          ', title TEXT'
          ', dateAddedSecs INTEGER DEFAULT (strftime(\'%s\',\'now\'))'
          ', dateModifiedMillis INTEGER'
          ', sourceDateTakenMillis INTEGER'
          ', durationMillis INTEGER'
          ', trashed INTEGER DEFAULT 0'
          ', origin INTEGER DEFAULT 0'
          ')',
        );
      case dateTakenTable:
        return db.execute(
          'CREATE TABLE $dateTakenTable('
          'id INTEGER PRIMARY KEY'
          ', dateMillis INTEGER NOT NULL'
          ', timeZoneOffsetMinutes INTEGER'
          ')',
        );
      case metadataTable:
        return db.execute(
          'CREATE TABLE $metadataTable('
          'id INTEGER PRIMARY KEY'
          ', dateMillis INTEGER'
          ', timeZoneOffsetMinutes INTEGER'
          ', flags INTEGER'
          ', latitude REAL'
          ', longitude REAL'
          ', rating INTEGER'
          ', xmpSubjects TEXT'
          ', xmpTitle TEXT'
          ')',
        );
      case addressTable:
        return db.execute(
          'CREATE TABLE $addressTable('
          'id INTEGER PRIMARY KEY'
          ', addressLine TEXT'
          ', countryCode TEXT'
          ', countryName TEXT'
          ', adminArea TEXT'
          ', locality TEXT'
          ')',
        );
      case favouriteTable:
        return db.execute(
          'CREATE TABLE $favouriteTable('
          'id INTEGER PRIMARY KEY'
          ')',
        );
      case coverTable:
        return db.execute(
          'CREATE TABLE $coverTable('
          'filter TEXT PRIMARY KEY'
          ', entryId INTEGER'
          ', packageName TEXT'
          ', color TEXT'
          ')',
        );
      case dynamicAlbumTable:
        return db.execute(
          'CREATE TABLE $dynamicAlbumTable('
          'name TEXT PRIMARY KEY'
          ', filter TEXT'
          ')',
        );
      case vaultTable:
        return db.execute(
          'CREATE TABLE $vaultTable('
          'name TEXT PRIMARY KEY'
          ', autoLock INTEGER'
          ', useBin INTEGER'
          ', lockType TEXT'
          ')',
        );
      case trashTable:
        return db.execute(
          'CREATE TABLE $trashTable('
          'id INTEGER PRIMARY KEY'
          ', path TEXT'
          ', dateMillis INTEGER'
          ')',
        );
      case videoPlaybackTable:
        return db.execute(
          'CREATE TABLE $videoPlaybackTable('
          'id INTEGER PRIMARY KEY'
          ', resumeTimeMillis INTEGER'
          ')',
        );
      case debugTable:
        return db.execute(
          'CREATE TABLE $debugTable('
          'id INTEGER PRIMARY KEY AUTOINCREMENT'
          ', message TEXT'
          ')',
        );
      case aiLabelTable:
        return db.execute(
          'CREATE TABLE $aiLabelTable('
          'entryId INTEGER PRIMARY KEY'
          ', state INTEGER NOT NULL DEFAULT 2'
          ', primaryId TEXT'
          ', tags TEXT'
          ', confidence REAL'
          ', model TEXT'
          ', modelVersion TEXT'
          ', promptVersion INTEGER'
          ', signature TEXT'
          ', attempts INTEGER NOT NULL DEFAULT 0'
          ', lastError TEXT'
          ', updatedAt INTEGER NOT NULL'
          ')',
        );
      case tagOverrideTable:
        return db.execute(
          'CREATE TABLE $tagOverrideTable('
          'entryId INTEGER NOT NULL'
          ', tag TEXT NOT NULL'
          ', op INTEGER NOT NULL'
          ', updatedAt INTEGER NOT NULL'
          ', PRIMARY KEY(entryId, tag)'
          ')',
        );
      case aiJobTable:
        return db.execute(
          'CREATE TABLE $aiJobTable('
          'id INTEGER PRIMARY KEY AUTOINCREMENT'
          ', state INTEGER NOT NULL'
          ', createdAt INTEGER NOT NULL'
          ', updatedAt INTEGER NOT NULL'
          ', total INTEGER NOT NULL'
          ', done INTEGER NOT NULL DEFAULT 0'
          ', failed INTEGER NOT NULL DEFAULT 0'
          ', skipped INTEGER NOT NULL DEFAULT 0'
          ', currentEntryId INTEGER'
          ', error TEXT'
          ')',
        );
      case aiJobItemTable:
        return db.execute(
          'CREATE TABLE $aiJobItemTable('
          'jobId INTEGER NOT NULL'
          ', entryId INTEGER NOT NULL'
          ', orderIndex INTEGER NOT NULL'
          ', state INTEGER NOT NULL'
          ', attempts INTEGER NOT NULL DEFAULT 0'
          ', lastError TEXT'
          ', PRIMARY KEY(jobId, entryId)'
          ')',
        );
      default:
        throw Exception('unknown table=$table');
    }
  }
}
