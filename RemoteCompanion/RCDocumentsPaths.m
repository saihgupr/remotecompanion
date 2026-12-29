#import "RCDocumentsPaths.h"
#include <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <fcntl.h>
#include <pwd.h>
#include <stdint.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

NSString *const RCDocumentsDir = @"/var/mobile/Documents/RemoteCompanion";
NSString *const RCDocumentsBackupsDir = @"/var/mobile/Documents/RemoteCompanion/Backups";
NSString *const RCDocumentsLegacyDir = @"/var/mobile/Documents";
NSString *const RCDocumentsMigrationMarkerName = @".migration-v1-complete";

static NSArray<NSString *> *RCDocumentsMigratedNames(void) {
    return @[
        @"rc_triggers.plist",
        @"rc_addons.json",
        @"rc_addons_off.json",
        @"rc_addons_root.json",
        @"rc_variables.json",
        @"rc_run_history.json",
        @"rc_muted_notifications.plist",
        @"rc_gestures.plist",
        @"rc_notify.plist",
        @"rc_widget_places.plist",
        @"rc_restore.json",
        @"rc_testkit_snapshot.plist",
        @"rc_orientation_hold",
        @"rc_iamlazy.sh",
        @"rc_iamlazy.log",
        @"rclog.txt",
    ];
}

static NSArray<NSString *> *RCDocumentsMigratedDirectories(void) {
    return @[@"rc_tones", @"rc_testkit_reports"];
}

static NSString *RCMarkerPath(NSString *documentsRoot) {
    return [[documentsRoot stringByAppendingPathComponent:@"RemoteCompanion"]
            stringByAppendingPathComponent:RCDocumentsMigrationMarkerName];
}

static BOOL RCDocumentsMigrationCompleteAtRoot(NSString *documentsRoot) {
    struct stat st;
    NSString *path = RCMarkerPath(documentsRoot);
    if (lstat(path.fileSystemRepresentation, &st) != 0 || !S_ISREG(st.st_mode)) return NO;
    NSString *version = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    return [version isEqualToString:@"1\n"] || [version isEqualToString:@"1"];
}

NSString *RCDocsPath(NSString *name) {
    return [RCDocumentsDir stringByAppendingPathComponent:name];
}

NSString *RCDocsLegacyPath(NSString *name) {
    return [RCDocumentsLegacyDir stringByAppendingPathComponent:name];
}

BOOL RCDocumentsMigrationComplete(void) {
    return RCDocumentsMigrationCompleteAtRoot(RCDocumentsLegacyDir);
}

NSString *RCDocsWritePath(NSString *name) {
    return RCDocumentsMigrationComplete() ? RCDocsPath(name) : RCDocsLegacyPath(name);
}

NSArray<NSString *> *RCDocsPathCandidates(NSString *name) {
    NSString *newPath = RCDocsPath(name);
    NSString *legacyPath = RCDocsLegacyPath(name);
    return RCDocumentsMigrationComplete() ? @[newPath, legacyPath] : @[legacyPath, newPath];
}

NSString *RCDocsReadPath(NSString *name) {
    NSArray<NSString *> *paths = RCDocsPathCandidates(name);
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in paths) {
        if ([fm fileExistsAtPath:path]) return path;
    }
    return paths.firstObject;
}

static BOOL RCSetMobileOwnerIfNeeded(NSString *path);

static BOOL RCEnsureDirectory(NSString *path, mode_t mode) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) != 0) {
        if (errno != ENOENT) return NO;
        NSString *parent = path.stringByDeletingLastPathComponent;
        if (parent.length && ![parent isEqualToString:path]) {
            if (lstat(parent.fileSystemRepresentation, &st) != 0) {
                if (errno != ENOENT || !RCEnsureDirectory(parent, 0700)) return NO;
            } else if (!S_ISDIR(st.st_mode)) {
                return NO;
            }
        }
        if (mkdir(path.fileSystemRepresentation, mode) != 0 && errno != EEXIST) return NO;
        if (lstat(path.fileSystemRepresentation, &st) != 0 || !S_ISDIR(st.st_mode)) return NO;
    } else if (!S_ISDIR(st.st_mode)) {
        return NO;
    }
    return chmod(path.fileSystemRepresentation, mode) == 0 && RCSetMobileOwnerIfNeeded(path);
}

static BOOL RCSetMobileOwnerIfNeeded(NSString *path) {
    struct passwd *mobile = getpwnam("mobile");
    if (!mobile) return YES;

    struct stat st;
    if (stat(path.fileSystemRepresentation, &st) != 0) return NO;
    if (st.st_uid == mobile->pw_uid && st.st_gid == mobile->pw_gid) return YES;
    if (geteuid() != 0) return NO;
    return chown(path.fileSystemRepresentation, mobile->pw_uid, mobile->pw_gid) == 0;
}

static BOOL RCPathExists(NSString *path) {
    struct stat st;
    return lstat(path.fileSystemRepresentation, &st) == 0;
}

static BOOL RCHashPath(NSString *path, uint8_t digest[CC_SHA256_DIGEST_LENGTH]) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) != 0) return NO;

    CC_SHA256_CTX context;
    CC_SHA256_Init(&context);
    uint8_t kind = 0;
    if (S_ISREG(st.st_mode)) {
        kind = 'F';
        CC_SHA256_Update(&context, &kind, sizeof(kind));
        int fd = open(path.fileSystemRepresentation, O_RDONLY);
        if (fd < 0) return NO;
        uint8_t buffer[65536];
        BOOL ok = YES;
        for (;;) {
            ssize_t count = read(fd, buffer, sizeof(buffer));
            if (count > 0) {
                CC_SHA256_Update(&context, buffer, (CC_LONG)count);
            } else if (count == 0) {
                break;
            } else if (errno != EINTR) {
                ok = NO;
                break;
            }
        }
        if (close(fd) != 0) ok = NO;
        if (!ok) return NO;
    } else if (S_ISDIR(st.st_mode)) {
        kind = 'D';
        CC_SHA256_Update(&context, &kind, sizeof(kind));
        NSError *error = nil;
        NSArray<NSString *> *children = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:path error:&error];
        if (!children) return NO;
        for (NSString *child in [children sortedArrayUsingSelector:@selector(compare:)]) {
            NSData *nameData = [child dataUsingEncoding:NSUTF8StringEncoding];
            uint64_t nameLength = nameData.length;
            CC_SHA256_Update(&context, (const uint8_t *)&nameLength, sizeof(nameLength));
            CC_SHA256_Update(&context, nameData.bytes, (CC_LONG)nameData.length);
            uint8_t childDigest[CC_SHA256_DIGEST_LENGTH];
            if (!RCHashPath([path stringByAppendingPathComponent:child], childDigest)) return NO;
            CC_SHA256_Update(&context, childDigest, sizeof(childDigest));
        }
    } else if (S_ISLNK(st.st_mode)) {
        kind = 'L';
        CC_SHA256_Update(&context, &kind, sizeof(kind));
        NSString *destination = [[NSFileManager defaultManager] destinationOfSymbolicLinkAtPath:path error:nil];
        NSData *destinationData = [destination dataUsingEncoding:NSUTF8StringEncoding];
        if (!destinationData) return NO;
        CC_SHA256_Update(&context, destinationData.bytes, (CC_LONG)destinationData.length);
    } else {
        return NO;
    }

    CC_SHA256_Final(digest, &context);
    return YES;
}

static BOOL RCMoveVerified(NSString *source, NSString *destination) {
    uint8_t sourceDigest[CC_SHA256_DIGEST_LENGTH];
    uint8_t destinationDigest[CC_SHA256_DIGEST_LENGTH];
    if (!RCHashPath(source, sourceDigest)) return NO;
    if (rename(source.fileSystemRepresentation, destination.fileSystemRepresentation) != 0) return NO;
    if (!RCHashPath(destination, destinationDigest)) return NO;
    return memcmp(sourceDigest, destinationDigest, sizeof(sourceDigest)) == 0;
}

static NSString *RCBackupsPath(NSString *documentsRoot) {
    return [[documentsRoot stringByAppendingPathComponent:@"RemoteCompanion"]
            stringByAppendingPathComponent:@"Backups"];
}

static BOOL RCPrepareBackupsDirectory(NSString *documentsRoot) {
    NSString *backups = RCBackupsPath(documentsRoot);
    return RCEnsureDirectory(backups, 0700) &&
           chmod(backups.fileSystemRepresentation, 0700) == 0 &&
           RCSetMobileOwnerIfNeeded(backups);
}

static BOOL RCSetRegularFileModeIfPresent(NSString *path, mode_t mode) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) != 0) return errno == ENOENT;
    if (!S_ISREG(st.st_mode)) return NO;
    return chmod(path.fileSystemRepresentation, mode) == 0;
}

static BOOL RCNormalizeManagedDirectory(NSString *path) {
    struct stat st;
    if (lstat(path.fileSystemRepresentation, &st) != 0) return errno == ENOENT;
    if (!S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode)) return YES;
    if (chmod(path.fileSystemRepresentation, 0700) != 0 || !RCSetMobileOwnerIfNeeded(path)) return NO;

    NSError *error = nil;
    NSArray<NSString *> *children = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:path error:&error];
    if (!children) return NO;
    for (NSString *child in children) {
        if (!RCNormalizeManagedDirectory([path stringByAppendingPathComponent:child])) return NO;
    }
    return YES;
}

static NSString *RCNewMigrationArchive(NSString *documentsRoot) {
    NSString *backups = RCBackupsPath(documentsRoot);
    if (!RCPrepareBackupsDirectory(documentsRoot)) return nil;

    NSString *stamp = [NSString stringWithFormat:@"%.0f", [[NSDate date] timeIntervalSince1970]];
    for (NSUInteger attempt = 0; attempt < 4; attempt++) {
        NSString *identifier = NSUUID.UUID.UUIDString;
        NSString *name = [NSString stringWithFormat:@"pre-migration-%@-%@", stamp, identifier];
        NSString *path = [backups stringByAppendingPathComponent:name];
        if (mkdir(path.fileSystemRepresentation, 0700) == 0) {
            if (chmod(path.fileSystemRepresentation, 0700) != 0 || !RCSetMobileOwnerIfNeeded(path)) return nil;
            return path;
        }
        if (errno != EEXIST) return nil;
    }
    return nil;
}

static BOOL RCArchiveItem(NSString *source, NSString *archiveRoot, NSString *relativePath,
                          NSString **archiveRootInOut) {
    if (!*archiveRootInOut) *archiveRootInOut = RCNewMigrationArchive(archiveRoot);
    if (!*archiveRootInOut) return NO;

    NSString *destination = [*archiveRootInOut stringByAppendingPathComponent:relativePath];
    NSString *parent = destination.stringByDeletingLastPathComponent;
    if (!RCEnsureDirectory(parent, 0700)) return NO;

    struct stat st;
    if (lstat(destination.fileSystemRepresentation, &st) == 0 || errno != ENOENT) return NO;
    return RCMoveVerified(source, destination);
}

static int RCCompareModificationTime(const struct stat *left, const struct stat *right) {
    if (left->st_mtimespec.tv_sec < right->st_mtimespec.tv_sec) return -1;
    if (left->st_mtimespec.tv_sec > right->st_mtimespec.tv_sec) return 1;
    if (left->st_mtimespec.tv_nsec < right->st_mtimespec.tv_nsec) return -1;
    if (left->st_mtimespec.tv_nsec > right->st_mtimespec.tv_nsec) return 1;
    return 0;
}

static BOOL RCMergeItem(NSString *source, NSString *destination, NSString *relativePath,
                        NSString *documentsRoot, NSString **archiveRootInOut) {
    struct stat sourceStat;
    if (lstat(source.fileSystemRepresentation, &sourceStat) != 0) return errno == ENOENT;

    struct stat destinationStat;
    if (lstat(destination.fileSystemRepresentation, &destinationStat) != 0) {
        if (errno != ENOENT) return NO;
        if (!RCEnsureDirectory(destination.stringByDeletingLastPathComponent, 0700)) return NO;
        return RCMoveVerified(source, destination);
    }

    BOOL sourceDirectory = S_ISDIR(sourceStat.st_mode) && !S_ISLNK(sourceStat.st_mode);
    BOOL destinationDirectory = S_ISDIR(destinationStat.st_mode) && !S_ISLNK(destinationStat.st_mode);
    if (sourceDirectory && destinationDirectory) {
        NSError *error = nil;
        NSArray<NSString *> *children = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:source error:&error];
        if (!children) return NO;
        for (NSString *child in children) {
            NSString *childSource = [source stringByAppendingPathComponent:child];
            NSString *childDestination = [destination stringByAppendingPathComponent:child];
            NSString *childRelative = [relativePath stringByAppendingPathComponent:child];
            if (!RCMergeItem(childSource, childDestination, childRelative, documentsRoot, archiveRootInOut)) return NO;
        }
        return rmdir(source.fileSystemRepresentation) == 0 || errno == ENOENT;
    }

    int order = RCCompareModificationTime(&sourceStat, &destinationStat);
    if (order > 0) {
        if (!RCArchiveItem(destination, documentsRoot, relativePath, archiveRootInOut)) return NO;
        if (!RCEnsureDirectory(destination.stringByDeletingLastPathComponent, 0700)) return NO;
        return RCMoveVerified(source, destination);
    }

    // The new-path copy wins ties; the legacy copy is retained in Backups.
    return RCArchiveItem(source, documentsRoot, relativePath, archiveRootInOut);
}

static BOOL RCMigrationHasLegacyItems(NSString *documentsRoot, BOOL *hasItems) {
    *hasItems = NO;
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in RCDocumentsMigratedNames()) {
        if (RCPathExists([documentsRoot stringByAppendingPathComponent:name])) {
            *hasItems = YES;
            return YES;
        }
    }
    for (NSString *name in RCDocumentsMigratedDirectories()) {
        if (RCPathExists([documentsRoot stringByAppendingPathComponent:name])) {
            *hasItems = YES;
            return YES;
        }
    }
    NSError *error = nil;
    NSArray<NSString *> *names = [fm contentsOfDirectoryAtPath:documentsRoot error:&error];
    if (!names) return NO;
    for (NSString *name in names) {
        if ([name hasPrefix:@"rc_triggers.plist."] || [name hasPrefix:@"rc_addons.json.bak-"]) {
            *hasItems = YES;
            return YES;
        }
    }
    return YES;
}

static BOOL RCWriteMigrationMarker(NSString *documentsRoot) {
    NSString *marker = RCMarkerPath(documentsRoot);
    NSString *temporary = [marker stringByAppendingFormat:@".%@.tmp", NSUUID.UUID.UUIDString];
    NSData *data = [@"1\n" dataUsingEncoding:NSUTF8StringEncoding];
    int fd = open(temporary.fileSystemRepresentation, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (fd < 0) return NO;
    const uint8_t *bytes = data.bytes;
    size_t remaining = data.length;
    BOOL ok = YES;
    while (remaining > 0) {
        ssize_t written = write(fd, bytes, remaining);
        if (written <= 0) { ok = NO; break; }
        bytes += written;
        remaining -= (size_t)written;
    }
    if (ok && fsync(fd) != 0) ok = NO;
    if (close(fd) != 0) ok = NO;
    if (ok && rename(temporary.fileSystemRepresentation, marker.fileSystemRepresentation) == 0) {
        if (chmod(marker.fileSystemRepresentation, 0600) == 0 && RCSetMobileOwnerIfNeeded(marker)) return YES;
        unlink(marker.fileSystemRepresentation);
        return NO;
    }
    unlink(temporary.fileSystemRepresentation);
    return NO;
}

static BOOL RCDocumentsMigrateAtRoot(NSString *documentsRoot) {
    if (![documentsRoot isKindOfClass:[NSString class]] || documentsRoot.length == 0) return NO;
    NSString *destinationRoot = [documentsRoot stringByAppendingPathComponent:@"RemoteCompanion"];
    if (!RCEnsureDirectory(destinationRoot, 0700) ||
        chmod(destinationRoot.fileSystemRepresentation, 0700) != 0 ||
        !RCSetMobileOwnerIfNeeded(destinationRoot) ||
        !RCPrepareBackupsDirectory(documentsRoot)) return NO;

    BOOL hasLegacyItems = NO;
    if (!RCMigrationHasLegacyItems(documentsRoot, &hasLegacyItems)) return NO;
    if (RCDocumentsMigrationCompleteAtRoot(documentsRoot) && !hasLegacyItems) {
        return RCNormalizeManagedDirectory(destinationRoot) &&
               RCNormalizeManagedDirectory(RCBackupsPath(documentsRoot));
    }
    if (RCDocumentsMigrationCompleteAtRoot(documentsRoot) &&
        unlink(RCMarkerPath(documentsRoot).fileSystemRepresentation) != 0) return NO;

    NSString *archiveRoot = nil;
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in RCDocumentsMigratedNames()) {
        NSString *source = [documentsRoot stringByAppendingPathComponent:name];
        NSString *destination = [destinationRoot stringByAppendingPathComponent:name];
        if (!RCPathExists(source)) continue;
        if (!RCMergeItem(source, destination, name, documentsRoot, &archiveRoot)) {
            NSLog(@"[RCDocumentsPaths] Could not migrate %@: %s", source, strerror(errno));
            return NO;
        }
    }

    for (NSString *name in RCDocumentsMigratedDirectories()) {
        NSString *source = [documentsRoot stringByAppendingPathComponent:name];
        NSString *destination = [destinationRoot stringByAppendingPathComponent:name];
        if (!RCPathExists(source)) continue;
        if (!RCMergeItem(source, destination, name, documentsRoot, &archiveRoot)) {
            NSLog(@"[RCDocumentsPaths] Could not merge %@: %s", source, strerror(errno));
            return NO;
        }
    }

    NSError *legacyNamesError = nil;
    NSArray<NSString *> *legacyNames = [fm contentsOfDirectoryAtPath:documentsRoot error:&legacyNamesError];
    if (!legacyNames) return NO;
    for (NSString *name in legacyNames) {
        if (![name hasPrefix:@"rc_triggers.plist."] && ![name hasPrefix:@"rc_addons.json.bak-"]) continue;
        NSString *source = [documentsRoot stringByAppendingPathComponent:name];
        if (!RCArchiveItem(source, documentsRoot, [@"legacy-backups" stringByAppendingPathComponent:name], &archiveRoot)) {
            NSLog(@"[RCDocumentsPaths] Could not archive %@: %s", source, strerror(errno));
            return NO;
        }
    }

    NSString *configPath = [destinationRoot stringByAppendingPathComponent:@"rc_triggers.plist"];
    NSString *restorePath = [destinationRoot stringByAppendingPathComponent:@"rc_restore.json"];
    if (!RCSetRegularFileModeIfPresent(configPath, 0600) ||
        !RCSetRegularFileModeIfPresent(restorePath, 0600) ||
        !RCNormalizeManagedDirectory(destinationRoot) ||
        !RCNormalizeManagedDirectory(RCBackupsPath(documentsRoot))) return NO;

    BOOL legacyItemsRemain = NO;
    if (!RCMigrationHasLegacyItems(documentsRoot, &legacyItemsRemain) || legacyItemsRemain) {
        NSLog(@"[RCDocumentsPaths] Legacy RemoteCompanion files remain after migration");
        return NO;
    }
    if (!RCWriteMigrationMarker(documentsRoot)) {
        NSLog(@"[RCDocumentsPaths] Could not write migration completion marker: %s", strerror(errno));
        return NO;
    }
    return YES;
}

BOOL RCDocumentsMigrateLegacy(void) {
    static dispatch_once_t once;
    static BOOL succeeded;
    dispatch_once(&once, ^{
        succeeded = RCDocumentsMigrateAtRoot(RCDocumentsLegacyDir);
    });
    return succeeded;
}

#if defined(RC_DOCUMENTS_PATHS_TESTING)
BOOL RCDocumentsMigrationCompleteAtDocumentsRoot(NSString *documentsRoot) {
    return RCDocumentsMigrationCompleteAtRoot(documentsRoot);
}

BOOL RCDocumentsMigrateAtDocumentsRoot(NSString *documentsRoot) {
    return RCDocumentsMigrateAtRoot(documentsRoot);
}
#endif
