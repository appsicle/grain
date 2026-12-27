// Tests create a throwaway library. --library is an explicit, read-only smoke
// test against the local cache and reports aggregate measurements only.
#import "../native/search.m"
#include <assert.h>

static double grNow(void) { return NSProcessInfo.processInfo.systemUptime * 1000; }

static void grLibraryCheck(void) {
  NSString *path = [@"~/Library/Application Support/Grain/index.plist" stringByExpandingTildeInPath];
  NSArray *ids = [NSDictionary dictionaryWithContentsOfFile:path].allKeys;
  NSUInteger n = ids.count;
  assert(n);
  double t = grNow();
  GRSearch *idx = [[GRSearch alloc] initWithDirectory:grPhotosDirectory() identifiers:ids];
  assert(idx);
  printf("cache=%zu named_people=%zu named_items=%zu searchable=%zu objects=%zu text=%zu build=%.1fms\n", n,
         idx.namedPeople, idx.namedItems, idx.matchedItems, idx.sceneItems, idx.textItems, grNow() - t);
  uint8_t *mask = calloc(n, 1);
  sqlite3 *db = grReadOnly([grPhotosDirectory() stringByAppendingPathComponent:@"Photos.sqlite"]);
  assert(db);
  NSMutableIndexSet *unionOfNames = [NSMutableIndexSet new];
  __block NSUInteger matched = 0;
  BOOL ok = grRead(db,
                   "SELECT ZFULLNAME,ZDISPLAYNAME,ZISMECONFIDENCE FROM ZPERSON "
                   "WHERE ZMERGETARGETPERSON IS NULL AND (length(trim(ZDISPLAYNAME))>0 OR "
                   "length(trim(ZFULLNAME))>0 OR ZISMECONFIDENCE>=1)",
                   ^(sqlite3_stmt *s) {
                     NSString *name = grColumn(s, 0);
                     if (!name.length)
                       name = grColumn(s, 1);
                     if (!name.length && sqlite3_column_double(s, 2) >= 1)
                       name = @"me";
                     if (!name.length)
                       return;
                     memset(mask, 0, n);
                     [idx match:name field:GRPerson mask:mask count:n];
                     BOOL any = NO;
                     for (NSUInteger k = 0; k < n; k++)
                       if (mask[k]) {
                         [unionOfNames addIndex:k];
                         any = YES;
                       }
                     if (any)
                       matched++;
                   });
  sqlite3_close(db);
  assert(ok && unionOfNames.count == idx.namedItems);
  printf("Names with matches=%zu distinct items=%zu\n", matched, unionOfNames.count);
  for (NSString *term in
       @[ @"m", @"me", @"myself", @"summer", @"new", @"beach", @"sushi", @"dog", @"weekend" ]) {
    double start = grNow();
    for (int i = 0; i < 200; i++) {
      @autoreleasepool {
        memset(mask, 0, n);
        [idx match:term field:GRAny mask:mask count:n];
      }
    }
    NSUInteger hits = 0;
    for (int i = 0; i < n; i++)
      hits += mask[i];
    printf("%s %zu mean=%.4fms\n", term.UTF8String, hits, (grNow() - start) / 200);
  }
  free(mask);
}

static void createDatabase(NSString *file, const char *schema) {
  sqlite3 *db = NULL;
  assert(sqlite3_open_v2(file.fileSystemRepresentation, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
                         NULL) == SQLITE_OK);
  assert(sqlite3_exec(db, schema, NULL, NULL, NULL) == SQLITE_OK);
  sqlite3_close(db);
}

static void grFixtureCheck(void) {
  NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
  NSString *search = [base stringByAppendingPathComponent:@"search"];
  NSFileManager *files = NSFileManager.defaultManager;
  assert([files createDirectoryAtPath:search withIntermediateDirectories:YES attributes:nil error:nil]);
  NSString *photos = [base stringByAppendingPathComponent:@"Photos.sqlite"];
  NSString *leo = [search stringByAppendingPathComponent:@"leo.sqlite"];
  NSMutableArray *ids = [NSMutableArray new];
  for (int i = 1; i <= 6; i++)
    [ids addObject:[NSString stringWithFormat:@"00000000-0000-0000-0000-%012d/L0/001", i]];
  assert(![[GRSearch alloc] initWithDirectory:base identifiers:ids]);
  assert(![files fileExistsAtPath:photos]);
  createDatabase(
      photos,
      "CREATE TABLE ZASSET(Z_PK,ZUUID,ZHIDDEN,ZTRASHEDSTATE);"
      "WITH RECURSIVE n(x) AS (VALUES(1) UNION ALL SELECT x+1 FROM n WHERE x<7) "
      "INSERT INTO ZASSET SELECT x, printf('00000000-0000-0000-0000-%012d',x),x=4,x=5 FROM n;"
      "CREATE TABLE ZPERSON(Z_PK,ZPERSONUUID,ZDISPLAYNAME,ZFULLNAME,ZISMECONFIDENCE,ZMERGETARGETPERSON);"
      "INSERT INTO ZPERSON VALUES(1,'a','Zoë','Zoë Li',1,NULL),(2,'b','Zoe Ann','Zoe Ann',0,NULL),"
      "(3,'c','old',NULL,0,1),(4,'d',NULL,NULL,0,3),(5,'e','Hidden',NULL,0,NULL);"
      "CREATE TABLE ZDETECTEDFACE(ZPERSONFORFACE,ZASSETFORFACE,ZHIDDEN,ZISINTRASH,ZASSETVISIBLE);"
      "INSERT INTO ZDETECTEDFACE VALUES(1,1,0,0,1),(1,1,0,0,1),(2,1,0,0,1),(4,2,0,0,1),"
      "(1,3,1,0,1),(1,3,0,1,1),(1,3,0,0,0),(5,4,0,0,1),(5,5,0,0,1),(5,7,0,0,1);");
  GRSearch *names = [[GRSearch alloc] initWithDirectory:base identifiers:ids];
  assert(names && names.namedItems == 2 && !names.matchedItems);
  assert(![files fileExistsAtPath:leo]);
  createDatabase(leo,
                 "CREATE TABLE lexicon(lexeme_id,category,content,identifier,type);"
                 "INSERT INTO lexicon VALUES (1,3000,'not an alias','a',1),(2,4000,'Beach',NULL,1),"
                 "(2,4000,'Seaside',NULL,2),(3,4120,'zoe',NULL,1),(4,2090,'Montréal',NULL,1),"
                 "(5,3000,'Unknown','no-person',1),(6,4120,'admission',NULL,1),(7,4120,'unavailable',NULL,1);"
                 "CREATE TABLE items(identifier,type,lexeme_ids,lexeme_scores);"
                 "INSERT INTO items VALUES"
                 "('00000000-0000-0000-0000-000000000001',1,X'0200000004000000',zeroblob(4)),"
                 "('00000000-0000-0000-0000-000000000002',1,X'0200000005000000',zeroblob(4)),"
                 "('00000000-0000-0000-0000-000000000003',1,X'0300000006000000',zeroblob(4)),"
                 "('00000000-0000-0000-0000-000000000004',1,X'07000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000005',1,X'07000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000006',1,X'01000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000007',1,X'07000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000001',2,X'07000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000002',1,X'0700000000',zeroblob(2)),"
                 "('00000000-0000-0000-0000-000000000003',1,X'07000000',zeroblob(1));");
  NSData *beforePhotos = [NSData dataWithContentsOfFile:photos];
  NSData *beforeLeo = [NSData dataWithContentsOfFile:leo];
  GRSearch *index = [[GRSearch alloc] initWithDirectory:base identifiers:ids];
  assert(index && index.matchedItems == 4 && index.namedItems == 3);
  assert([[NSData dataWithContentsOfFile:photos] isEqual:beforePhotos]);
  assert([[NSData dataWithContentsOfFile:leo] isEqual:beforeLeo]);
  assert([files removeItemAtPath:base error:nil]);
  // Query after removing the fixture to ensure searches never touch disk.
  void (^check)(NSString *, uint32_t, uint32_t, const char *) =
      ^(NSString *term, uint32_t field, uint32_t status, const char *expected) {
        uint8_t mask[6] = {0};
        assert([index match:term field:field mask:mask count:6] == status);
        for (int j = 0; j < 6; j++)
          assert(mask[j] == expected[j] - '0');
      };
  check(@"Me", GRAny, GROnly, "110001");
  check(@"ZoE", GRAny, GROnly, "110001");
  check(@"Zoë Ann", GRPhrase, GROnly, "100000");
  check(@"Zoë Li", GRPhrase, GROnly, "110001");
  check(@"Zö", GRPerson, GROnly, "110001");
  check(@"zoe", GRText, GROnly, "001000");
  check(@"Montreal", GRPlace, GROnly, "100000");
  check(@"admiss", GRAny, GRUnion, "001000");
  check(@"seaside", GRObject, GROnly, "110000");
  check(@"Beach", GRAny, GRUnion, "110000");
  check(@"Beach", GRText, GROnly, "000000");
  check(@"hidden", GRAny, GRUnion, "000000");
  check(@"unavailable", GRAny, GRUnion, "000000");
  check(@"unknown", GRAny, GRUnion, "000000");
  check(@"old", GRAny, GRUnion, "000000");
  check(@"zoe beach", GRPhrase, GRFallback, "000000");
  puts("People, merged identities, text, places, aliases, access limits and read-only checks passed");
}

int main(int argc, char **argv) {
  @autoreleasepool {
    if (argc == 2 && !strcmp(argv[1], "--library"))
      grLibraryCheck();
    else {
      assert(argc == 1);
      grFixtureCheck();
    }
  }
}
