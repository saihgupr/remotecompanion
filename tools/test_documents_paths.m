#import <Foundation/Foundation.h>
#include <CommonCrypto/CommonDigest.h>
#include <sys/stat.h>
#include <unistd.h>
#import "RCDocumentsPaths.h"

#define RC_CHECK(condition, ...) do { \
    if (!(condition)) { \
        fprintf(stderr, "FAIL: %s\n", [(__VA_ARGS__) UTF8String]); \
        return NO; \
    } \
} while (0)

static NSString *RCCreateDocumentsRoot(void) {
    NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"rc-documents-test-%@", NSUUID.UUID.UUIDString]];
    NSString *documents = [base stringByAppendingPathComponent:@"Documents"];
    NSError *error = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:documents
                                  withIntermediateDirectories:YES
                                                   attributes:@{NSFilePosixPermissions: @0755}
                                                        error:&error]) {
        fprintf(stderr, "Could not create test Documents root: %s\n", error.localizedDescription.UTF8String);
        return nil;
    }
    return documents;
}

static BOOL RCWriteFile(NSString *path, NSString *contents, NSTimeInterval modifiedAt) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *parent = path.stringByDeletingLastPathComponent;
    if (![fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil]) return NO;
    NSData *data = [contents dataUsingEncoding:NSUTF8StringEncoding];
    if (![data writeToFile:path atomically:YES]) return NO;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:modifiedAt];
    return [fm setAttributes:@{NSFileModificationDate: date} ofItemAtPath:path error:nil];
}

static NSString *RCReadFile(NSString *path) {
    if (!path) return nil;
    return [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
}

static NSString *RCHashData(NSData *data) {
    if (!data) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *hex = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (NSUInteger i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
    return hex;
}

static NSString *RCHashFile(NSString *path) {
    return RCHashData([NSData dataWithContentsOfFile:path]);
}

static mode_t RCMode(NSString *path) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) != 0) return (mode_t)-1;
    return st.st_mode & 07777;
}

static NSString *RCFindArchiveFile(NSString *backups, NSString *filename) {
    NSDirectoryEnumerator *enumerator = [[NSFileManager defaultManager] enumeratorAtPath:backups];
    for (NSString *relativePath in enumerator) {
        if ([relativePath isEqualToString:filename] ||
            [relativePath hasSuffix:[@"/" stringByAppendingString:filename]] ||
            [relativePath.lastPathComponent isEqualToString:filename]) {
            return [backups stringByAppendingPathComponent:relativePath];
        }
    }
    return nil;
}

static NSArray<NSString *> *RCMigrationArchiveNames(NSString *backups) {
    NSArray<NSString *> *names = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:backups error:nil] ?: @[];
    NSMutableArray<NSString *> *archives = [NSMutableArray array];
    for (NSString *name in names) if ([name hasPrefix:@"pre-migration-"]) [archives addObject:name];
    return archives;
}

static BOOL RCCheckMarker(NSString *documentsRoot) {
    NSString *marker = [[documentsRoot stringByAppendingPathComponent:@"RemoteCompanion"]
                        stringByAppendingPathComponent:RCDocumentsMigrationMarkerName];
    return RCDocumentsMigrationCompleteAtDocumentsRoot(documentsRoot) &&
           [RCReadFile(marker) isEqualToString:@"1\n"] && RCMode(marker) == 0600;
}

static void RCCleanup(NSString *documentsRoot) {
    if (documentsRoot) {
        [[NSFileManager defaultManager] removeItemAtPath:documentsRoot.stringByDeletingLastPathComponent error:nil];
    }
}

static BOOL RCTestMarkerVersion(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create marker validation test root");
    NSString *marker = [[documents stringByAppendingPathComponent:@"RemoteCompanion"]
                        stringByAppendingPathComponent:RCDocumentsMigrationMarkerName];

    RC_CHECK(!RCDocumentsMigrationCompleteAtDocumentsRoot(documents), @"do not treat a directory as migration completion");
    RC_CHECK(RCWriteFile(marker, @"2\n", 100), @"write unsupported marker version");
    RC_CHECK(!RCDocumentsMigrationCompleteAtDocumentsRoot(documents), @"reject unsupported marker version");
    RC_CHECK(RCWriteFile(marker, @"1\n", 101), @"write valid marker version");
    RC_CHECK(RCDocumentsMigrationCompleteAtDocumentsRoot(documents), @"accept valid marker version");
    RC_CHECK(RCWriteFile(marker, @"1\nextra", 102), @"write malformed marker version");
    RC_CHECK(!RCDocumentsMigrationCompleteAtDocumentsRoot(documents), @"reject marker with trailing data");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestFreshInstall(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create fresh-install test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    NSString *backups = [newRoot stringByAppendingPathComponent:@"Backups"];
    mode_t documentsMode = RCMode(documents);

    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"initialize a fresh install");
    RC_CHECK(RCMode(newRoot) == 0700, @"create managed data directory with mode 0700");
    RC_CHECK(RCMode(backups) == 0700, @"create fresh Backups with mode 0700");
    RC_CHECK(RCCheckMarker(documents), @"mark fresh install complete");
    RC_CHECK(RCMode(documents) == documentsMode, @"leave the Documents parent mode unchanged on fresh install");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestFullAllowlistHashesAndModes(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create allowlist test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    NSString *backups = [newRoot stringByAppendingPathComponent:@"Backups"];
    mode_t documentsMode = RCMode(documents);
    NSArray<NSString *> *names = @[
        @"rc_triggers.plist", @"rc_addons.json", @"rc_addons_off.json", @"rc_addons_root.json",
        @"rc_variables.json", @"rc_run_history.json", @"rc_muted_notifications.plist", @"rc_gestures.plist",
        @"rc_notify.plist", @"rc_widget_places.plist", @"rc_restore.json", @"rc_testkit_snapshot.plist",
        @"rc_orientation_hold", @"rc_iamlazy.sh", @"rc_iamlazy.log", @"rclog.txt"
    ];
    NSMutableDictionary<NSString *, NSString *> *expectedHashes = [NSMutableDictionary dictionary];
    for (NSString *name in names) {
        NSString *payload = [NSString stringWithFormat:@"fixture:%@", name];
        NSString *path = [documents stringByAppendingPathComponent:name];
        RC_CHECK(RCWriteFile(path, payload, 100 + expectedHashes.count), [NSString stringWithFormat:@"write allowlisted file %@", name]);
        RC_CHECK(chmod(path.fileSystemRepresentation, 0640) == 0, [NSString stringWithFormat:@"set source mode for %@", name]);
        expectedHashes[name] = RCHashData([payload dataUsingEncoding:NSUTF8StringEncoding]);
    }
    NSString *tonePath = [documents stringByAppendingPathComponent:@"rc_tones/nested/chime.m4r"];
    RC_CHECK(RCWriteFile(tonePath, @"tone-fixture", 200), @"write nested tone fixture");
    RC_CHECK(chmod(tonePath.fileSystemRepresentation, 0640) == 0, @"set source tone file mode");
    RC_CHECK(chmod([[documents stringByAppendingPathComponent:@"rc_tones" ] fileSystemRepresentation], 0755) == 0, @"set legacy tone directory mode");
    NSString *reportPath = [documents stringByAppendingPathComponent:@"rc_testkit_reports/nested/report.json"];
    RC_CHECK(RCWriteFile(reportPath, @"report-fixture", 201), @"write nested Test Kit report fixture");
    RC_CHECK(chmod(reportPath.fileSystemRepresentation, 0640) == 0, @"set source report file mode");
    RC_CHECK(chmod([[documents stringByAppendingPathComponent:@"rc_testkit_reports" ] fileSystemRepresentation], 0755) == 0, @"set legacy reports directory mode");
    RC_CHECK(chmod([[documents stringByAppendingPathComponent:@"rc_testkit_reports/nested" ] fileSystemRepresentation], 0750) == 0, @"set nested reports directory mode");
    expectedHashes[@"rc_tones/nested/chime.m4r"] = RCHashData([@"tone-fixture" dataUsingEncoding:NSUTF8StringEncoding]);
    expectedHashes[@"rc_testkit_reports/nested/report.json"] = RCHashData([@"report-fixture" dataUsingEncoding:NSUTF8StringEncoding]);
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_other.plist"], @"unrelated", 300), @"write an unlisted RC-named file");

    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"migrate the full allowlist");
    for (NSString *name in expectedHashes) {
        NSString *path = [newRoot stringByAppendingPathComponent:name];
        RC_CHECK([RCHashFile(path) isEqualToString:expectedHashes[name]], [NSString stringWithFormat:@"preserve SHA-256 for %@", name]);
        mode_t expectedMode = ([name isEqualToString:@"rc_triggers.plist"] || [name isEqualToString:@"rc_restore.json"]) ? 0600 : 0640;
        RC_CHECK(RCMode(path) == expectedMode, [NSString stringWithFormat:@"preserve expected file mode for %@", name]);
    }
    for (NSString *name in names) {
        RC_CHECK(![[NSFileManager defaultManager] fileExistsAtPath:[documents stringByAppendingPathComponent:name]], [NSString stringWithFormat:@"remove migrated source %@", name]);
    }
    for (NSString *name in @[@"rc_tones", @"rc_testkit_reports"]) {
        RC_CHECK(![[NSFileManager defaultManager] fileExistsAtPath:[documents stringByAppendingPathComponent:name]], [NSString stringWithFormat:@"remove migrated source directory %@", name]);
        RC_CHECK(RCMode([newRoot stringByAppendingPathComponent:name]) == 0700, [NSString stringWithFormat:@"normalize managed directory %@", name]);
    }
    RC_CHECK(RCMode([newRoot stringByAppendingPathComponent:@"rc_testkit_reports/nested"]) == 0700, @"normalize nested managed report directory");
    RC_CHECK(RCMode(newRoot) == 0700 && RCMode(backups) == 0700, @"keep managed roots at mode 0700");
    RC_CHECK(RCMode(documents) == documentsMode, @"leave the Documents parent mode unchanged during migration");
    RC_CHECK([RCReadFile([documents stringByAppendingPathComponent:@"rc_other.plist"]) isEqualToString:@"unrelated"], @"leave an unlisted RC-named file untouched");
    RC_CHECK(RCCheckMarker(documents), @"write marker after full allowlist migration");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestLegacyOnlyAndModes(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create legacy-only test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    NSString *backups = [newRoot stringByAppendingPathComponent:@"Backups"];
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_triggers.plist"], @"trigger-data", 100), @"write legacy triggers");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_restore.json"], @"restore-data", 101), @"write legacy restore payload");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_variables.json"], @"variable-data", 102), @"write legacy variables");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_tones/chime.m4r"], @"tone-data", 103), @"write legacy tone");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"keep-this.txt"], @"unrelated", 104), @"write unrelated file");
    mode_t documentsMode = RCMode(documents);

    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"migrate legacy-only files");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_triggers.plist"]) isEqualToString:@"trigger-data"], @"preserve trigger bytes");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_restore.json"]) isEqualToString:@"restore-data"], @"preserve restore bytes");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_variables.json"]) isEqualToString:@"variable-data"], @"preserve variable bytes");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_tones/chime.m4r"]) isEqualToString:@"tone-data"], @"preserve tone bytes");
    RC_CHECK(![[NSFileManager defaultManager] fileExistsAtPath:[documents stringByAppendingPathComponent:@"rc_triggers.plist"]], @"remove migrated legacy trigger");
    RC_CHECK([RCReadFile([documents stringByAppendingPathComponent:@"keep-this.txt"]) isEqualToString:@"unrelated"], @"leave unrelated Documents file untouched");
    RC_CHECK(RCMode(newRoot) == 0700, @"set managed data directory mode to 0700");
    RC_CHECK(RCMode(backups) == 0700, @"create Backups with mode 0700");
    RC_CHECK(RCMode(documents) == documentsMode, @"do not change the legacy Documents parent mode");
    RC_CHECK(RCMode([newRoot stringByAppendingPathComponent:@"rc_triggers.plist"]) == 0600, @"protect migrated trigger config");
    RC_CHECK(RCMode([newRoot stringByAppendingPathComponent:@"rc_restore.json"]) == 0600, @"protect migrated restore payload");
    RC_CHECK(RCCheckMarker(documents), @"write versioned 0600 completion marker");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestConflictsAndArchives(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create conflict test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    NSString *backups = [newRoot stringByAppendingPathComponent:@"Backups"];
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_addons.json"], @"legacy-older", 100), @"write older legacy add-on catalog");
    RC_CHECK(RCWriteFile([newRoot stringByAppendingPathComponent:@"rc_addons.json"], @"newer-destination", 200), @"write newer destination catalog");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_variables.json"], @"legacy-newer", 300), @"write newer legacy variables");
    RC_CHECK(RCWriteFile([newRoot stringByAppendingPathComponent:@"rc_variables.json"], @"older-destination", 200), @"write older destination variables");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_gestures.plist"], @"legacy-equal", 400), @"write equal-time legacy gestures");
    RC_CHECK(RCWriteFile([newRoot stringByAppendingPathComponent:@"rc_gestures.plist"], @"destination-equal", 400), @"write equal-time destination gestures");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_tones/shared.m4r"], @"legacy-tone", 500), @"write conflicting legacy tone");
    RC_CHECK(RCWriteFile([newRoot stringByAppendingPathComponent:@"rc_tones/shared.m4r"], @"destination-tone", 600), @"write newer destination tone");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_testkit_reports/same-name.json"], @"legacy-report", 700), @"write conflicting legacy Test Kit report");
    RC_CHECK(RCWriteFile([newRoot stringByAppendingPathComponent:@"rc_testkit_reports/same-name.json"], @"destination-report", 800), @"write conflicting destination Test Kit report");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_tones/legacy-only.m4r"], @"legacy-only-tone", 500), @"write nonconflicting legacy tone");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_triggers.plist.manual"], @"manual-backup", 700), @"write legacy manual trigger backup");
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_addons.json.bak-123"], @"add-on-backup", 701), @"write legacy add-on backup");

    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"migrate duplicate files and backup patterns");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_addons.json"]) isEqualToString:@"newer-destination"], @"keep newer destination catalog");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_variables.json"]) isEqualToString:@"legacy-newer"], @"keep newer legacy variables");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_gestures.plist"]) isEqualToString:@"destination-equal"], @"keep destination on equal timestamps");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_tones/shared.m4r"]) isEqualToString:@"destination-tone"], @"keep newer destination tone");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_testkit_reports/same-name.json"]) isEqualToString:@"destination-report"], @"keep newer destination Test Kit report");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_tones/legacy-only.m4r"]) isEqualToString:@"legacy-only-tone"], @"move nonconflicting tone");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"rc_addons.json")) isEqualToString:@"legacy-older"], @"archive losing catalog copy");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"same-name.json")) isEqualToString:@"legacy-report"], @"archive losing Test Kit report copy");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"rc_gestures.plist")) isEqualToString:@"legacy-equal"], @"archive legacy tie copy");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"shared.m4r")) isEqualToString:@"legacy-tone"], @"archive conflicting tone");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"rc_triggers.plist.manual")) isEqualToString:@"manual-backup"], @"archive manual trigger backup");
    RC_CHECK([RCReadFile(RCFindArchiveFile(backups, @"rc_addons.json.bak-123")) isEqualToString:@"add-on-backup"], @"archive add-on backup");
    RC_CHECK(RCCheckMarker(documents), @"write marker after resolving conflicts");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestArchiveUniqueness(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create archive uniqueness test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    NSString *backups = [newRoot stringByAppendingPathComponent:@"Backups"];
    NSString *legacyTone = [documents stringByAppendingPathComponent:@"rc_tones/shared.m4r"];
    NSString *destinationTone = [newRoot stringByAppendingPathComponent:@"rc_tones/shared.m4r"];

    RC_CHECK(RCWriteFile(legacyTone, @"legacy-first", 100), @"write first legacy conflict");
    RC_CHECK(RCWriteFile(destinationTone, @"active-copy", 200), @"write active destination copy");
    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"archive first losing copy");
    RC_CHECK([RCReadFile(destinationTone) isEqualToString:@"active-copy"], @"keep destination after first migration");

    RC_CHECK(RCWriteFile(legacyTone, @"legacy-second", 150), @"write second legacy conflict");
    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"archive second losing copy");
    NSArray<NSString *> *archives = RCMigrationArchiveNames(backups);
    RC_CHECK(archives.count == 2, @"create a distinct archive directory for each migration");

    NSMutableSet<NSString *> *archivedContents = [NSMutableSet set];
    for (NSString *archiveName in archives) {
        NSString *archivePath = [backups stringByAppendingPathComponent:archiveName];
        NSString *archivedTone = [archivePath stringByAppendingPathComponent:@"rc_tones/shared.m4r"];
        NSString *contents = RCReadFile(archivedTone);
        RC_CHECK(contents != nil, @"retain same-name archived tone in each migration directory");
        [archivedContents addObject:contents];
        RC_CHECK(RCMode(archivePath) == 0700, @"create each migration archive with mode 0700");
        RC_CHECK(RCMode([archivePath stringByAppendingPathComponent:@"rc_tones"]) == 0700,
                 @"create nested migration archive directories with mode 0700");
    }
    RC_CHECK(([archivedContents isEqualToSet:[NSSet setWithArray:@[@"legacy-first", @"legacy-second"]]]),
             @"preserve both same-name archived copies");
    RC_CHECK([RCReadFile(destinationTone) isEqualToString:@"active-copy"], @"keep active destination copy after both migrations");
    RC_CHECK(RCCheckMarker(documents), @"write completion marker after repeated migration");

    RCCleanup(documents);
    return YES;
}

static BOOL RCTestFailureAndRetry(void) {
    NSString *documents = RCCreateDocumentsRoot();
    RC_CHECK(documents != nil, @"create retry test root");
    NSString *newRoot = [documents stringByAppendingPathComponent:@"RemoteCompanion"];
    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_notify.plist"], @"notify-data", 800), @"write retry fixture");
    RC_CHECK(RCWriteFile(newRoot, @"not-a-directory", 801), @"block destination root");
    RC_CHECK(!RCDocumentsMigrateAtDocumentsRoot(documents), @"fail when destination root is not a directory");
    RC_CHECK(!RCCheckMarker(documents), @"do not write marker after failure");
    RC_CHECK([RCReadFile([documents stringByAppendingPathComponent:@"rc_notify.plist"]) isEqualToString:@"notify-data"], @"keep legacy source after failed migration");

    [[NSFileManager defaultManager] removeItemAtPath:newRoot error:nil];
    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"retry migration after correcting destination");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_notify.plist"]) isEqualToString:@"notify-data"], @"migrate retry fixture");
    RC_CHECK(RCCheckMarker(documents), @"write marker after successful retry");

    RC_CHECK(RCWriteFile([documents stringByAppendingPathComponent:@"rc_notify.plist"], @"later-legacy-data", 900), @"write stale legacy file after completion");
    RC_CHECK(RCDocumentsMigrateAtDocumentsRoot(documents), @"detect and migrate stale legacy data after marker");
    RC_CHECK([RCReadFile([newRoot stringByAppendingPathComponent:@"rc_notify.plist"]) isEqualToString:@"later-legacy-data"], @"update active copy from newer legacy data");
    RC_CHECK(RCCheckMarker(documents), @"restore marker after stale legacy migration");

    RCCleanup(documents);
    return YES;
}

int main(void) {
    @autoreleasepool {
        if (!RCTestMarkerVersion()) return 1;
        if (!RCTestFreshInstall()) return 1;
        if (!RCTestFullAllowlistHashesAndModes()) return 1;
        if (!RCTestLegacyOnlyAndModes()) return 1;
        if (!RCTestConflictsAndArchives()) return 1;
        if (!RCTestArchiveUniqueness()) return 1;
        if (!RCTestFailureAndRetry()) return 1;
        puts("All RemoteCompanion document migration tests passed.");
        return 0;
    }
}
