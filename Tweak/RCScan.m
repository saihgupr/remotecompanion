#import "RCScan.h"
#import "RCSpawn.h"
#import <UIKit/UIKit.h>
#import <notify.h>
#import <sys/stat.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <unistd.h>

extern void SRLog(NSString *format, ...);

static NSString *const kRCScanDoneNotification = @"com.saihgupr.remotecompanion.scan.done";
static NSString *const kRCAppBundleID = @"com.saihgupr.remotecompanion";

static void rc_scan_main_sync(dispatch_block_t block) {
    if (!block) return;
    if ([NSThread isMainThread]) block();
    else dispatch_sync(dispatch_get_main_queue(), block);
}

static BOOL rc_scan_is_locked(void) {
    __block BOOL locked = NO;
    rc_scan_main_sync(^{
        Class backlightCls = objc_getClass("SBBacklightController");
        id backlight = [backlightCls respondsToSelector:@selector(sharedInstance)]
            ? ((id (*)(id, SEL))objc_msgSend)(backlightCls, @selector(sharedInstance))
            : nil;
        if (backlight && [backlight respondsToSelector:@selector(screenIsOn)]) {
            if (!((BOOL (*)(id, SEL))objc_msgSend)(backlight, @selector(screenIsOn))) {
                locked = YES;
                return;
            }
        }
        Class lsmCls = objc_getClass("SBLockScreenManager");
        id lsm = [lsmCls respondsToSelector:@selector(sharedInstance)]
            ? ((id (*)(id, SEL))objc_msgSend)(lsmCls, @selector(sharedInstance))
            : nil;
        if (!lsm || ![lsm respondsToSelector:@selector(isUILocked)]) return;
        if (!((BOOL (*)(id, SEL))objc_msgSend)(lsm, @selector(isUILocked))) return;

        Class aggCls = objc_getClass("SBLockStateAggregator");
        id agg = [aggCls respondsToSelector:@selector(sharedInstance)]
            ? ((id (*)(id, SEL))objc_msgSend)(aggCls, @selector(sharedInstance))
            : nil;
        if (agg && [agg respondsToSelector:@selector(lockState)]) {
            NSUInteger lockState = ((NSUInteger (*)(id, SEL))objc_msgSend)(agg, @selector(lockState));
            locked = (lockState & 2) != 0;
        } else {
            locked = YES;
        }
    });
    return locked;
}

static void rc_scan_dismiss_cc_if_visible(void) {
    rc_scan_main_sync(^{
        id cc = nil;
        Class cccCls = objc_getClass("SBControlCenterCoordinator");
        if ([cccCls respondsToSelector:@selector(sharedInstanceIfExists)]) {
            cc = ((id (*)(id, SEL))objc_msgSend)(cccCls, @selector(sharedInstanceIfExists));
        }
        if (!cc) {
            Class ccCls = objc_getClass("SBControlCenterController");
            if ([ccCls respondsToSelector:@selector(sharedInstanceIfExists)]) {
                cc = ((id (*)(id, SEL))objc_msgSend)(ccCls, @selector(sharedInstanceIfExists));
            }
        }
        if (cc && [cc respondsToSelector:@selector(isVisible)] && ((BOOL (*)(id, SEL))objc_msgSend)(cc, @selector(isVisible))) {
            if ([cc respondsToSelector:@selector(dismissAnimated:)]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(cc, @selector(dismissAnimated:), YES);
            }
        }
    });
}

static NSString *rc_scan_front_bundle_id(void) {
    __block NSString *bundleID = nil;
    rc_scan_main_sync(^{
        UIApplication *sb = [UIApplication sharedApplication];
        SEL sel = @selector(_accessibilityFrontMostApplication);
        if ([sb respondsToSelector:sel]) {
            id app = ((id (*)(id, SEL))objc_msgSend)(sb, sel);
            if (app && [app respondsToSelector:@selector(bundleIdentifier)]) {
                id bid = ((id (*)(id, SEL))objc_msgSend)(app, @selector(bundleIdentifier));
                if ([bid isKindOfClass:[NSString class]]) bundleID = bid;
            }
        }
    });
    if (!bundleID.length || [bundleID isEqualToString:kRCAppBundleID] || [bundleID isEqualToString:@"com.apple.springboard"]) {
        return nil;
    }
    return bundleID;
}

static void rc_scan_reopen_app(NSString *bundleID) {
    if (!bundleID.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        Class fbsCls = objc_getClass("FBSOpenApplicationService");
        if (!fbsCls || ![fbsCls respondsToSelector:@selector(serviceWithDefaultShellEndpoint)]) return;
        id svc = ((id (*)(id, SEL))objc_msgSend)(fbsCls, @selector(serviceWithDefaultShellEndpoint));
        SEL openSel = @selector(openApplication:withOptions:completion:);
        if (svc && [svc respondsToSelector:openSel]) {
            ((void (*)(id, SEL, NSString *, id, id))objc_msgSend)(svc, openSel, bundleID, nil, nil);
        }
    });
}

static void rc_scan_cleanup_stale_files(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = @"/var/mobile/tmp";
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:dir error:nil];
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    for (NSString *name in entries) {
        if (![name hasPrefix:@"rc-scan-"]) continue;
        NSString *path = [dir stringByAppendingPathComponent:name];
        NSDictionary *attrs = [fm attributesOfItemAtPath:path error:nil];
        NSDate *mod = attrs[NSFileModificationDate];
        if (mod && (now - mod.timeIntervalSince1970) > 300.0) {
            [fm removeItemAtPath:path error:nil];
        }
    }
}

static NSString *rc_scan_join_ocr_tsv(NSString *output) {
    if (!output.length) return @"";
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    double totalH = 0;
    for (NSString *row in [output componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *f = [row componentsSeparatedByString:@"\t"];
        if (f.count < 6) continue;
        NSString *text = [[[f subarrayWithRange:NSMakeRange(5, f.count - 5)] componentsJoinedByString:@" "]
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!text.length) continue;
        double x = [f[0] doubleValue];
        double y = [f[1] doubleValue];
        double h = MAX([f[3] doubleValue], 1.0);
        totalH += h;
        [items addObject:@{ @"x": @(x), @"midY": @(y + h * 0.5), @"text": text }];
    }
    if (!items.count) return @"";
    double rowTol = MAX(6.0, (totalH / items.count) * 0.55);
    NSArray<NSDictionary *> *sorted = [items sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double ay = [a[@"midY"] doubleValue], by = [b[@"midY"] doubleValue];
        if (fabs(ay - by) > rowTol) return ay < by ? NSOrderedAscending : NSOrderedDescending;
        double ax = [a[@"x"] doubleValue], bx = [b[@"x"] doubleValue];
        if (fabs(ax - bx) < 0.5) return NSOrderedSame;
        return ax < bx ? NSOrderedAscending : NSOrderedDescending;
    }];

    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    NSMutableArray<NSString *> *cur = [NSMutableArray array];
    double lastMidY = -1;
    for (NSDictionary *item in sorted) {
        double midY = [item[@"midY"] doubleValue];
        if (cur.count && fabs(midY - lastMidY) > rowTol) {
            [rows addObject:[cur componentsJoinedByString:@" "]];
            [cur removeAllObjects];
        }
        if (!cur.count) lastMidY = midY;
        [cur addObject:item[@"text"]];
    }
    if (cur.count) [rows addObject:[cur componentsJoinedByString:@" "]];
    return [rows componentsJoinedByString:@"\n"];
}

static NSString *rc_scan_run_file(NSString *path, BOOL autoOrient) {
    struct stat st;
    if (stat(path.fileSystemRepresentation, &st) != 0 || !S_ISREG(st.st_mode)) {
        return @"Error: Image file not found\n";
    }
    if (access(path.fileSystemRepresentation, R_OK) != 0) {
        return @"Error: Cannot read image file\n";
    }
    NSString *tool = rc_tool_path(@"rc-ocr");
    if (!tool) return @"Error: rc-ocr is not installed\n";
    NSArray<NSString *> *args = @[
        path,
        @"--orient", autoOrient ? @"auto" : @"1",
        @"--correct",
        @"--max-dim", @"2048"
    ];
    NSString *output = nil;
    int code = rc_run_tool(tool, args, 20.0, &output);
    if (code != 0) {
        return [NSString stringWithFormat:@"Error: %@\n", output.length ? output : @"OCR failed"];
    }
    NSString *text = rc_scan_join_ocr_tsv(output);
    if (!text.length) return @"Error: No text found\n";
    rc_scan_main_sync(^{
        [UIPasteboard generalPasteboard].string = text;
    });
    SRLog(@"[Scan] Read %lu chars from image", (unsigned long)text.length);
    return [text stringByAppendingString:@"\n"];
}

static NSString *rc_scan_clipboard(void) {
    // Not on the main thread: iOS can wait there for something only SpringBoard can answer, which
    // freezes the phone
    __block UIImage *img = nil;
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        img = [UIPasteboard generalPasteboard].image;
        dispatch_semaphore_signal(done);
    });
    if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) return @"Error: Could not read clipboard image\n";
    if (!img) return @"Error: No image on the clipboard\n";
    NSData *jpeg = UIImageJPEGRepresentation(img, 0.92);
    if (!jpeg) return @"Error: Could not read clipboard image\n";
    NSString *tmpPath = [NSString stringWithFormat:@"/var/mobile/tmp/rc-scan-clip-%@.jpg", [NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:@"/var/mobile/tmp" withIntermediateDirectories:YES attributes:nil error:nil];
    if (![jpeg writeToFile:tmpPath atomically:YES]) {
        return @"Error: Could not save temporary clipboard image\n";
    }
    chmod(tmpPath.fileSystemRepresentation, 0600);
    NSString *reply = rc_scan_run_file(tmpPath, NO);
    [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];
    return reply;
}

static NSObject *rc_scan_state_lock(void) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

static BOOL g_scanActive = NO;

static NSString *rc_scan_interactive(NSString *mode, double timeout) {
    @synchronized (rc_scan_state_lock()) {
        if (g_scanActive) return @"Error: A scan is already open\n";
        if (rc_scan_is_locked()) return @"Error: Device is locked\n";
        g_scanActive = YES;
    }

    int token = NOTIFY_TOKEN_INVALID;
    NSString *session = [NSUUID UUID].UUIDString;
    NSString *resultPath = [NSString stringWithFormat:@"/var/mobile/tmp/rc-scan-%@.json", session];
    NSString *prevApp = nil;

    @try {
        rc_scan_cleanup_stale_files();
        prevApp = rc_scan_front_bundle_id();
        rc_scan_dismiss_cc_if_visible();

        if (rc_scan_is_locked()) {
            return @"Error: Device is locked\n";
        }

        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        uint32_t reg = notify_register_dispatch(kRCScanDoneNotification.UTF8String,
                                                &token,
                                                dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0),
                                                ^(__unused int t) {
            if ([[NSFileManager defaultManager] fileExistsAtPath:resultPath]) {
                dispatch_semaphore_signal(sem);
            }
        });
        if (reg != NOTIFY_STATUS_OK) {
            return @"Error: Failed to register scan listener\n";
        }

        NSString *urlStr = [NSString stringWithFormat:@"remotecompanion://scan?mode=%@&session=%@", mode, session];
        NSURL *url = [NSURL URLWithString:urlStr];
        __block BOOL openFailed = NO;
        rc_scan_main_sync(^{
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
                if (!success) {
                    SRLog(@"[Scan] openURL failed for mode=%@", mode);
                    openFailed = YES;
                    dispatch_semaphore_signal(sem);
                }
            }];
        });

        dispatch_time_t deadline = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC));
        long waited = dispatch_semaphore_wait(sem, deadline);
        if (openFailed) {
            [[NSFileManager defaultManager] removeItemAtPath:resultPath error:nil];
            return @"Error: Could not open RemoteCompanion\n";
        }
        if (waited != 0) {
            [[NSFileManager defaultManager] removeItemAtPath:resultPath error:nil];
            return @"Error: Scan timed out\n";
        }

        NSData *data = [NSData dataWithContentsOfFile:resultPath];
        [[NSFileManager defaultManager] removeItemAtPath:resultPath error:nil];
        if (!data) return @"Error: Scan result missing\n";

        NSDictionary *payload = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![payload isKindOfClass:[NSDictionary class]]) return @"Error: Invalid scan result\n";

        NSString *status = payload[@"status"];
        if ([status isEqualToString:@"copied"]) {
            NSString *text = [payload[@"text"] isKindOfClass:[NSString class]] ? payload[@"text"] : @"";
            SRLog(@"[Scan] mode=%@ copied %lu chars", mode, (unsigned long)text.length);
            if (prevApp.length) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    rc_scan_reopen_app(prevApp);
                });
            }
            return text.length ? [text stringByAppendingString:@"\n"] : @"Error: No text found\n";
        }
        if ([status isEqualToString:@"error"]) {
            NSString *msg = [payload[@"error"] isKindOfClass:[NSString class]] ? payload[@"error"] : @"Scan failed";
            return [NSString stringWithFormat:@"Error: %@\n", msg];
        }
        return @"Error: Scan cancelled\n";
    } @finally {
        if (token != NOTIFY_TOKEN_INVALID) notify_cancel(token);
        @synchronized (rc_scan_state_lock()) {
            g_scanActive = NO;
        }
    }
}

static NSString *rc_scan_unquote(NSString *s) {
    NSString *trimmed = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length >= 2 &&
        (([trimmed hasPrefix:@"\""] && [trimmed hasSuffix:@"\""]) ||
         ([trimmed hasPrefix:@"'"] && [trimmed hasSuffix:@"'"]))) {
        return [trimmed substringWithRange:NSMakeRange(1, trimmed.length - 2)];
    }
    return trimmed;
}

NSString *RCScanCommand(NSString *cmd) {
    NSString *trimmed = [cmd ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *rest = trimmed.length > 4 ? [[trimmed substringFromIndex:4] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    if (!rest.length) {
        return @"Usage: scan camera [SECONDS] | scan photo [SECONDS] | scan clipboard | scan file <PATH>\n";
    }

    NSRange space = [rest rangeOfString:@" "];
    NSString *verb = [(space.location == NSNotFound ? rest : [rest substringToIndex:space.location]) lowercaseString];
    NSString *arg = (space.location == NSNotFound) ? @"" : [[rest substringFromIndex:space.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSString *(^run)(void) = nil;
    if ([verb isEqualToString:@"camera"] || [verb isEqualToString:@"photo"]) {
        double timeout = 60.0;
        if (arg.length) {
            double parsed = 0;
            NSScanner *scanner = [NSScanner scannerWithString:arg];
            if (![scanner scanDouble:&parsed] || !scanner.isAtEnd || !isfinite(parsed) || parsed <= 0) {
                return @"Usage: scan camera [SECONDS] | scan photo [SECONDS] | scan clipboard | scan file <PATH>\n";
            }
            timeout = MIN(MAX(parsed, 5.0), 180.0);
        }
        NSString *mode = verb;
        run = ^NSString *{
            return rc_scan_interactive(mode, timeout);
        };
    } else if ([verb isEqualToString:@"clipboard"]) {
        if (arg.length) return @"Usage: scan clipboard\n";
        run = ^NSString *{
            return rc_scan_clipboard();
        };
    } else if ([verb isEqualToString:@"file"]) {
        NSString *path = rc_scan_unquote(arg);
        if (!path.length) return @"Usage: scan file <PATH>\n";
        run = ^NSString *{
            return rc_scan_run_file(path, YES);
        };
    } else {
        return @"Usage: scan camera [SECONDS] | scan photo [SECONDS] | scan clipboard | scan file <PATH>\n";
    }

    if ([NSThread isMainThread]) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSString *reply = run();
            if ([reply hasPrefix:@"Error:"]) {
                SRLog(@"[Scan] %@ failed: %@", verb, [reply stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]]);
            }
        });
        return [NSString stringWithFormat:@"Started: scan %@\n", verb];
    }
    return run();
}
