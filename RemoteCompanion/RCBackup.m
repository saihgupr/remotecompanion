#import "RCBackup.h"
#import "RCConfigManager.h"
#import "RCDocumentsPaths.h"
#include <fcntl.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>

static NSString *const kRCBackupFormat = @"rc-backup";

@implementation RCBackup

+ (NSError *)errorWithMessage:(NSString *)message {
    return [NSError errorWithDomain:@"RCBackup" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

+ (NSString *)sendTweakCommand:(NSString *)command {
    if (command.length == 0) return nil;

    int fd = -1;
    for (NSString *socketPath in RCDocsPathCandidates(@"rc.sock")) {
        int candidate = socket(AF_UNIX, SOCK_STREAM, 0);
        if (candidate < 0) continue;

        struct timeval timeout = { .tv_sec = 10, .tv_usec = 0 };
        setsockopt(candidate, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
        setsockopt(candidate, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));

        struct sockaddr_un addr;
        memset(&addr, 0, sizeof(addr));
        addr.sun_family = AF_UNIX;
        strlcpy(addr.sun_path, socketPath.UTF8String, sizeof(addr.sun_path));

        if (connect(candidate, (struct sockaddr *)&addr, sizeof(addr)) == 0) {
            fd = candidate;
            break;
        }
        close(candidate);
    }
    if (fd < 0) return nil;

    NSData *commandData = [command dataUsingEncoding:NSUTF8StringEncoding];
    write(fd, commandData.bytes, commandData.length);

    NSMutableData *response = [NSMutableData data];
    uint8_t buffer[4096];
    ssize_t count;
    while ((count = read(fd, buffer, sizeof(buffer))) > 0) {
        [response appendBytes:buffer length:(NSUInteger)count];
    }
    close(fd);

    NSString *text = [[NSString alloc] initWithData:response encoding:NSUTF8StringEncoding];
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

+ (NSData *)fullBackupJSONDataWithError:(NSError **)error {
    return [self fullBackupJSONDataIncludingSecrets:YES error:error];
}

+ (NSData *)fullBackupJSONDataIncludingSecrets:(BOOL)secrets error:(NSError **)error {
    NSString *response = [self sendTweakCommand:secrets ? @"backup config" : @"backup config no-secrets"];
    if (response.length == 0) {
        if (error) *error = [self errorWithMessage:@"The tweak is not running. Respring and try again."];
        return nil;
    }
    if (![response hasPrefix:@"{"]) {
        if (error) *error = [self errorWithMessage:response];
        return nil;
    }
    return [response dataUsingEncoding:NSUTF8StringEncoding];
}

+ (BOOL)isFullBackupData:(NSData *)data {
    if (data.length == 0) return NO;
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    return [parsed isKindOfClass:[NSDictionary class]] && [parsed[@"format"] isEqual:kRCBackupFormat];
}

+ (BOOL)restoreFullBackupData:(NSData *)data error:(NSError **)error {
    if (![self isFullBackupData:data]) {
        if (error) *error = [self errorWithMessage:@"Not a full backup file"];
        return NO;
    }

    // The payload is too large for one socket command, so leave it where the tweak
    // reads it and remove it there. 0600: it holds every password and token.
    NSString *restorePath = RCDocsWritePath(@"rc_restore.json");
    int fd = open(restorePath.fileSystemRepresentation, O_WRONLY | O_CREAT, 0600);
    if (fd < 0) {
        if (error) *error = [self errorWithMessage:[NSString stringWithFormat:@"Could not write %@", restorePath]];
        return NO;
    }
    BOOL written = fchmod(fd, 0600) == 0 && ftruncate(fd, 0) == 0;
    const uint8_t *bytes = data.bytes;
    size_t left = data.length;
    while (written && left > 0) {
        ssize_t count = write(fd, bytes, left);
        if (count <= 0) { written = NO; break; }
        bytes += count;
        left -= (size_t)count;
    }
    if (close(fd) != 0) written = NO;
    if (!written) {
        [[NSFileManager defaultManager] removeItemAtPath:restorePath error:NULL];
        if (error) *error = [self errorWithMessage:@"Could not write the backup to the device"];
        return NO;
    }

    NSString *response = [self sendTweakCommand:@"restore backup"];
    if (response.length == 0) {
        [[NSFileManager defaultManager] removeItemAtPath:restorePath error:NULL];
        if (error) *error = [self errorWithMessage:@"The tweak is not running. Respring and try again."];
        return NO;
    }
    if ([response hasPrefix:@"Error"]) {
        if (error) *error = [self errorWithMessage:response];
        return NO;
    }

    [[RCConfigManager sharedManager] loadConfig];
    [[NSNotificationCenter defaultCenter] postNotificationName:RCConfigChangedNotification object:nil];
    return YES;
}

+ (NSString *)defaultFileName {
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyyMMdd_HHmm";
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    });
    NSString *stamp = [formatter stringFromDate:[NSDate date]] ?: @"export";
    return [NSString stringWithFormat:@"rc_export_%@.json", stamp];
}

@end
