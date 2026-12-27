// Read two optional Photos indexes on a background queue. Keep only postings for
// the current PhotoKit snapshot. No database connections stay open during search.
#import <Foundation/Foundation.h>
#import <sqlite3.h>

typedef NSMutableDictionary<NSString *, NSMutableIndexSet *> GRPostings;
typedef NSMutableArray<NSMutableIndexSet *> GRLists;
enum { GRAny, GRPerson, GRText, GRPlace, GRObject, GRPhrase, GRExactPerson, GRExactPlace, GRInfo };
enum { GRFallback, GRUnion, GROnly };

static sqlite3 *grReadOnly(NSString *file) {
  sqlite3 *db = NULL;
  if (sqlite3_open_v2(file.fileSystemRepresentation, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, NULL) !=
          SQLITE_OK ||
      sqlite3_db_readonly(db, "main") != 1 ||
      sqlite3_exec(db, "PRAGMA query_only=ON; PRAGMA trusted_schema=OFF; PRAGMA temp_store=MEMORY; BEGIN",
                   NULL, NULL, NULL) != SQLITE_OK) {
    sqlite3_close(db);
    return NULL;
  }
  sqlite3_busy_timeout(db, 150);
  return db;
}

static BOOL grRead(sqlite3 *db, const char *sql, void (^visit)(sqlite3_stmt *)) {
  sqlite3_stmt *s = NULL;
  if (!db || sqlite3_prepare_v2(db, sql, -1, &s, NULL) != SQLITE_OK)
    return NO;
  int result;
  while ((result = sqlite3_step(s)) == SQLITE_ROW) {
    @autoreleasepool {
      visit(s);
    }
  }
  sqlite3_finalize(s);
  return result == SQLITE_DONE;
}

static NSString *grColumn(sqlite3_stmt *s, int col) {
  const char *value = (const char *)sqlite3_column_text(s, col);
  return value ? [NSString stringWithUTF8String:value] : nil;
}

static NSString *grFold(NSString *value) {
  static NSCharacterSet *separator;
  static NSLocale *locale;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    NSMutableCharacterSet *letters = [NSCharacterSet.alphanumericCharacterSet mutableCopy];
    [letters formUnionWithCharacterSet:NSCharacterSet.nonBaseCharacterSet];
    separator = letters.invertedSet;
  });
  NSString *flat = [value stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch |
                                                     NSWidthInsensitiveSearch
                                              locale:locale]
                       .lowercaseString;
  NSMutableArray *parts = [NSMutableArray new];
  for (NSString *part in [flat componentsSeparatedByCharactersInSet:separator])
    if (part.length)
      [parts addObject:part];
  return [parts componentsJoinedByString:@" "];
}

// One posting per word and field. Alias lexemes can point at several of these
// sets, so tokenization happens once per vocabulary entry, never per photo.
static NSMutableIndexSet *grList(GRPostings *index, NSString *word) {
  NSMutableIndexSet *set = index[word];
  if (!set)
    index[word] = set = [NSMutableIndexSet new];
  return set;
}

static void grWords(GRPostings *index, NSString *value, GRLists *lists, BOOL keepPhrase) {
  if (!value.length)
    return;
  NSString *folded = grFold(value);
  if (!folded.length)
    return;
  if (keepPhrase && [folded containsString:@" "])
    [lists addObject:grList(index, folded)];
  for (NSString *word in [folded componentsSeparatedByString:@" "])
    [lists addObject:grList(index, word)];
}

static void grAdd(GRLists *lists, NSUInteger row) {
  for (NSMutableIndexSet *set in lists)
    [set addIndex:row];
}

@interface GRSearch : NSObject
@property(nonatomic, readonly) NSUInteger namedPeople, namedItems, matchedItems, sceneItems, textItems;
- (instancetype)initWithDirectory:(NSString *)directory identifiers:(NSArray<NSString *> *)identifiers;
- (uint32_t)match:(NSString *)term field:(uint32_t)field mask:(uint8_t *)mask count:(size_t)n;
@end

@implementation GRSearch {
  GRPostings *_fields[GRInfo + 1];
  NSArray<NSString *> *_keys[GRInfo + 1];
  NSUInteger _count;
}

// Follow merges to the surviving identity. Names never come from OCR, captions
// or contacts. Only named identities, plus the explicit Me identity, get aliases.
- (NSDictionary<NSString *, GRLists *> *)people:(sqlite3 *)db rows:(NSDictionary *)rows {
  NSMutableDictionary *people = [NSMutableDictionary new];
  grRead(db,
         "SELECT ZPERSONUUID,ZDISPLAYNAME,ZFULLNAME,ZISMECONFIDENCE FROM ZPERSON "
         "WHERE ZMERGETARGETPERSON IS NULL AND (length(trim(ZDISPLAYNAME))>0 OR "
         "length(trim(ZFULLNAME))>0 OR ZISMECONFIDENCE>=1)",
         ^(sqlite3_stmt *s) {
           NSString *uuid = grColumn(s, 0);
           if (!uuid.length)
             return;
           GRLists *lists = [NSMutableArray new];
           grWords(self->_fields[GRPerson], grColumn(s, 1), lists, YES);
           grWords(self->_fields[GRPerson], grColumn(s, 2), lists, YES);
           if (sqlite3_column_double(s, 3) >= 1) {
             grWords(self->_fields[GRPerson], @"me", lists, YES);
             grWords(self->_fields[GRPerson], @"myself", lists, YES);
           }
           if (lists.count) {
             // Separate identities can share a first or last name.
             [lists addObject:[NSMutableIndexSet new]];
             people[uuid] = lists;
           }
         });
  grRead(db,
         "WITH RECURSIVE identities(id,uuid) AS ("
         "SELECT Z_PK,ZPERSONUUID FROM ZPERSON WHERE ZMERGETARGETPERSON IS NULL UNION "
         "SELECT p.Z_PK,i.uuid FROM ZPERSON p JOIN identities i ON p.ZMERGETARGETPERSON=i.id) "
         "SELECT a.ZUUID,i.uuid FROM ZDETECTEDFACE f JOIN identities i ON i.id=f.ZPERSONFORFACE "
         "JOIN ZASSET a ON a.Z_PK=f.ZASSETFORFACE WHERE f.ZHIDDEN=0 AND f.ZISINTRASH=0 "
         "AND f.ZASSETVISIBLE=1 AND a.ZHIDDEN=0 AND a.ZTRASHEDSTATE=0",
         ^(sqlite3_stmt *s) {
           NSString *person = grColumn(s, 1);
           GRLists *lists = person ? people[person] : nil;
           if (!lists)
             return;
           NSNumber *row = rows[grColumn(s, 0) ?: @""];
           if (row)
             grAdd(lists, row.unsignedIntegerValue);
         });
  return people;
}

// Only these known classes carry searchable content. Ignore internal IDs,
// calendar years and mutable flags such as Favorites, which Grain owns live.
static int grField(int category) {
  if (category == 4120)
    return GRText;
  if (category >= 2000 && category < 3000)
    return GRPlace;
  if (category >= 4000 && category < 5000)
    return GRObject;
  if ((category >= 1030 && category <= 1070) || (category >= 5000 && category <= 5190) || category == 6000 ||
      category == 8050 || category == 8060)
    return GRInfo;
  return -1;
}

- (void)readLexicon:(sqlite3 *)db rows:(NSDictionary *)rows people:(NSDictionary *)people {
  NSMutableDictionary<NSNumber *, GRLists *> *words = [NSMutableDictionary new];
  if (!grRead(db, "SELECT lexeme_id,category,content,identifier,type FROM lexicon WHERE type IN (1,2)",
              ^(sqlite3_stmt *s) {
                int category = sqlite3_column_int(s, 1);
                int field = grField(category);
                NSNumber *key = @(sqlite3_column_int64(s, 0));
                if (category == 3000 && sqlite3_column_int(s, 4) == 1) {
                  GRLists *named = people[grColumn(s, 3) ?: @""];
                  if (named)
                    words[key] = named;
                }
                if (field < 0)
                  return;
                NSString *value = grColumn(s, 2);
                if (!value.length)
                  return;
                GRLists *lists = words[key];
                if (!lists)
                  words[key] = lists = [NSMutableArray new];
                grWords(self->_fields[field], value, lists, field == GRPlace);
              }))
    return;
  grRead(db, "SELECT identifier,lexeme_ids,lexeme_scores FROM items WHERE type=1", ^(sqlite3_stmt *s) {
    NSNumber *row = rows[grColumn(s, 0) ?: @""];
    if (!row || sqlite3_column_type(s, 1) != SQLITE_BLOB)
      return;
    int bytes = sqlite3_column_bytes(s, 1);
    // Current Photos stores little-endian UInt32 IDs and one half-float score per ID.
    if (!bytes || bytes % 4 || bytes > 4 * 1024 * 1024 || sqlite3_column_bytes(s, 2) != bytes / 2)
      return;
    const uint8_t *data = sqlite3_column_blob(s, 1);
    if (!data)
      return;
    for (int i = 0; i < bytes; i += 4) {
      uint32_t key;
      memcpy(&key, data + i, 4);
      grAdd(words[@(CFSwapInt32LittleToHost(key))], row.unsignedIntegerValue);
    }
    self->_matchedItems++;
  });
}

- (instancetype)initWithDirectory:(NSString *)directory identifiers:(NSArray<NSString *> *)ids {
  if (!(self = [super init]))
    return nil;
  _count = ids.count;
  for (int f = 0; f <= GRInfo; f++)
    _fields[f] = [NSMutableDictionary new];
  NSMutableDictionary *allowed = [NSMutableDictionary dictionaryWithCapacity:ids.count];
  [ids enumerateObjectsUsingBlock:^(NSString *local, NSUInteger row, BOOL *stop) {
    if (local.length >= 36 && (local.length == 36 || [local characterAtIndex:36] == '/'))
      allowed[[local substringToIndex:36].uppercaseString] = @(row);
  }];
  if (!allowed.count)
    return nil;
  sqlite3 *db = grReadOnly([directory stringByAppendingPathComponent:@"Photos.sqlite"]);
  if (!db)
    return nil;
  NSMutableDictionary *rows = [NSMutableDictionary new];
  BOOL ok = grRead(db, "SELECT ZUUID FROM ZASSET WHERE ZHIDDEN=0 AND ZTRASHEDSTATE=0", ^(sqlite3_stmt *s) {
    NSString *uuid = grColumn(s, 0);
    NSNumber *row = uuid ? allowed[uuid] : nil;
    if (row)
      rows[uuid] = row;
  });
  if (!ok || !rows.count) {
    sqlite3_close(db);
    return nil;
  }
  NSDictionary *people = [self people:db rows:rows];
  grRead(db,
         "SELECT a.ZUUID,d.ZLONGDESCRIPTION,x.ZTITLE FROM ZASSET a "
         "JOIN ZADDITIONALASSETATTRIBUTES x ON a.ZADDITIONALATTRIBUTES=x.Z_PK "
         "LEFT JOIN ZASSETDESCRIPTION d ON d.ZASSETATTRIBUTES=x.Z_PK "
         "WHERE d.ZLONGDESCRIPTION IS NOT NULL OR x.ZTITLE IS NOT NULL",
         ^(sqlite3_stmt *s) {
           NSNumber *row = rows[grColumn(s, 0) ?: @""];
           if (!row)
             return;
           GRLists *lists = [NSMutableArray new];
           grWords(self->_fields[GRInfo], grColumn(s, 1), lists, NO);
           grWords(self->_fields[GRInfo], grColumn(s, 2), lists, NO);
           grAdd(lists, row.unsignedIntegerValue);
         });
  sqlite3_close(db);
  sqlite3 *leo = grReadOnly([directory stringByAppendingPathComponent:@"search/leo.sqlite"]);
  if (leo) {
    [self readLexicon:leo rows:rows people:people];
    sqlite3_close(leo);
  }
  for (GRLists *lists in people.allValues)
    if (lists.lastObject.count)
      _namedPeople++;
  for (int f = 0; f <= GRInfo; f++) {
    NSMutableIndexSet *covered = [NSMutableIndexSet new];
    for (NSString *key in _fields[f].allKeys) {
      NSIndexSet *set = _fields[f][key];
      if (!set.count)
        [_fields[f] removeObjectForKey:key];
      else if (f == GRPerson || f == GRObject || f == GRText)
        [covered addIndexes:set];
    }
    if (f == GRPerson)
      _namedItems = covered.count;
    if (f == GRObject)
      _sceneItems = covered.count;
    if (f == GRText)
      _textItems = covered.count;
    _keys[f] = [_fields[f].allKeys sortedArrayUsingSelector:@selector(compare:)];
  }
  return self;
}

- (uint32_t)match:(NSString *)term field:(uint32_t)field mask:(uint8_t *)mask count:(size_t)n {
  if (n != _count || field > GRExactPlace)
    return GRFallback;
  NSString *word = grFold(term);
  if (!word.length)
    return GRFallback;
  NSIndexSet *exact = nil;
  if (field == GRAny || field == GRPerson || field == GRPhrase || field == GRExactPerson)
    exact = _fields[GRPerson][word];
  if (!exact && (field == GRPhrase || field == GRExactPlace))
    exact = _fields[GRPlace][word];
  if (exact) {
    [exact enumerateRangesUsingBlock:^(NSRange r, BOOL *stop) {
      memset(mask + r.location, 1, r.length);
    }];
    return GROnly;
  }
  if (field >= GRPhrase)
    return GRFallback;
  if (field == GRAny && ([word isEqualToString:@"me"] || [word isEqualToString:@"myself"]))
    return GROnly;
  for (int f = GRPerson; f <= GRInfo; f++) {
    if (field != GRAny && field != (uint32_t)f)
      continue;
    NSArray<NSString *> *keys = _keys[f];
    NSUInteger lo = 0, hi = keys.count;
    while (lo < hi) {
      NSUInteger mid = lo + (hi - lo) / 2;
      if ([keys[mid] compare:word] == NSOrderedAscending)
        lo = mid + 1;
      else
        hi = mid;
    }
    for (; lo < keys.count && [keys[lo] hasPrefix:word]; lo++)
      [_fields[f][keys[lo]] enumerateRangesUsingBlock:^(NSRange r, BOOL *stop) {
        memset(mask + r.location, 1, r.length);
      }];
  }
  return field ? GROnly : GRUnion;
}
@end

static NSString *grPhotosDirectory(void) {
  NSString *pictures =
      NSSearchPathForDirectoriesInDomains(NSPicturesDirectory, NSUserDomainMask, YES).firstObject;
  return [pictures stringByAppendingPathComponent:@"Photos Library.photoslibrary/database"];
}
